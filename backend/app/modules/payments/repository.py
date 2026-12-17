from decimal import Decimal
from uuid import UUID

from sqlalchemy import select, text
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.payments.models import Payment, PaymentWebhookEvent


async def order_for_update(db: AsyncSession, order_id: UUID) -> dict | None:
    """Payments doesn't own `orders`; locks the row so two create attempts can't race."""
    m = (
        (
            await db.execute(
                text(
                    "SELECT id, customer_id, payment_method, payment_status::text AS payment_status,"
                    " total_amount, order_number FROM orders WHERE id = :o FOR UPDATE"
                ),
                {"o": order_id},
            )
        )
        .mappings()
        .first()
    )
    return dict(m) if m else None


async def mark_order_payment_status(db: AsyncSession, order_id: UUID, status: str) -> None:
    await db.execute(
        text("UPDATE orders SET payment_status = CAST(:s AS payment_status) WHERE id = :o"),
        {"s": status, "o": order_id},
    )


async def pending_payment(db: AsyncSession, order_id: UUID) -> Payment | None:
    return await db.scalar(
        select(Payment)
        .where(Payment.order_id == order_id, Payment.status == "pending")
        .order_by(Payment.created_at.desc())
    )


async def by_provider_order_id(db: AsyncSession, provider_order_id: str) -> Payment | None:
    return await db.scalar(
        select(Payment).where(Payment.provider_order_id == provider_order_id).with_for_update()
    )


async def insert_payment(
    db: AsyncSession, *, order_id: UUID, provider_order_id: str, amount: Decimal
) -> Payment:
    payment = Payment(order_id=order_id, provider_order_id=provider_order_id, amount=amount)
    db.add(payment)
    await db.flush()
    return payment


async def log_webhook_event(
    db: AsyncSession, *, provider: str, provider_event_id: str, event_type: str, payload: dict
) -> bool:
    """Returns False (without inserting) if this event was already recorded."""
    result = await db.execute(
        insert(PaymentWebhookEvent)
        .values(
            provider=provider, provider_event_id=provider_event_id, event_type=event_type, payload=payload
        )
        .on_conflict_do_nothing(index_elements=["provider", "provider_event_id"])
        .returning(PaymentWebhookEvent.id)
    )
    return result.first() is not None
