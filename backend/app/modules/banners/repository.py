from uuid import UUID

from sqlalchemy import func, select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.banners.models import Banner


async def active_list(db: AsyncSession) -> list[Banner]:
    q = select(Banner).where(Banner.is_active.is_(True)).order_by(Banner.sort_order, Banner.created_at)
    return list(await db.scalars(q))


async def by_id(db: AsyncSession, banner_id: UUID) -> Banner | None:
    return await db.get(Banner, banner_id)


async def admin_page(db: AsyncSession, offset: int, limit: int) -> tuple[list[Banner], int]:
    total = await db.scalar(select(func.count()).select_from(Banner))
    q = select(Banner).order_by(Banner.sort_order, Banner.created_at).offset(offset).limit(limit)
    rows = await db.scalars(q)
    return list(rows), total or 0


async def restaurant_listed(db: AsyncSession, restaurant_id: UUID) -> bool:
    """A banner may only open a restaurant customers can see (approved and active)."""
    q = text("SELECT 1 FROM restaurants WHERE id = :id AND approval_status = 'approved' AND is_active")
    return bool(await db.scalar(q, {"id": restaurant_id}))


async def category_exists(db: AsyncSession, slug: str) -> bool:
    return bool(await db.scalar(text("SELECT 1 FROM restaurant_categories WHERE slug = :s"), {"s": slug}))
