from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.coupons.models import Coupon
from app.modules.restaurants.models import Restaurant


async def active_list(db: AsyncSession, restaurant_id: UUID | None = None) -> list[Coupon]:
    """Coupons a customer can currently use — the app may still show one past its
    usage_limit; validate() is the real gate, this is just "what's worth showing".
    Platform coupons, plus `restaurant_id`'s own offers when given."""
    now = datetime.now(UTC)
    scope = Coupon.restaurant_id.is_(None)
    if restaurant_id is not None:
        scope = scope | (Coupon.restaurant_id == restaurant_id)
    q = (
        select(Coupon)
        .where(scope)
        .where(Coupon.is_active.is_(True))
        .where(Coupon.valid_from.is_(None) | (Coupon.valid_from <= now))
        .where(Coupon.valid_until.is_(None) | (Coupon.valid_until >= now))
        .order_by(Coupon.created_at.desc())
    )
    return list(await db.scalars(q))


async def live_offers(db: AsyncSession) -> list[tuple[Coupon, Restaurant | None]]:
    """#121: every coupon a customer can use right now, with its restaurant (None = platform
    coupon). Offers of restaurants customers can't see (pending, rejected, inactive) are left
    out. Platform coupons first, then newest."""
    now = datetime.now(UTC)
    listed = (Restaurant.approval_status == "approved") & Restaurant.is_active.is_(True)
    q = (
        select(Coupon, Restaurant)
        .outerjoin(Restaurant, Restaurant.id == Coupon.restaurant_id)
        .where(Coupon.restaurant_id.is_(None) | listed)
        .where(Coupon.is_active.is_(True))
        .where(Coupon.valid_from.is_(None) | (Coupon.valid_from <= now))
        .where(Coupon.valid_until.is_(None) | (Coupon.valid_until >= now))
        .order_by(Coupon.restaurant_id.is_not(None), Coupon.created_at.desc())
    )
    return [(c, r) for c, r in (await db.execute(q)).all()]


async def by_code(db: AsyncSession, code: str) -> Coupon | None:
    return await db.scalar(select(Coupon).where(Coupon.code == code))


async def by_code_for_update(db: AsyncSession, code: str) -> Coupon | None:
    """Locks the row so two near-simultaneous orders can't both slip past usage_limit."""
    return await db.scalar(select(Coupon).where(Coupon.code == code).with_for_update())


async def by_id(db: AsyncSession, coupon_id: UUID) -> Coupon | None:
    return await db.get(Coupon, coupon_id)


async def admin_page(db: AsyncSession, offset: int, limit: int) -> tuple[list[Coupon], int]:
    total = await db.scalar(select(func.count()).select_from(Coupon))
    rows = await db.scalars(select(Coupon).order_by(Coupon.created_at.desc()).offset(offset).limit(limit))
    return list(rows), total or 0


async def of_restaurant(db: AsyncSession, restaurant_id: UUID) -> list[Coupon]:
    """#99: every offer of the restaurant, active or not, newest first (coupons_restaurant_idx)."""
    q = select(Coupon).where(Coupon.restaurant_id == restaurant_id).order_by(Coupon.created_at.desc())
    return list(await db.scalars(q))


async def of_restaurant_by_id(db: AsyncSession, restaurant_id: UUID, coupon_id: UUID) -> Coupon | None:
    q = select(Coupon).where(Coupon.id == coupon_id, Coupon.restaurant_id == restaurant_id)
    return await db.scalar(q)
