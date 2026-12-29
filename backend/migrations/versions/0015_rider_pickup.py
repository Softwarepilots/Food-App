"""Rider pickup handover: rider_arrived_at and a 4-digit pickup_code on orders.

Revision ID: 0015_rider_pickup
Revises: 0014_banner_links
"""

from pathlib import Path

from alembic import op

revision = "0015_rider_pickup"
down_revision = "0014_banner_links"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0015_rider_pickup.sql"


def upgrade() -> None:
    op.execute(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    op.execute(
        "ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_pickup_code_format, "
        "DROP COLUMN IF EXISTS pickup_code, DROP COLUMN IF EXISTS rider_arrived_at"
    )
