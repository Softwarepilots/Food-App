from datetime import UTC, datetime
from decimal import ROUND_HALF_UP, Decimal
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFound, ValidationFailed
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.coupons import repository as repo
from app.modules.coupons.models import Coupon
from app.modules.coupons.schemas import CouponCreateIn, CouponPatchIn

_PAISA = Decimal("0.01")


def _error(msg: str) -> ValidationFailed:
    # Surfaced next to the coupon field on Checkout, not a generic/blank error.
    return ValidationFailed(msg, {"code": [msg]})


async def active_list(db: AsyncSession) -> list[Coupon]:
    return await repo.active_list(db)


def _discount_for(coupon: Coupon, subtotal: Decimal) -> Decimal:
    if coupon.discount_type == "percentage":
        raw = subtotal * coupon.discount_value / 100
        if coupon.max_discount_amount is not None:
            raw = min(raw, coupon.max_discount_amount)
    else:
        raw = coupon.discount_value
    return min(raw, subtotal).quantize(_PAISA, ROUND_HALF_UP)


async def validate(
    db: AsyncSession, *, code: str, subtotal: Decimal, consume: bool = False
) -> tuple[Coupon, Decimal]:
    """Checks a coupon against `subtotal` and returns (coupon, discount_amount).
    `consume=True` (order placement) locks the row and bumps times_used in this
    transaction; `consume=False` (checkout preview) only reads, unlocked."""
    coupon = await repo.by_code_for_update(db, code) if consume else await repo.by_code(db, code)
    if coupon is None:
        raise _error("This coupon code doesn't exist.")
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
