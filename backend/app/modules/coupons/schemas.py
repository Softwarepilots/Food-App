from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator

Code = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^[A-Za-z0-9_-]{3,20}$")]
Description = Annotated[str, StringConstraints(strip_whitespace=True, max_length=200)]
DiscountType = Literal["percentage", "flat"]


class CouponOut(BaseModel):
    """Coupon in docs/api-db/README.md — shown to customers (active only) and admins (all)."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    code: str
    description: str | None
    discount_type: DiscountType
    discount_value: Decimal
    max_discount_amount: Decimal | None
    min_order_value: Decimal
    usage_limit: int | None
    times_used: int
    valid_from: datetime | None
    valid_until: datetime | None
    is_active: bool
    created_at: datetime


class CouponCreateIn(BaseModel):
    """Admin: create a coupon (A6)."""

    code: Code
    description: Description | None = None
    discount_type: DiscountType
    discount_value: Annotated[Decimal, Field(gt=0)]
    max_discount_amount: Annotated[Decimal, Field(gt=0)] | None = None
    min_order_value: Annotated[Decimal, Field(ge=0)] = Decimal("0")
    usage_limit: Annotated[int, Field(gt=0)] | None = None
    valid_from: datetime | None = None
    valid_until: datetime | None = None

    @model_validator(mode="after")
    def _checks(self) -> "CouponCreateIn":
        # Mirrors coupons_percentage_in_range / coupons_valid_window, so the app gets a field error.
        if self.discount_type == "percentage" and self.discount_value > 100:
            raise ValueError("A percentage discount can't exceed 100.")
        if self.valid_from and self.valid_until and self.valid_until <= self.valid_from:
            raise ValueError("Valid-until must be after valid-from.")
        return self


class CouponPatchIn(BaseModel):
    """Admin: edit or disable a coupon. Only sent fields are changed."""

    description: Description | None = None
    discount_value: Annotated[Decimal, Field(gt=0)] | None = None
    max_discount_amount: Annotated[Decimal, Field(gt=0)] | None = None
    min_order_value: Annotated[Decimal, Field(ge=0)] | None = None
    usage_limit: Annotated[int, Field(gt=0)] | None = None
    valid_from: datetime | None = None
    valid_until: datetime | None = None
    is_active: bool | None = None


class CouponValidateIn(BaseModel):
    """Customer: preview a coupon's discount at checkout, before placing the order."""

    code: Code
    subtotal: Annotated[Decimal, Field(ge=0)]


class CouponValidateOut(BaseModel):
    coupon: CouponOut
    discount_amount: Decimal
