from datetime import datetime
from decimal import Decimal
from typing import Annotated

from pydantic import BaseModel, Field

Money = Annotated[Decimal, Field(max_digits=10, decimal_places=2)]
Percent = Annotated[Decimal, Field(ge=0, le=28, decimal_places=2)]  # billing_settings GST CHECKs


class SlabIn(BaseModel):
    """One delivery slab. Ranges are checked in the service so errors land on `details.slabs`."""

    max_distance_km: Annotated[Decimal, Field(decimal_places=3)]
    fee: Money
    # The Pilot's pay for this slab (0018); null = the base + per-km formula.
    rider_pay: Money | None = None


class SlabOut(BaseModel):
    max_distance_km: Decimal  # "2.0"
    fee: Decimal  # GST included
    rider_pay: Decimal | None  # null = the base + per-km formula


class BillingSettingsIn(BaseModel):
    """#109. Mirrors the billing_settings / delivery_slabs CHECKs (migration 0011)."""

    minimum_order: Annotated[Decimal, Field(ge=0, le=5000, decimal_places=2)]
    food_gst_percent: Percent
    service_gst_percent: Percent
    rider_base_pay: Annotated[Decimal, Field(ge=0, max_digits=10, decimal_places=2)]
    rider_base_distance_km: Annotated[Decimal, Field(ge=0, le=50, decimal_places=3)]
    rider_per_km: Annotated[Decimal, Field(ge=0, max_digits=10, decimal_places=2)]
    # Optional so an older admin app still saves; null/absent keeps the current limit.
    rider_cash_limit: Annotated[Decimal, Field(ge=0, le=50000, decimal_places=2)] | None = None
    # 0018, GST included; optional so an older admin app still saves. Mirrors the CHECKs.
    platform_fee: Annotated[Decimal, Field(ge=0, le=500, decimal_places=2)] | None = None
    small_order_fee: Annotated[Decimal, Field(ge=0, le=500, decimal_places=2)] | None = None
    small_order_below: Annotated[Decimal, Field(ge=0, le=5000, decimal_places=2)] | None = None
    slabs: list[SlabIn]


class BillingSettingsOut(BaseModel):
    """#108 / #109 `BillingSettings`."""

    minimum_order: Decimal
    food_gst_percent: Decimal
    service_gst_percent: Decimal
    rider_base_pay: Decimal
    rider_base_distance_km: Decimal
    rider_per_km: Decimal
    rider_cash_limit: Decimal
    platform_fee: Decimal
    small_order_fee: Decimal
    small_order_below: Decimal
    slabs: list[SlabOut]
    updated_at: datetime | None
