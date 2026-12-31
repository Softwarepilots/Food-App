"""FCM push (Firebase Cloud Messaging, via firebase-admin) to the phones in user_device_tokens.

Pushes go out only after the transaction that caused them commits: `queue()` parks them on the
session, the after_commit hook starts the send and a rollback drops them. Sending never slows
or fails the request: it runs as a background task with its own DB session, and a token FCM
says is dead is marked inactive. Without Firebase configured (tests, local dev) nothing is sent.
"""

import asyncio
import logging
from collections.abc import Coroutine
from dataclasses import dataclass
from typing import Any
from uuid import UUID

from firebase_admin import messaging
from sqlalchemy import event
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.database import SessionLocal
from app.modules.auth.firebase_admin_client import firebase_app
from app.modules.notifications import repository as repo

log = logging.getLogger(__name__)

# Android notification channels. The apps create them with the same ids and sounds
# (core/push/push_notifications.dart); a channel's sound can't change once created.
ALERT = "garuda_alert"  # the Garuda eagle: order accepted, rider arrived
CANCEL = "garuda_cancel"  # the cancel sound
GENERAL = "garuda_general"  # the phone's default sound
# Dec 2026 ringtones from the Garuda team. Android plays a push sound once (no loop), so the
# files are as long as the ring: 3 min for a restaurant's new order (Partner app only), 40 s
# for a Pilot's new job (Pilot app only: the time they have to accept).
ORDER_RING = "garuda_order_ring"
JOB_RING = "garuda_job_ring"

_CHANNEL = {
    "order_received": ORDER_RING,
    "order_available": JOB_RING,
    "order_accepted": ALERT,
    "rider_arrived": ALERT,  # Partner: someone is at the counter waiting
    "order_cancelled": CANCEL,
}
# res/raw names in each app, for Android 7 and older (no channels there).
_SOUND = {
    ALERT: "garuda_eagle",
    CANCEL: "garuda_cancel",
    GENERAL: "default",
    ORDER_RING: "garuda_order_ring",
    JOB_RING: "garuda_job_ring",
}

_KEY = "garuda_push"
_FCM_BATCH = 500  # FCM's limit per multicast
_tasks: set[asyncio.Task] = set()  # keeps running sends from being garbage-collected


def channel_for(notification_type: str) -> str:
    return _CHANNEL.get(notification_type, GENERAL)


@dataclass(frozen=True)
class Push:
    user_ids: tuple[UUID, ...]
    title: str
    body: str
    notification_type: str
    data: dict[str, str]


def enabled() -> bool:
    return bool(settings.firebase_service_account_path)


def queue(db: Any, push: Push) -> None:
    """Send `push` once `db`'s transaction commits (dropped on rollback)."""
    if push.user_ids:
        db.info.setdefault(_KEY, []).append(push)


def spawn(coro: Coroutine[Any, Any, None]) -> None:
    """Run `coro` in the background, after the response if need be."""
    task = asyncio.get_running_loop().create_task(coro)
    _tasks.add(task)
    task.add_done_callback(_tasks.discard)


@event.listens_for(Session, "after_commit")
def _send_queued(session: Session) -> None:
    pushes = session.info.pop(_KEY, None)
    if not pushes or not enabled():
        return
    try:
        asyncio.get_running_loop()
    except RuntimeError:  # a sync script committing: no loop to send from
        return
    for p in pushes:
        spawn(send(p))


@event.listens_for(Session, "after_rollback")
def _drop_queued(session: Session) -> None:
    session.info.pop(_KEY, None)


def _message(p: Push, tokens: list[str]) -> messaging.MulticastMessage:
    # ponytail: firebase-admin 7.8 deprecates `tokens` for installation ids (`fids`), but the
    # apps' firebase_messaging 15 hands out registration tokens, which FCM still accepts.
    channel = channel_for(p.notification_type)
    return messaging.MulticastMessage(
        tokens=tokens,
        notification=messaging.Notification(title=p.title, body=p.body),
        # The apps open the right screen from these on tap (all values must be strings).
        data={**p.data, "type": p.notification_type},
        android=messaging.AndroidConfig(
            priority="high",
            notification=messaging.AndroidNotification(channel_id=channel, sound=_SOUND[channel]),
        ),
        apns=messaging.APNSConfig(payload=messaging.APNSPayload(aps=messaging.Aps(sound="default"))),
    )


_DEAD = (messaging.UnregisteredError, messaging.SenderIdMismatchError)


async def send(p: Push) -> None:
    """Never raises: a push is a nicety, the in-app list and polling still have the news."""
    try:
        async with SessionLocal() as db:
            tokens = await repo.active_tokens(db, list(p.user_ids))
        dead: list[str] = []
        for i in range(0, len(tokens), _FCM_BATCH):
            chunk = tokens[i : i + _FCM_BATCH]
            batch = await asyncio.to_thread(
                messaging.send_each_for_multicast, _message(p, chunk), app=firebase_app()
            )
            dead += [t for t, r in zip(chunk, batch.responses, strict=True) if isinstance(r.exception, _DEAD)]
        if dead:
            async with SessionLocal() as db:
                await repo.deactivate_tokens(db, dead)
                await db.commit()
    except Exception:
        log.warning("push %s failed", p.notification_type, exc_info=True)


# ---------- customer order updates (no in-app list in the customer app: push only) ----------
_CUSTOMER_TEXT = {
    "accepted": ("Order accepted", "{r} accepted order #{n} and is preparing it."),
    # Not a status: #41 assigns a rider while the order stays ready_for_pickup (migration 0015).
    "rider_assigned": ("Rider assigned", "A rider is on the way to {r} to pick up order #{n}."),
    "ready_for_pickup": ("Order packed", "Order #{n} is ready and waiting for a rider."),
    "out_for_delivery": ("On the way", "Your order #{n} from {r} is on its way."),
    "delivered": ("Order delivered", "Order #{n} was delivered. Enjoy your meal!"),
    "cancelled": ("Order cancelled", "Order #{n} from {r} was cancelled."),
}


def customer_push(order: dict, order_id: UUID, status: str) -> Push | None:
    text = _CUSTOMER_TEXT.get(status)
    if text is None or order.get("customer_id") is None:
        return None
    label = order["order_number"] or str(order_id)[:8].upper()
    title, body = text
    return Push(
        (order["customer_id"],),
        title,
        body.format(r=order["restaurant_name"], n=label),
        f"order_{status}",
        {"order_id": str(order_id), "status": status},
    )


async def _tell_customer(order_id: UUID, status: str) -> None:
    try:
        async with SessionLocal() as db:
            order = await repo.order_for_customer(db, order_id)
        p = customer_push(order, order_id, status) if order else None
        if p:
            await send(p)
    except Exception:
        log.warning("customer push failed", exc_info=True)


def order_status_to_customer(order_id: UUID, status: str) -> None:
    """Call after the status change commits. The customer's own cancel isn't pushed back to them."""
    if enabled() and status in _CUSTOMER_TEXT:
        spawn(_tell_customer(order_id, status))
