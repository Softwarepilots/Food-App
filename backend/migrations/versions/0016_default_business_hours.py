"""Default business hours (09:00-23:00 daily) for restaurants that have none.

Revision ID: 0016_default_business_hours
Revises: 0015_rider_pickup
"""

from pathlib import Path

from alembic import op

revision = "0016_default_business_hours"
down_revision = "0015_rider_pickup"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0016_default_business_hours.sql"


def upgrade() -> None:
    op.execute(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    # Data-only: the seeded rows can't be told apart from hours an owner saved later.
    pass
