from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import ForeignKey, Numeric, SmallInteger, text
from sqlalchemy.dialects.postgresql import ARRAY, ENUM, TEXT
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base

approval_status = ENUM("pending", "approved", "rejected", name="approval_status", create_type=False)
document_type = ENUM(
    "fssai_license", "pan_card", "gstin_certificate", name="restaurant_document_type", create_type=False
)


class Restaurant(Base):
    __tablename__ = "restaurants"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    owner_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="RESTRICT"), unique=True)
    name: Mapped[str]
    description: Mapped[str | None]
    address_line: Mapped[str]
    city: Mapped[str]
    latitude: Mapped[Decimal] = mapped_column(Numeric(9, 6))
    longitude: Mapped[Decimal] = mapped_column(Numeric(9, 6))
    cover_image_url: Mapped[str | None]
    cuisine_tags: Mapped[list[str]] = mapped_column(ARRAY(TEXT), server_default=text("'{}'"))
    avg_prep_time_minutes: Mapped[int] = mapped_column(SmallInteger, server_default=text("30"))
    # km #13 lists the restaurant within; NULL = no limit (#106, migration 0010).
    delivery_radius_km: Mapped[Decimal | None] = mapped_column(Numeric(4, 1))

    pan_number: Mapped[str]
    fssai_number: Mapped[str]
    shop_license_number: Mapped[str]
    gst_number: Mapped[str | None]

    approval_status: Mapped[str] = mapped_column(approval_status, server_default="pending")
    rejection_reason: Mapped[str | None]
    reviewed_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    reviewed_at: Mapped[datetime | None]

    is_active: Mapped[bool] = mapped_column(server_default=text("true"))
    is_accepting_orders: Mapped[bool] = mapped_column(server_default=text("false"))

    average_rating: Mapped[Decimal] = mapped_column(Numeric(3, 2), server_default=text("0"))
    total_reviews: Mapped[int] = mapped_column(server_default=text("0"))
    # Admin-set cut of every delivered order's subtotal (A9 Restaurants table).
    commission_rate_percent: Mapped[Decimal] = mapped_column(Numeric(5, 2), server_default=text("15.00"))
    # Admin-set packing charge added to every bill (#63, migration 0011).
    packing_charge: Mapped[Decimal] = mapped_column(Numeric(10, 2), server_default=text("0"))
    # Temporary Closure / Busy Mode (#133, migration 0019): no orders before these times.
    closed_until: Mapped[datetime | None]
    busy_until: Mapped[datetime | None]

    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class RestaurantDocument(Base):
    """FSSAI / PAN / GSTIN proof (migration 0002). One row per restaurant and type; a re-upload
    updates the row and the DB trigger sends it back to `pending` review."""

    __tablename__ = "restaurant_documents"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    restaurant_id: Mapped[UUID] = mapped_column(ForeignKey("restaurants.id", ondelete="CASCADE"))
    document_type: Mapped[str] = mapped_column(document_type)
    document_number: Mapped[str]

    storage_bucket: Mapped[str] = mapped_column(server_default=text("'documents'"))
    storage_path: Mapped[str] = mapped_column(unique=True)
    original_filename: Mapped[str | None]
    content_type: Mapped[str]
    file_size_bytes: Mapped[int]

    expiry_date: Mapped[date | None]
    uploaded_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))

    verification_status: Mapped[str] = mapped_column(approval_status, server_default="pending")
    rejection_reason: Mapped[str | None]
    reviewed_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    reviewed_at: Mapped[datetime | None]

    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
