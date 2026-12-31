from datetime import datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import Numeric, SmallInteger, text
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class BillingSettings(Base):
    """The single rates row (id = 1, migration 0011)."""

    __tablename__ = "billing_settings"

    id: Mapped[int] = mapped_column(SmallInteger, primary_key=True)
    minimum_order: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    food_gst_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2))
    service_gst_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2))
    rider_base_pay: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    rider_base_distance_m: Mapped[int]
    rider_per_km: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    # #41 refuses cash orders to a rider holding this much cash (migration 0012).
    rider_cash_limit: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    # 0018: GST included; the small-order fee applies when the food total is below small_order_below.
    platform_fee: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    small_order_fee: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    small_order_below: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class DeliverySlab(Base):
    """Delivery fee (GST included) for addresses up to max_distance_m away (migration 0011)."""

    __tablename__ = "delivery_slabs"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    max_distance_m: Mapped[int] = mapped_column(unique=True)
    fee: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    rider_pay: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))  # 0018; null = the formula
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
