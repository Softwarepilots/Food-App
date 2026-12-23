import json
import logging
from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import Conflict, NotFound, ValidationFailed
from app.modules.auth.models import User
from app.modules.notifications import service as notifications
from app.modules.payments import razorpay_client
from app.modules.payments import repository as repo
from app.modules.payments.models import Payment
from app.modules.payments.schemas import PaymentConfirmIn, PaymentCreateOut
from app.realtime.ws import publish_order_event

log = logging.getLogger(__name__)


def _now() -> datetime:
    return datetime.now(UTC)


async def create_payment(db: AsyncSession, customer: User, order_id: UUID) -> PaymentCreateOut:
    """#67: starts (or resumes) a Razorpay order for this Garuda order."""
    order = await repo.order_for_update(db, order_id)
    if order is None or order["customer_id"] != customer.id:
        raise NotFound("Order not found.")
    if order["payment_method"] != "online":
        raise Conflict("This order isn't an online payment.")
    if order["payment_status"] == "paid":
        raise Conflict("This order is already paid.")

    pending = await repo.pending_payment(db, order_id)
    if pending is not None and pending.provider_order_id:
        razorpay_order_id = pending.provider_order_id
        amount = pending.amount
    else:
        rp_order = await razorpay_client.create_order(
            amount=order["total_amount"], receipt=order["order_number"]
        )
        razorpay_order_id = rp_order["id"]
        amount = order["total_amount"]
        await repo.insert_payment(
            db,
            order_id=order_id,
            provider="razorpay",
            provider_order_id=razorpay_order_id,
            amount=amount,
            currency="INR",
        )
        await db.commit()

    return PaymentCreateOut(
        key_id=settings.razorpay_key_id or "",
        razorpay_order_id=razorpay_order_id,
        amount=int(amount * 100),
        currency="INR",
        order_id=str(order_id),
        name=customer.full_name or "Garuda Customer",
        email=customer.email,
        contact=customer.phone_number,
    )


async def confirm_payment(db: AsyncSession, customer: User, order_id: UUID, body: PaymentConfirmIn) -> None:
    """#68: the client calls this right after Razorpay Checkout's success callback. The
    signature check is what makes this trustworthy — never just believe a bare 'success'."""
    order = await repo.order_for_update(db, order_id)
    if order is None or order["customer_id"] != customer.id:
        raise NotFound("Order not found.")

    if not razorpay_client.verify_payment_signature(
        razorpay_order_id=body.razorpay_order_id,
        razorpay_payment_id=body.razorpay_payment_id,
        razorpay_signature=body.razorpay_signature,
    ):
        raise ValidationFailed("Could not verify this payment.", {"razorpay_signature": ["Invalid."]})

    payment = await repo.by_provider_order_id(db, body.razorpay_order_id)
    if payment is None or payment.order_id != order_id:
        raise NotFound("Payment not found for this order.")

    await _mark_paid(db, payment, order_id, body.razorpay_payment_id)


async def handle_webhook(db: AsyncSession, raw_body: bytes, signature: str) -> None:
    """#69: Razorpay's own source of truth — fires even if the app never calls confirm_payment
    (closed mid-flow, crashed, lost connection after paying). Dedupes so a retried delivery,
    which Razorpay does on a non-2xx or timed-out response, is a no-op."""
    if not razorpay_client.verify_webhook_signature(raw_body=raw_body, signature=signature):
        raise ValidationFailed("Invalid webhook signature.")

    body = json.loads(raw_body)
    event_type = str(body.get("event", ""))
    payment_entity = ((body.get("payload") or {}).get("payment") or {}).get("entity") or {}
    provider_payment_id = payment_entity.get("id")
    provider_order_id = payment_entity.get("order_id")
    # Razorpay doesn't guarantee one single global event-id field across every webhook type,
    # so this is computed from the payload itself rather than trusting a header to exist.
    event_id = f"{event_type}:{provider_payment_id}:{body.get('created_at')}"

    is_new = await repo.log_webhook_event(
        db, provider="razorpay", provider_event_id=event_id, event_type=event_type, payload=body
    )
    if not is_new or event_type not in ("payment.captured", "payment.failed") or not provider_order_id:
        await db.commit()
        return

    payment = await repo.by_provider_order_id(db, provider_order_id)
    if payment is None:
        await db.commit()
        return

    if event_type == "payment.captured":
        await _mark_paid(db, payment, payment.order_id, provider_payment_id)
    else:
        await _mark_failed(db, payment, payment.order_id, payment_entity.get("error_description"))


async def _mark_paid(db: AsyncSession, payment: Payment, order_id: UUID, provider_payment_id: str) -> None:
    if payment.status == "paid":
        await db.commit()  # confirm_payment and the webhook raced; the other one already won
        return
    payment.status = "paid"
    payment.provider_payment_id = provider_payment_id
    payment.paid_at = _now()
    if await repo.mark_order_paid(db, order_id):
        # Only the call that actually flipped the order to paid tells the restaurant, so a
        # confirm (#68) racing the webhook (#69), or a second payment row, never notifies twice.
        await notifications.notify_order_received(db, order_id)
    await db.commit()
    await _publish(order_id, "paid")


async def _mark_failed(db: AsyncSession, payment: Payment, order_id: UUID, reason: str | None) -> None:
    if payment.status == "paid":
        await db.commit()
        return
    payment.status = "failed"
    payment.failure_reason = reason
    await repo.mark_order_payment_status(db, order_id, "failed")
    await db.commit()
    await _publish(order_id, "payment_failed")


async def _publish(order_id: UUID, kind: str) -> None:
    try:
        await publish_order_event(order_id, {"type": "payment", "status": kind})
    except Exception:  # Redis down: the change is saved; the app sees it on its next poll.
        log.warning("payment event publish failed", exc_info=True)
