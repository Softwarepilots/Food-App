import uuid
from uuid import UUID

from fastapi import APIRouter, Depends, File, Request, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.core.storage import upload_image
from app.modules.auth.models import User
from app.modules.banners import service
from app.modules.banners.schemas import BannerCreateIn, BannerImageOut, BannerOut, BannerPatchIn

router = APIRouter(tags=["banners"])
customer_only = require_role("customer")
admin_only = require_role("admin")


@router.get("/banners/")
async def active_banners(_: User = Depends(customer_only), db: AsyncSession = Depends(get_db)):
    """Home screen promo carousel, in sort_order."""
    rows = await service.active_list(db)
    return ok([BannerOut.model_validate(b) for b in rows])


# ---------- admin CRUD ----------
@router.get("/banners/admin/all/")
async def admin_all(
    request: Request,
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    rows, total = await service.admin_list(db, page)
    return ok([BannerOut.model_validate(b) for b in rows], page_meta(request, page, total))


@router.post("/banners/admin/image/")
async def admin_upload_image(file: UploadFile = File(...), _: User = Depends(admin_only)):
    """#65 Uploads a banner image to Supabase Storage and returns its public URL."""
    content = await file.read()
    path = f"{uuid.uuid4()}-{file.filename or 'banner'}"
    url = await upload_image("banners", path, content, file.content_type or "application/octet-stream")
    return ok(BannerImageOut(url=url))


@router.post("/banners/admin/", status_code=201)
async def admin_create(
    body: BannerCreateIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    banner = await service.create(db, admin, body, client_ip(request))
    return ok(BannerOut.model_validate(banner))


@router.patch("/banners/admin/{banner_id}/")
async def admin_update(
    banner_id: UUID,
    body: BannerPatchIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    banner = await service.update(db, admin, banner_id, body, client_ip(request))
    return ok(BannerOut.model_validate(banner))


@router.delete("/banners/admin/{banner_id}/")
async def admin_delete(
    banner_id: UUID, request: Request, admin: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    await service.delete(db, admin, banner_id, client_ip(request))
    return ok(None)
