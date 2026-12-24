from uuid import UUID

from sqlalchemy import select, text
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.payments.models import Payment, PaymentWebhookEvent

# payments doesn't own the orders table (orders/repository.py does, in raw SQL — it has no
# ORM model), so these two reach into it directly, the same way orders/repository.py reaches
# into users.models.Address.


async def order_for_update(db: AsyncSession, order_id: UUID) -> dict | None:
    """Locks the order row: a racing webhook and client confirm can't both mark it paid."""
    rows = await db.execute(
        text(
            "SELECT id, customer_id, order_number, payment_method::text AS payment_method,"
            " payment_status::text AS payment_status, total_amount"
            " FROM orders WHERE id = :o FOR UPDATE"
        ),
        {"o": order_id},
    )
    m = rows.mappings().first()
    return dict(m) if m else None


async def mark_order_payment_status(db: AsyncSession, order_id: UUID, status: str) -> None:
    await db.execute(
        text("UPDATE orders SET payment_status = CAST(:s AS payment_status) WHERE id = :o"),
        {"o": order_id, "s": status},
    )


async def mark_order_paid(db: AsyncSession, order_id: UUID) -> bool:
    """Sets payment_status = paid; True only if it wasn't paid already. The row lock taken by the
    UPDATE makes a concurrent second caller re-check the WHERE and match nothing."""
    result = await db.execute(
        text(
            "UPDATE orders SET payment_status = 'paid'::payment_status"
            " WHERE id = :o AND payment_status <> 'paid' RETURNING id"
        ),
        {"o": order_id},
    )
    return result.first() is not None


async def pending_payment(db: AsyncSession, order_id: UUID) -> Payment | None:
    """The most recent not-yet-resolved attempt, so resuming the app resumes it instead of
    creating a duplicate Razorpay order."""
    q = (
        select(Payment)
        .where(Payment.order_id == order_id, Payment.status == "pending")
        .order_by(Payment.created_at.desc())
    )
    return await db.scalar(q)


async def by_provider_order_id(db: AsyncSession, provider_order_id: str) -> Payment | None:
    q = select(Payment).where(Payment.provider_order_id == provider_order_id).with_for_update()
    return await db.scalar(q)


async def insert_payment(db: AsyncSession, **values: object) -> Payment:
    payment = Payment(**values)
    db.add(payment)
    await db.flush()
    return payment


async def log_webhook_event(
    db: AsyncSession, *, provider: str, provider_event_id: str, event_type: str, payload: dict
) -> bool:
    """False if this (provider, provider_event_id) was already recorded — Razorpay retries
    deliveries, so this is what keeps a retried webhook a no-op."""
    stmt = (
        pg_insert(PaymentWebhookEvent)
        .values(
            provider=provider, provider_event_id=provider_event_id, event_type=event_type, payload=payload
        )
        .on_conflict_do_nothing(index_elements=["provider", "provider_event_id"])
        .returning(PaymentWebhookEvent.id)
    )
    result = await db.execute(stmt)
    return result.scalar() is not None
