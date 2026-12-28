from datetime import UTC, datetime
from decimal import ROUND_HALF_UP, Decimal
from uuid import UUID

from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFound, ValidationFailed
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.coupons import repository as repo
from app.modules.coupons.models import Coupon
from app.modules.coupons.schemas import (
    CouponCreateIn,
    CouponOut,
    CouponPatchIn,
    OfferOut,
    OfferRestaurantOut,
    RestaurantCouponPatchIn,
)
from app.modules.restaurants import repository as restaurants_repo

_PAISA = Decimal("0.01")
_WRONG_RESTAURANT = "This coupon isn't valid for this restaurant."
_TAKEN = "This code is already in use. Pick another."


def _error(msg: str) -> ValidationFailed:
    # Surfaced next to the coupon field on Checkout, not a generic/blank error.
    return ValidationFailed(msg, {"code": [msg]})


async def active_list(db: AsyncSession, restaurant_id: UUID | None = None) -> list[Coupon]:
    """#53: platform coupons, plus that restaurant's own offers when the app sends its id."""
    return await repo.active_list(db, restaurant_id)


async def live_offers(db: AsyncSession) -> list[OfferOut]:
    """#121: the customer app's Offers screen."""
    return [
        OfferOut(
            **CouponOut.model_validate(coupon).model_dump(),
            restaurant=None
            if restaurant is None
            else OfferRestaurantOut(
                id=restaurant.id, name=restaurant.name, image_url=restaurant.cover_image_url
            ),
        )
        for coupon, restaurant in await repo.live_offers(db)
    ]


def _discount_for(coupon: Coupon, subtotal: Decimal) -> Decimal:
    if coupon.discount_type == "percentage":
        raw = subtotal * coupon.discount_value / 100
        if coupon.max_discount_amount is not None:
            raw = min(raw, coupon.max_discount_amount)
    else:
        raw = coupon.discount_value
    return min(raw, subtotal).quantize(_PAISA, ROUND_HALF_UP)


async def validate(
    db: AsyncSession,
    *,
    code: str,
    subtotal: Decimal,
    restaurant_id: UUID | None = None,
    consume: bool = False,
) -> tuple[Coupon, Decimal]:
    """Checks a coupon against `subtotal` and returns (coupon, discount_amount).
    `consume=True` (order placement) locks the row and bumps times_used in this
    transaction; `consume=False` (checkout preview) only reads, unlocked.
    A restaurant's own offer is only valid for `restaurant_id` (the cart's / order's restaurant)."""
    coupon = await repo.by_code_for_update(db, code) if consume else await repo.by_code(db, code)
    if coupon is None:
        raise _error("This coupon code doesn't exist.")
    if coupon.restaurant_id is not None and coupon.restaurant_id != restaurant_id:
        raise _error(_WRONG_RESTAURANT)
    if not coupon.is_active:
        raise _error("This coupon is no longer active.")

    now = datetime.now(UTC)
    if coupon.valid_from and coupon.valid_from > now:
        raise _error("This coupon isn't active yet.")
    if coupon.valid_until and coupon.valid_until < now:
        raise _error("This coupon has expired.")
    if coupon.usage_limit is not None and coupon.times_used >= coupon.usage_limit:
        raise _error("This coupon has reached its usage limit.")
    if subtotal < coupon.min_order_value:
        raise _error(f"Add items worth ₹{coupon.min_order_value} more to use this coupon.")

    discount = _discount_for(coupon, subtotal)
    if consume:
        coupon.times_used += 1
    return coupon, discount


async def admin_list(db: AsyncSession, page: Page) -> tuple[list[Coupon], int]:
    return await repo.admin_page(db, page.offset, page.page_size)


