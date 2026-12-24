"""Garuda Partner round 2: restaurant coupons, payout bank account, delivery radius (#99-#106).

Revision ID: 0010_partner_offers_payouts
Revises: 0009_partner_phone_login
"""

from pathlib import Path

from alembic import op

revision = "0010_partner_offers_payouts"
down_revision = "0009_partner_phone_login"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0010_partner_offers_payouts.sql"


def upgrade() -> None:
    script = SQL.read_text(encoding="utf-8")
    # Multi-statement script: run it through asyncpg directly, like 0006, 0008 and 0009.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    # Bank accounts go with their table. Restaurant coupons are switched off first, so they don't
    # become platform-wide coupons once restaurant_id is gone.
    op.execute("DROP TABLE IF EXISTS restaurant_bank_accounts")
    op.execute("UPDATE coupons SET is_active = false WHERE restaurant_id IS NOT NULL")
    op.execute("DROP INDEX IF EXISTS coupons_restaurant_idx")
    op.execute("ALTER TABLE coupons DROP COLUMN IF EXISTS restaurant_id")
    op.execute("ALTER TABLE restaurants DROP CONSTRAINT IF EXISTS restaurants_delivery_radius_range")
    op.execute("UPDATE restaurants SET delivery_radius_km = 10 WHERE delivery_radius_km IS NULL")
    op.execute("ALTER TABLE restaurants ALTER COLUMN delivery_radius_km TYPE numeric(5,2)")
    op.execute("ALTER TABLE restaurants ALTER COLUMN delivery_radius_km SET DEFAULT 10")
    op.execute("ALTER TABLE restaurants ALTER COLUMN delivery_radius_km SET NOT NULL")
    op.execute(
        "ALTER TABLE restaurants ADD CONSTRAINT restaurants_delivery_radius_km_check"
        " CHECK (delivery_radius_km > 0)"
    )
