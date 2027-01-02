from collections.abc import Callable, Iterable
from datetime import UTC, datetime
from decimal import Decimal
from typing import Any
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import NotFound
from app.core.responses import Page
from app.modules.auth.models import User
from app.modules.notifications import push
from app.modules.notifications import repository as repo
from app.modules.notifications.models import Notification
from app.modules.notifications.schemas import DeviceIn, NotificationOut, ReadAllOut, UnreadCountOut


def _out(n: Notification) -> NotificationOut:
    return NotificationOut(
        id=n.id,
        title=n.title,
        body=n.body,
        notification_type=n.notification_type,
        data=n.data or {},
        read_at=n.read_at,
        created_at=n.created_at,
        is_read=n.read_at is not None,
    )


# ---------- writing (called by other modules, inside THEIR transaction) ----------
def add_notifications(
    db: AsyncSession,
    user_ids: Iterable[UUID],
    title: str,
    body: str,
    notification_type: str,
    data: dict[str, Any] | None = None,
) -> None:
    """Adds one row per user to the session; never commits. The caller's commit writes them
    together with the change they're about, so a rolled-back action leaves no notification.
    No user ids: nothing is added. Each row is also pushed to the user's phones once that
    commit happens (push.queue)."""
    user_ids = tuple(user_ids)
    db.add_all(
        Notification(
            user_id=uid, title=title, body=body, notification_type=notification_type, data=data or {}
        )
        for uid in user_ids
    )
    pushed = {k: str(v) for k, v in (data or {}).items()}
    push.queue(db, push.Push(user_ids, title, body, notification_type, pushed))


async def notify_order_available(db: AsyncSession, order_id: UUID) -> None:
    """Order is ready_for_pickup (#30): tell every online, verified rider (one INSERT ... SELECT)."""
    title, kind = "New order available", "order_available"
    rows = await repo.insert_for_online_riders(db, order_id, title, kind)
    if rows:  # same body for every rider: the restaurant's name and the order's rider pay
        ids = tuple(uid for uid, _ in rows)
        push.queue(db, push.Push(ids, title, rows[0][1], kind, {"order_id": str(order_id)}))


def notify_delivery_completed(db: AsyncSession, rider_id: UUID, order_id: UUID, fee: Decimal) -> None:
    """#43: `fee` is the rider's pay for the order (rider_pay, or delivery_fee on pre-0011 orders)."""
    add_notifications(
        db,
        [rider_id],
        "Delivery completed",
        f"₹{fee} credited",
        "delivery_completed",
        {"order_id": str(order_id)},
    )


def notify_rider_verified(db: AsyncSession, rider_id: UUID) -> None:
    """#51 with is_verified=true."""
    add_notifications(
        db,
        [rider_id],
        "You're verified",
        "You can now go online and accept orders.",
        "account_verified",
    )


def notify_pilot_welcome(db: AsyncSession, rider_id: UUID) -> None:
    """New Garuda Pilot account via #66."""
    add_notifications(db, [rider_id], "Welcome to Garuda Pilot", "Together We Deliver...", "welcome")


def notify_partner_welcome(db: AsyncSession, owner_id: UUID) -> None:
    """New Garuda Partner account via #66."""
    add_notifications(
        db,
        [owner_id],
        "Welcome to Garuda Partner",
        "Set up your restaurant to start receiving orders.",
        "welcome",
    )


# ---------- restaurant owner (Garuda Partner) ----------
def order_label(order_number: str | None, order_id: UUID) -> str:
    """The number the apps show ("GRD-1001"); the id's first 8 characters if it has none."""
    return order_number or str(order_id)[:8].upper()


async def _notify_owner(
    db: AsyncSession,
    order_id: UUID,
    title: str,
    body: Callable[[str, dict], str],
    notification_type: str,
    *,
    only_if_visible: bool = False,
) -> None:
    order = await repo.order_for_owner(db, order_id)
    if order is None or (only_if_visible and not order["visible_to_restaurant"]):
        return
    label = order_label(order["order_number"], order_id)
    add_notifications(
        db, [order["owner_id"]], title, body(label, order), notification_type, {"order_id": str(order_id)}
    )


async def notify_order_received(db: AsyncSession, order_id: UUID) -> None:
    """A COD order was placed (#24), or an online order was paid (#68/#69): the moment the
    restaurant can see it in #29."""
    await _notify_owner(
        db,
        order_id,
        "New order received",
        lambda n, o: f"Order #{n} · ₹{o['total_amount']}",
        "order_received",
    )


async def notify_order_cancelled(db: AsyncSession, order_id: UUID) -> None:
    """The customer cancelled (#27). Skipped for an unpaid online order: the restaurant never saw it."""
    await _notify_owner(
        db,
        order_id,
        "Order cancelled",
        lambda n, _o: f"Order #{n} was cancelled by the customer.",
        "order_cancelled",
        only_if_visible=True,
    )


async def notify_rider_assigned(db: AsyncSession, order_id: UUID, rider_name: str) -> None:
    """A rider accepted the ready order (#41) and is riding to the restaurant."""
    who = rider_name or "A rider"
    await _notify_owner(
        db,
        order_id,
        "Rider assigned",
        lambda n, _o: f"{who} is coming to pick up order #{n}.",
        "rider_assigned",
    )


