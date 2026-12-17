from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFound
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.banners import repository as repo
from app.modules.banners.models import Banner
from app.modules.banners.schemas import BannerCreateIn, BannerPatchIn


async def active_list(db: AsyncSession) -> list[Banner]:
    return await repo.active_list(db)


async def admin_list(db: AsyncSession, page: Page) -> tuple[list[Banner], int]:
    return await repo.admin_page(db, page.offset, page.page_size)


async def create(db: AsyncSession, admin: User, body: BannerCreateIn, ip: str | None) -> Banner:
    banner = Banner(
        title=body.title,
        subtitle=body.subtitle,
        icon_name=body.icon_name,
        background_color=body.background_color,
        image_url=body.image_url,
        sort_order=body.sort_order,
        created_by=admin.id,
    )
    db.add(banner)
    await db.flush()
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="banner.create",
            entity_type="banner",
            entity_id=banner.id,
            new_values={"title": banner.title},
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(banner)
    return banner


async def update(
    db: AsyncSession, admin: User, banner_id: UUID, body: BannerPatchIn, ip: str | None
) -> Banner:
    banner = await repo.by_id(db, banner_id)
    if banner is None:
        raise NotFound("Banner not found.")
    changes = body.model_dump(exclude_unset=True)
    old_values = {k: getattr(banner, k) for k in changes}
    for field, value in changes.items():
        setattr(banner, field, value)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="banner.update",
            entity_type="banner",
            entity_id=banner.id,
            old_values={k: str(v) for k, v in old_values.items()},
            new_values={k: str(v) for k, v in changes.items()},
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(banner)
    return banner


async def delete(db: AsyncSession, admin: User, banner_id: UUID, ip: str | None) -> None:
    banner = await repo.by_id(db, banner_id)
    if banner is None:
        raise NotFound("Banner not found.")
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="banner.delete",
            entity_type="banner",
            entity_id=banner.id,
            old_values={"title": banner.title},
            ip_address=ip,
        )
    )
    await db.delete(banner)
    await db.commit()
