from uuid import UUID

from sqlalchemy import func, select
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