def notify_rider_released(db: AsyncSession, rider_id: UUID, order_id: UUID, order_number: str) -> None:
    """0017: the Pilot accepted but hadn't reached the restaurant RIDER_IDLE_RELEASE_MIN later, so
    the order went to another Pilot."""
    add_notifications(
        db,
        [rider_id],
        "Order given to another Pilot",
        f"You didn't reach the restaurant within {settings.rider_idle_release_min} minutes of "
        f"accepting order #{order_number}, so it went to a nearby Pilot.",
        "order_released",
        {"order_id": str(order_id)},
    )


async def notify_owner_rider_released(db: AsyncSession, order_id: UUID) -> None:
    """0017: the restaurant's rider card disappears; say why, and that another Pilot is coming."""
    await _notify_owner(
        db,
        order_id,
        "Finding another Pilot",
        lambda n, _o: f"The Pilot for order #{n} didn't arrive in time, so we're finding a nearby Pilot.",
        "rider_released",
    )


async def notify_rider_arrived(db: AsyncSession, order_id: UUID, rider_name: str) -> None:
    """The rider tapped Arrived (#124): hand over the food once they say the pickup code."""
    who = rider_name or "Your rider"
    await _notify_owner(
        db,
        order_id,
        "Rider has arrived",
        lambda n, _o: f"{who} has arrived for order #{n}. Give the pickup code with the food.",
        "rider_arrived",
    )


async def notify_rider_picked_up(db: AsyncSession, order_id: UUID, rider_name: str) -> None:
    """The rider entered the pickup code (#125, out_for_delivery)."""
    who = rider_name or "A rider"
    await _notify_owner(
        db, order_id, "Rider on the way", lambda n, _o: f"{who} picked up order #{n}.", "rider_picked_up"
    )


async def notify_order_delivered(db: AsyncSession, order_id: UUID) -> None:
    """#43 delivered."""
    await _notify_owner(
        db, order_id, "Order delivered", lambda n, _o: f"Order #{n} was delivered.", "order_delivered"
    )


def notify_restaurant_reviewed(
    db: AsyncSession, owner_id: UUID, restaurant_id: UUID, decision: str, reason: str | None
) -> None:
    """Admin approved (#46) or rejected (#47) the restaurant."""
    if decision == "approved":
        title, body, kind = (
            "Restaurant approved",
            "You can now start accepting orders.",
            "restaurant_approved",
        )
    else:
        title, kind = "Restaurant not approved", "restaurant_rejected"
        body = f"Reason: {reason}" if reason else "Please check your details and contact support."
    add_notifications(db, [owner_id], title, body, kind, {"restaurant_id": str(restaurant_id)})


DOCUMENT_NAMES = {
    "fssai_license": "FSSAI licence",
    "pan_card": "PAN card",
    "gstin_certificate": "GSTIN certificate",
}


def notify_document_reviewed(
    db: AsyncSession,
    owner_id: UUID,
    restaurant_id: UUID,
    document_id: UUID,
    document_type: str,
    decision: str,
    reason: str | None,
) -> None:
    """Admin approved (#56) or rejected (#57) one of the restaurant's documents."""
    name = DOCUMENT_NAMES.get(document_type, document_type.replace("_", " "))
    if decision == "approved":
        title, body, kind = "Document approved", f"Your {name} was approved.", "document_approved"
    else:
        title, kind = "Document rejected", "document_rejected"
        body = f"Your {name} was rejected." + (f" Reason: {reason}" if reason else "")
    add_notifications(
        db,
        [owner_id],
        title,
        body,
        kind,
        {"restaurant_id": str(restaurant_id), "document_id": str(document_id)},
    )


# ---------- reading (#94-97, any signed-in user, own rows only) ----------
async def list_mine(db: AsyncSession, user: User, page: Page) -> tuple[list[NotificationOut], int]:
    rows, total = await repo.page_of(db, user.id, page.offset, page.page_size)
    return [_out(n) for n in rows], total


async def unread_count(db: AsyncSession, user: User) -> UnreadCountOut:
    return UnreadCountOut(count=await repo.unread_count(db, user.id))


async def mark_read(db: AsyncSession, user: User, notification_id: UUID) -> NotificationOut:
    """#96. Already read: unchanged (keeps the first read_at). Not the caller's: 404."""
    n = await repo.owned(db, user.id, notification_id)
    if n is None:
        raise NotFound("Notification not found.")
    if n.read_at is None:
        n.read_at = datetime.now(UTC)
        await db.commit()
        await db.refresh(n)
    return _out(n)


async def mark_all_read(db: AsyncSession, user: User) -> ReadAllOut:
    updated = await repo.mark_all_read(db, user.id, datetime.now(UTC))
    await db.commit()
    return ReadAllOut(updated=updated)


# ---------- push devices ----------
async def register_device(db: AsyncSession, user: User, body: DeviceIn) -> None:
    """#123: the app sends its FCM token after every sign-in and app start (tokens can change)."""
    await repo.upsert_device(db, user.id, body.token, body.platform)
    await db.commit()
