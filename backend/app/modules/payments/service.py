import json
import logging
from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import Conflict, NotFound, ValidationFailed
from app.modules.auth.models import User
from app.modules.payments import razorpay_client
from app.modules.payments import repository as repo
from app.modules.payments.models import Payment
from app.modules.payments.schemas import PaymentConfirmIn, PaymentCreateOut
from app.realtime.ws import publish_order_event

log = logging.getLogger(__name__)


def _now() -> datetime:
    return datetime.now(UTC)


async def _publish(order_id: UUID, status: str) -> None:
    # Call after commit, never before: watchers must not see an uncommitted status.
    try:
        await publish_order_event(order_id, {"type": "payment_status", "payment_status": status})
    except Exception:  # Redis down: the change is saved; apps still see it on their next poll.
        log.warning("payment event publish failed", exc_info=True)


async def create_payment(db: AsyncSession, customer: User, order_id: UUID) -> PaymentCreateOut:
    """#67: create or resume a Razorpay order, sized from the order's own total — never from
    anything the app sends. Locks the order row so two create taps can't double-create."""
    order = await repo.order_for_update(db, order_id)
    if order is None or order["customer_id"] != customer.id:
        raise NotFound("Order not found.")
    if order["payment_method"] != "online":
        raise Conflict("This order isn't paid online.")
    if order["payment_status"] == "paid":
        raise Conflict("This order is already paid.")

    existing = await repo.pending_payment(db, order_id)
    if existing is not None:
        await db.commit()
        return PaymentCreateOut(
            key_id=settings.razorpay_key_id or "",
            razorpay_order_id=existing.provider_order_id,
            amount=int(existing.amount * 100),
            order_id=order_id,
            name=customer.full_name,
            email=customer.email,
            contact=customer.phone_number,
        )

    gateway_order = await razorpay_client.create_order(
        amount=order["total_amount"], receipt=order["order_number"]
    )
    payment = await repo.insert_payment(
        db, order_id=order_id, provider_order_id=gateway_order["id"], amount=order["total_amount"]
    )
    await db.commit()
    return PaymentCreateOut(
        key_id=settings.razorpay_key_id or "",
        razorpay_order_id=payment.provider_order_id,
        amount=int(payment.amount * 100),
        order_id=order_id,
        name=customer.full_name,
        email=customer.email,
        contact=customer.phone_number,
    )


async def _mark_paid(db: AsyncSession, payment: Payment) -> None:
    if payment.status == "paid":  # confirm and webhook can race; only the first should act
        return
    payment.status = "paid"
    payment.paid_at = _now()
    await repo.mark_order_payment_status(db, payment.order_id, "paid")


async def _mark_failed(db: AsyncSession, payment: Payment, reason: str) -> None:
    if payment.status == "paid":
        return
    payment.status = "failed"
    payment.failure_reason = reason
    await repo.mark_order_payment_status(db, payment.order_id, "failed")


async def confirm_payment(db: AsyncSession, customer: User, order_id: UUID, body: PaymentConfirmIn) -> None:
    """#68: the fast path right after Razorpay Checkout's success callback. The HMAC check below
    is what makes it safe to act on a client callback at all — never trust a bare success flag."""
    order = await repo.order_for_update(db, order_id)
    if order is None or order["customer_id"] != customer.id:
        raise NotFound("Order not found.")

    payment = await repo.by_provider_order_id(db, body.razorpay_order_id)
    if payment is None or payment.order_id != order_id:
        raise NotFound("Payment not found.")

    valid = razorpay_client.verify_payment_signature(
        razorpay_order_id=body.razorpay_order_id,
        razorpay_payment_id=body.razorpay_payment_id,
        razorpay_signature=body.razorpay_signature,
    )
    if not valid:
        await _mark_failed(db, payment, "Signature verification failed.")
        await db.commit()
        msg = "Payment couldn't be verified."
        raise ValidationFailed(msg, {"razorpay_signature": [msg]})

    payment.provider_payment_id = body.razorpay_payment_id
    await _mark_paid(db, payment)
    await db.commit()
    await _publish(order_id, "paid")


async def handle_webhook(db: AsyncSession, raw_body: bytes, signature: str) -> None:
    """#69: Razorpay's server-to-server notification. No auth; the signature IS the auth."""
    if not razorpay_client.verify_webhook_signature(raw_body=raw_body, signature=signature):
        raise ValidationFailed("Invalid signature.")

    event = json.loads(raw_body)
    event_type = event.get("event", "unknown")
    entity = event.get("payload", {}).get("payment", {}).get("entity", {})
    provider_payment_id = entity.get("id", "")
    provider_order_id = entity.get("order_id")
    # Razorpay doesn't guarantee one single global event-id field across all webhook types;
    # this is a simplification to revisit once a real account's payloads are seen.
    event_id = f"{event_type}:{provider_payment_id}:{event.get('created_at', '')}"

    is_new = await repo.log_webhook_event(
        db, provider="razorpay", provider_event_id=event_id, event_type=event_type, payload=event
    )
    if not is_new:
        await db.commit()
        return

    if provider_order_id:
        payment = await repo.by_provider_order_id(db, provider_order_id)
        if payment is not None:
            if event_type == "payment.captured":
                payment.provider_payment_id = provider_payment_id
                await _mark_paid(db, payment)
                await db.commit()
                await _publish(payment.order_id, "paid")
                return
            if event_type == "payment.failed":
                await _mark_failed(db, payment, entity.get("error_description") or "Payment failed.")
                await db.commit()
                await _publish(payment.order_id, "failed")
                return
    await db.commit()
