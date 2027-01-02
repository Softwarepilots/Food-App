from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select, text, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.modules.notifications.models import Notification, UserDeviceToken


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
) -> list[tuple[UUID, str]]:
    """One INSERT ... SELECT: a row for every online, verified, active rider, with the order's
    restaurant name and the rider's pay (rider_pay, or delivery_fee on pre-0011 orders) in the body.
    Zero riders online inserts nothing. Returns (rider user id, body) per row, for the push."""
    result = await db.execute(
        text(
            "INSERT INTO notifications (user_id, title, body, notification_type, data)"
            " SELECT dp.user_id, :title,"
            " r.name || ' · ₹' || coalesce(o.rider_pay, o.delivery_fee)::text, :type,"
            " jsonb_build_object('order_id', o.id::text)"
            " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"
            " CROSS JOIN delivery_partners dp JOIN users u ON u.id = dp.user_id"
            " WHERE o.id = :o AND dp.status = 'online' AND dp.is_verified AND u.is_active"
            # Not a Pilot already taken off this order (0017) or who declined it (#127).
            " AND NOT EXISTS (SELECT 1 FROM order_rider_releases x"
            "   WHERE x.order_id = o.id AND x.rider_id = dp.user_id)"
            # Nearby only (0017): a Pilot whose recent point is beyond the radius isn't told. One with
            # no recent point (app closed) still is, since the push is the only way to reach them.
            " AND NOT EXISTS (SELECT 1 FROM delivery_partner_locations l WHERE l.partner_id = dp.user_id"
            "   AND l.recorded_at > now() - interval '15 minutes' AND r.latitude IS NOT NULL"
            "   AND 6371 * 2 * asin(least(1, sqrt("
            "     power(sin(radians(r.latitude::float8 - l.latitude::float8) / 2), 2)"
            "     + cos(radians(l.latitude::float8)) * cos(radians(r.latitude::float8))"
            "     * power(sin(radians(r.longitude::float8 - l.longitude::float8) / 2), 2)))) > :radius)"
            " RETURNING user_id, body"
        ),
        {"o": order_id, "title": title, "type": notification_type, "radius": settings.rider_job_radius_km},
    )
    return [(r.user_id, r.body) for r in result]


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


# ---------- push (FCM device tokens) ----------
async def upsert_device(db: AsyncSession, user_id: UUID, token: str, platform: str) -> None:
    """The token is unique: a phone that signs in as someone else moves to that user."""
    stmt = insert(UserDeviceToken).values(user_id=user_id, token=token, platform=platform)
    await db.execute(
        stmt.on_conflict_do_update(
            index_elements=[UserDeviceToken.token],
            set_={"user_id": user_id, "platform": platform, "is_active": True, "last_seen_at": func.now()},
        )
    )


async def active_tokens(db: AsyncSession, user_ids: list[UUID]) -> list[str]:
    rows = await db.scalars(
        select(UserDeviceToken.token).where(
            UserDeviceToken.user_id.in_(user_ids), UserDeviceToken.is_active.is_(True)
        )
    )
    return list(rows)


async def deactivate_tokens(db: AsyncSession, tokens: list[str]) -> None:
    await db.execute(update(UserDeviceToken).where(UserDeviceToken.token.in_(tokens)).values(is_active=False))


async def order_for_customer(db: AsyncSession, order_id: UUID) -> dict | None:
    """What a customer's order push needs: who ordered, the order's number and the restaurant."""
    m = (
        (
            await db.execute(
                text(
                    "SELECT o.customer_id, o.order_number, r.name AS restaurant_name"
                    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id WHERE o.id = :o"
                ),
                {"o": order_id},
            )
        )
        .mappings()
        .first()
    )
    return dict(m) if m else None