async def create(db: AsyncSession, admin: User, body: CouponCreateIn, ip: str | None) -> Coupon:
    coupon = Coupon(
        code=body.code.upper(),
        description=body.description,
        discount_type=body.discount_type,
        discount_value=body.discount_value,
        max_discount_amount=body.max_discount_amount,
        min_order_value=body.min_order_value,
        usage_limit=body.usage_limit,
        valid_from=body.valid_from,
        valid_until=body.valid_until,
        created_by=admin.id,
    )
    db.add(coupon)
    await db.flush()
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="coupon.create",
            entity_type="coupon",
            entity_id=coupon.id,
            new_values={"code": coupon.code},
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(coupon)
    return coupon


async def update(
    db: AsyncSession, admin: User, coupon_id: UUID, body: CouponPatchIn, ip: str | None
) -> Coupon:
    coupon = await repo.by_id(db, coupon_id)
    if coupon is None:
        raise NotFound("Coupon not found.")
    changes = body.model_dump(exclude_unset=True)
    old_values = {k: getattr(coupon, k) for k in changes}
    for field, value in changes.items():
        setattr(coupon, field, value)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="coupon.update",
            entity_type="coupon",
            entity_id=coupon.id,
            old_values={k: str(v) for k, v in old_values.items()},
            new_values={k: str(v) for k, v in changes.items()},
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(coupon)
    return coupon


# ---------- restaurant owner: offers (#99-#101) ----------
async def _owned_restaurant_id(db: AsyncSession, owner: User, restaurant_id: UUID) -> UUID:
    # 404 (never 403) when the restaurant isn't this owner's, so ids don't leak.
    r = await restaurants_repo.by_owner(db, owner.id)
    if r is None or r.id != restaurant_id:
        raise NotFound("Restaurant not found.")
    return r.id


async def restaurant_list(db: AsyncSession, owner: User, restaurant_id: UUID) -> list[Coupon]:
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    return await repo.of_restaurant(db, rid)


async def restaurant_create(
    db: AsyncSession, owner: User, restaurant_id: UUID, body: CouponCreateIn
) -> Coupon:
    """#100. Same rules as the admin's create; the coupon only works on this restaurant's orders.
    ponytail: allowed before admin approval too (customers can't order there until then anyway)."""
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    code = body.code.upper()
    # Codes are unique across Garuda (citext), so a clash may be another restaurant's or a platform code.
    if await repo.by_code(db, code):
        raise _error(_TAKEN)
    coupon = Coupon(
        code=code,
        description=body.description,
        discount_type=body.discount_type,
        discount_value=body.discount_value,
        max_discount_amount=body.max_discount_amount,
        min_order_value=body.min_order_value,
        usage_limit=body.usage_limit,
        valid_from=body.valid_from,
        valid_until=body.valid_until,
        restaurant_id=rid,
        created_by=owner.id,
    )
    db.add(coupon)
    try:
        await db.flush()
    except IntegrityError as e:
        await db.rollback()
        # Two creates racing past the check above: the UNIQUE index is the final guard.
        if getattr(e.orig, "sqlstate", None) == "23505":
            raise _error(_TAKEN) from e
        raise
    await db.commit()
    await db.refresh(coupon)
    return coupon


async def restaurant_update(
    db: AsyncSession, owner: User, restaurant_id: UUID, coupon_id: UUID, body: RestaurantCouponPatchIn
) -> Coupon:
    """#101. Another restaurant's (or a platform) coupon is 404."""
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    coupon = await repo.of_restaurant_by_id(db, rid, coupon_id)
    if coupon is None:
        raise NotFound("Coupon not found.")
    changes = body.model_dump(exclude_unset=True)
    valid_until = changes.get("valid_until", coupon.valid_until)
    # Mirrors coupons_valid_window against the stored valid_from, so the app gets a field error.
    if valid_until and coupon.valid_from and valid_until <= coupon.valid_from:
        msg = "Valid-until must be after valid-from."
        raise ValidationFailed(msg, {"valid_until": [msg]})
    for field, value in changes.items():
        setattr(coupon, field, value)
    await db.commit()
    await db.refresh(coupon)
    return coupon
