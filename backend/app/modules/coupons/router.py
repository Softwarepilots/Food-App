from uuid import UUID

from fastapi import APIRouter, Depends, Query, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.coupons import service
from app.modules.coupons.schemas import (
    CouponCreateIn,
    CouponOut,
    CouponPatchIn,
    CouponValidateIn,
    CouponValidateOut,
    RestaurantCouponPatchIn,
)

router = APIRouter(tags=["coupons"])
customer_only = require_role("customer")
admin_only = require_role("admin")
owner_only = require_role("restaurant_owner")


@router.get("/coupons/")
async def active_coupons(
    restaurant_id: UUID | None = Query(None),
    _: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#53: active, currently-valid coupons for the Checkout screen's "Apply coupon" list.
    With `restaurant_id` (the cart's), that restaurant's own offers are included."""
    rows = await service.active_list(db, restaurant_id)
    return ok([CouponOut.model_validate(c) for c in rows])


@router.get("/coupons/offers/")
async def live_offers(_: User = Depends(customer_only), db: AsyncSession = Depends(get_db)):
    """#121: Home → Offers. Every live coupon: Garuda-wide ones, then each listed
    restaurant's own offers with that restaurant's id, name and photo."""
    return ok(await service.live_offers(db))


@router.post("/coupons/validate/")
async def validate_coupon(
    body: CouponValidateIn, _: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """Preview a coupon's discount before placing the order. Doesn't consume usage."""
    coupon, discount = await service.validate(
        db, code=body.code, subtotal=body.subtotal, restaurant_id=body.restaurant_id
    )
    # The model keeps discount_amount a decimal string ("50.00"); a bare Decimal became a float.
    return ok(CouponValidateOut(coupon=CouponOut.model_validate(coupon), discount_amount=discount))


# ---------- restaurant owner: offers (#99-#101) ----------
@router.get("/restaurants/{restaurant_id}/coupons/")
async def restaurant_coupons(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#99: the restaurant's own offers, active or not, newest first. Another owner's id: 404."""
    rows = await service.restaurant_list(db, owner, restaurant_id)
    return ok([CouponOut.model_validate(c) for c in rows])


@router.post("/restaurants/{restaurant_id}/coupons/", status_code=201)
async def restaurant_create_coupon(
    restaurant_id: UUID,
    body: CouponCreateIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#100: create an offer valid only on this restaurant's orders. Code taken: 400 on `code`."""
    return ok(CouponOut.model_validate(await service.restaurant_create(db, owner, restaurant_id, body)))


@router.patch("/restaurants/{restaurant_id}/coupons/{coupon_id}/")
async def restaurant_update_coupon(
    restaurant_id: UUID,
    coupon_id: UUID,
    body: RestaurantCouponPatchIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#101: edit or switch off one of the restaurant's offers. Anyone else's coupon: 404."""
    coupon = await service.restaurant_update(db, owner, restaurant_id, coupon_id, body)
    return ok(CouponOut.model_validate(coupon))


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
