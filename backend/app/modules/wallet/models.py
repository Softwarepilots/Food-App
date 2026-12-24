from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import ForeignKey, Identity, Numeric, text
from sqlalchemy.dialects.postgresql import ENUM
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base

wallet_entry_kind = ENUM(
    "earning",
    "rider_earning",
    "cash_collected",
    "cash_deposit",
    "adjustment",
    "payout",
    name="wallet_entry_kind",
    create_type=False,
)


class PayoutStatement(Base):
    """One partner's positive balance for one Mon-Sun week (migration 0012). Exactly one of
    restaurant_id / rider_id is set. Paying it (#117) sets reference/paid_at/paid_by once."""

    __tablename__ = "payout_statements"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    restaurant_id: Mapped[UUID | None] = mapped_column(ForeignKey("restaurants.id", ondelete="RESTRICT"))
    rider_id: Mapped[UUID | None]  # FK delivery_partners(user_id) in the DB; that table isn't mapped
    week_ending: Mapped[date]
    amount: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    reference: Mapped[str | None]
    paid_at: Mapped[datetime | None]
    paid_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class WalletEntry(Base):
    """One money movement (migration 0012). Append-only: a DB trigger refuses every update and
    delete except the statement job setting statement_id once."""

    __tablename__ = "wallet_entries"

    id: Mapped[int] = mapped_column(Identity(always=True), primary_key=True)
    restaurant_id: Mapped[UUID | None] = mapped_column(ForeignKey("restaurants.id", ondelete="RESTRICT"))
    rider_id: Mapped[UUID | None]  # FK delivery_partners(user_id) in the DB; that table isn't mapped
    kind: Mapped[str] = mapped_column(wallet_entry_kind)
    amount: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    order_id: Mapped[UUID | None]  # FK orders(id) in the DB; that table isn't mapped
    statement_id: Mapped[UUID | None] = mapped_column(ForeignKey("payout_statements.id", ondelete="RESTRICT"))
    note: Mapped[str | None]
    created_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id", ondelete="SET NULL"))
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
