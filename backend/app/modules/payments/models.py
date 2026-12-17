from datetime import datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import ForeignKey, Identity, text
from sqlalchemy.dialects.postgresql import ENUM, JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base

PaymentStatus = ENUM("pending", "paid", "failed", "refunded", name="payment_status", create_type=False)


class Payment(Base):
    __tablename__ = "payments"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id", ondelete="RESTRICT"))
    provider: Mapped[str] = mapped_column(server_default=text("'razorpay'"))
    provider_order_id: Mapped[str | None]
    provider_payment_id: Mapped[str | None] = mapped_column(unique=True)
    amount: Mapped[Decimal]
    status: Mapped[str] = mapped_column(PaymentStatus, server_default=text("'pending'"))
    failure_reason: Mapped[str | None]
    idempotency_key: Mapped[str | None]
    provider_metadata: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"))
    paid_at: Mapped[datetime | None]
    refunded_amount: Mapped[Decimal] = mapped_column(server_default=text("0"))
    currency: Mapped[str] = mapped_column(server_default=text("'INR'"))
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class PaymentWebhookEvent(Base):
    __tablename__ = "payment_webhook_events"

    id: Mapped[int] = mapped_column(Identity(always=True), primary_key=True)
    provider: Mapped[str]
    provider_event_id: Mapped[str]
    event_type: Mapped[str]
    payload: Mapped[dict] = mapped_column(JSONB, server_default=text("'{}'::jsonb"))
    received_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    processed_at: Mapped[datetime | None]
    processing_error: Mapped[str | None]
