from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFound, ValidationFailed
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


async def _checked_link(db: AsyncSession, link_type: str | None, link_value: str | None) -> str | None:
    """The link to save, or a field error: a restaurant must be listed, a category must
    exist, and Offers (or no link) carries no value. Returns the cleaned value."""
    if link_type is None or link_type == "offers":
        return None
    if not link_value:
        raise ValidationFailed("Choose what this banner opens.", {"link_value": ["This field is required."]})
    if link_type == "restaurant":
        try:
            rid = UUID(link_value)
        except ValueError:
            rid = None
        if rid is None or not await repo.restaurant_listed(db, rid):
            raise ValidationFailed(
                "That restaurant isn't live.", {"link_value": ["Pick an approved, active restaurant."]}
            )
        return str(rid)
    if not await repo.category_exists(db, link_value):
        raise ValidationFailed("That category doesn't exist.", {"link_value": ["Pick a Home category."]})
    return link_value


async def create(db: AsyncSession, admin: User, body: BannerCreateIn, ip: str | None) -> Banner:
    link_value = await _checked_link(db, body.link_type, body.link_value)
    banner = Banner(
        title=body.title,
        subtitle=body.subtitle,
        icon_name=body.icon_name,
        background_color=body.background_color,
        image_url=body.image_url,
        sort_order=body.sort_order,
        link_type=body.link_type,
        link_value=link_value,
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
    if "link_type" in changes or "link_value" in changes:
        # The two go together: a new link replaces the old one whole.
        changes["link_type"] = body.link_type
        changes["link_value"] = await _checked_link(db, body.link_type, body.link_value)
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
