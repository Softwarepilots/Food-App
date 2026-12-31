"""Karaikal rate card: Pilot pay per slab, platform + small-order fees, new slabs.

Revision ID: 0018_rate_card
Revises: 0017_rider_dispatch
"""

from pathlib import Path

from alembic import op

revision = "0018_rate_card"
down_revision = "0017_rider_dispatch"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0018_rate_card.sql"


def _run(script: str) -> None:
    # Multi-statement script: run it through asyncpg directly, like 0006 and 0008-0012.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def upgrade() -> None:
    _run(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    # The slabs and minimum order stay as the sheet set them (no copy of the old ones is kept).
    _run(
        """
        ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_total_matches;
        ALTER TABLE orders ADD CONSTRAINT orders_total_matches CHECK (
          total_amount = subtotal + packing_charge + delivery_fee + tax_amount - discount_amount + round_off
        ) NOT VALID;
        ALTER TABLE orders DROP COLUMN IF EXISTS extra_fees;
        ALTER TABLE delivery_slabs DROP COLUMN IF EXISTS rider_pay;
        ALTER TABLE billing_settings DROP COLUMN IF EXISTS platform_fee,
          DROP COLUMN IF EXISTS small_order_fee, DROP COLUMN IF EXISTS small_order_below;
        """
    )
