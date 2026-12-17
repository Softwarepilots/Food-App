from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.coupons import service
from app.modules.coupons.schemas import CouponCreateIn, CouponOut, CouponPatchIn, CouponValidateIn

router = APIRouter(tags=["coupons"])
customer_only = require_role("customer")
admin_only = require_role("admin")


@router.get("/coupons/")
async def active_coupons(_: User = Depends(customer_only), db: AsyncSession = Depends(get_db)):
    """Active, currently-valid coupons for the Checkout screen's "Apply coupon" list."""
    rows = await service.active_list(db)
    return ok([CouponOut.model_validate(c) for c in rows])


@router.post("/coupons/validate/")
async def validate_coupon(
    body: CouponValidateIn, _: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """Preview a coupon's discount before placing the order. Doesn't consume usage."""
    coupon, discount = await service.validate(db, code=body.code, subtotal=body.subtotal)
    return ok({"coupon": CouponOut.model_validate(coupon), "discount_amount": discount})


# ---------- admin CRUD ----------
@router.get("/coupons/admin/all/")
async def admin_all(
    request: Request,
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    rows, total = await service.admin_list(db, page)
    return ok([CouponOut.model_validate(c) for c in rows], page_meta(request, page, total))


@router.post("/coupons/admin/", status_code=201)
async def admin_create(
    body: CouponCreateIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    coupon = await service.create(db, admin, body, client_ip(request))
    return ok(CouponOut.model_validate(coupon))


@router.patch("/coupons/admin/{coupon_id}/")
async def admin_update(
    coupon_id: UUID,
    body: CouponPatchIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    coupon = await service.update(db, admin, coupon_id, body, client_ip(request))
    return ok(CouponOut.model_validate(coupon))
