from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.admin import service
from app.modules.admin.schemas import AdminUserOut, UserStatusIn
from app.modules.auth.models import User

router = APIRouter(tags=["admin"])
admin_only = require_role("admin")


@router.get("/dashboard/stats/")
async def dashboard_stats(_: User = Depends(admin_only), db: AsyncSession = Depends(get_db)):
    """#44: A1/A4 Dashboard figures from admin_dashboard_stats, plus Top Performing Partners."""
    return ok(await service.dashboard_stats(db))


@router.get("/auth/admin/users/")
async def list_users(
    request: Request,
    role: Literal["customer", "restaurant_owner", "delivery_partner", "admin"] | None = None,
    search: str | None = Query(None, max_length=100),
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    rows, total = await service.list_users(db, page, role, search)
    return ok([AdminUserOut.model_validate(u) for u in rows], page_meta(request, page, total))


@router.patch("/auth/admin/users/{user_id}/status/")
async def set_status(
    user_id: UUID,
    body: UserStatusIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    user = await service.set_user_status(db, admin, user_id, body.is_active, client_ip(request))
    return ok(AdminUserOut.model_validate(user))
