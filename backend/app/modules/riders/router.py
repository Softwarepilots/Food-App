from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.riders import service
from app.modules.riders.schemas import PartnerCreateIn, PartnerStatusPatch, PartnerVerifyIn

router = APIRouter(tags=["riders"])
rider_only = require_role("delivery_partner")
admin_only = require_role("admin")

# TODO: remaining endpoints from docs/api-db/README.md section 2.7:


@router.get("/delivery/partners/me/")
async def my_profile(rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#37: D1 Splash / D9 Profile. 404 when the rider has no profile yet (the app shows Setup)."""
    return ok(await service.my_profile(db, rider))


@router.post("/delivery/partners/me/", status_code=201)
async def create_profile(
    body: PartnerCreateIn, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#38: D4 Setup. One profile per rider; a second submit gives 409."""
    return ok(await service.create_profile(db, rider, body))


@router.patch("/delivery/partners/me/status/")
async def set_status(
    body: PartnerStatusPatch, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#39: D6/D9 go online or offline. Online needs verification (403); not during a delivery (409)."""
    return ok(await service.set_status(db, rider, body))


@router.get("/delivery/orders/available/")
async def job_board(
    request: Request,
    page: Page = Depends(page_params),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#40: D6 job board, oldest first. Only for online, verified riders (else 403)."""
    rows, total = await service.job_board(db, rider, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/delivery/orders/{order_id}/accept/")
async def accept_order(order_id: UUID, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """#41: claim a ready order. Someone else got it first -> 409."""
    return ok(await service.accept_order(db, rider, order_id))


@router.get("/delivery/orders/mine/")
async def my_deliveries(
    request: Request,
    page: Page = Depends(page_params),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """#42: D8 the rider's deliveries, newest first (active and history)."""
    rows, total = await service.my_deliveries(db, rider, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/delivery/orders/{order_id}/deliver/")
async def deliver_order(
    order_id: UUID, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)
):
    """#43: mark delivered. Only the assigned rider (else 404); not out for delivery -> 409."""
    return ok(await service.deliver_order(db, rider, order_id))


@router.get("/delivery/admin/partners/")
async def admin_partners(
    request: Request,
    is_verified: bool | None = None,
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#50: A7 riders, newest first; `?is_verified=false` lists the ones waiting for review."""
    rows, total = await service.admin_list(db, is_verified, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/delivery/admin/partners/{rider_id}/verify/")
async def verify_partner(
    rider_id: UUID,
    body: PartnerVerifyIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#51: verify or unverify a rider (audited). Unverifying a rider on a delivery gives 409."""
    return ok(await service.set_verified(db, admin, rider_id, body.is_verified, client_ip(request)))
