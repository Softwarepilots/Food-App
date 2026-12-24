from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select, text, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.notifications.models import Notification


async def page_of(db: AsyncSession, user_id: UUID, offset: int, limit: int) -> tuple[list[Notification], int]:
    """Newest first (notifications_user_unread_idx covers the unread ones)."""
    total = await db.scalar(
        select(func.count()).select_from(Notification).where(Notification.user_id == user_id)
    )
    rows = await db.scalars(
        select(Notification)
        .where(Notification.user_id == user_id)
        .order_by(Notification.created_at.desc(), Notification.id.desc())
        .offset(offset)
        .limit(limit)
    )
    return list(rows), total or 0


async def unread_count(db: AsyncSession, user_id: UUID) -> int:
    return (
        await db.scalar(
            select(func.count())
            .select_from(Notification)
            .where(Notification.user_id == user_id, Notification.read_at.is_(None))
        )
        or 0
    )


async def owned(db: AsyncSession, user_id: UUID, notification_id: UUID) -> Notification | None:
    """Ownership in the query: someone else's notification looks missing (404)."""
    return await db.scalar(
        select(Notification).where(Notification.id == notification_id, Notification.user_id == user_id)
    )


async def mark_all_read(db: AsyncSession, user_id: UUID, now: datetime) -> int:
    result = await db.execute(
        update(Notification)
        .where(Notification.user_id == user_id, Notification.read_at.is_(None))
        .values(read_at=now)
    )
    return result.rowcount or 0


async def insert_for_online_riders(
    db: AsyncSession, order_id: UUID, title: str, notification_type: str
) -> None:
    """One INSERT ... SELECT: a row for every online, verified, active rider, with the order's
    restaurant name and the rider's pay (rider_pay, or delivery_fee on pre-0011 orders) in the body.
    Zero riders online inserts nothing."""
    await db.execute(
        text(
            "INSERT INTO notifications (user_id, title, body, notification_type, data)"
            " SELECT dp.user_id, :title,"
            " r.name || ' · ₹' || coalesce(o.rider_pay, o.delivery_fee)::text, :type,"
            " jsonb_build_object('order_id', o.id::text)"
            " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"
            " CROSS JOIN delivery_partners dp JOIN users u ON u.id = dp.user_id"
            " WHERE o.id = :o AND dp.status = 'online' AND dp.is_verified AND u.is_active"
        ),
        {"o": order_id, "title": title, "type": notification_type},
    )


async def order_for_owner(db: AsyncSession, order_id: UUID) -> dict | None:
    """What the restaurant owner's order notifications need: who owns the restaurant, the order's
    human number and total, and whether the restaurant can see it yet (COD, or online and paid)."""
    m = (
        (
            await db.execute(
                text(
                    "SELECT r.owner_id, o.order_number, o.total_amount,"
                    " (o.payment_method = 'cod' OR o.payment_status = 'paid') AS visible_to_restaurant"
                    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id WHERE o.id = :o"
                ),
                {"o": order_id},
            )
        )
        .mappings()
        .first()
    )
    return dict(m) if m else None
