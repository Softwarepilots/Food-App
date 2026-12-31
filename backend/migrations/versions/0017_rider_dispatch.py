"""Nearby dispatch: rider_assigned_at, rider movement, idle releases.

Revision ID: 0017_rider_dispatch
Revises: 0016_default_business_hours
"""

from pathlib import Path

from alembic import op

revision = "0017_rider_dispatch"
down_revision = "0016_default_business_hours"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0017_rider_dispatch.sql"


def _run(script: str) -> None:
    # Multi-statement script: run it through asyncpg directly, like 0006 and 0008-0012.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def upgrade() -> None:
    _run(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    _run(
        """
        CREATE OR REPLACE FUNCTION orders_rider_locked() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
          IF OLD.delivery_partner_id IS NOT NULL
             AND NEW.delivery_partner_id IS DISTINCT FROM OLD.delivery_partner_id THEN
            RAISE EXCEPTION 'Order % already has a rider', OLD.order_number;
          END IF;
          RETURN NEW;
        END $$;
        DROP TABLE IF EXISTS order_rider_releases;
        ALTER TABLE delivery_partner_locations DROP COLUMN IF EXISTS moved_at,
          DROP COLUMN IF EXISTS anchor_latitude, DROP COLUMN IF EXISTS anchor_longitude;
        ALTER TABLE orders DROP COLUMN IF EXISTS rider_assigned_at;
        """
    )
