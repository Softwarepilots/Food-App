"""Billing: GST + distance slabs, packing charge, per-order frozen bill (#107-#109).

Revision ID: 0011_billing_slabs
Revises: 0010_partner_offers_payouts
"""

from pathlib import Path

from alembic import op

revision = "0011_billing_slabs"
down_revision = "0010_partner_offers_payouts"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0011_billing_slabs.sql"

# The view's last column as 0002 defined it (commission = subtotal x the current rate).
_OLD_COMMISSION = "coalesce(sum(o.subtotal * r.commission_rate_percent / 100), 0)"
_NEW_COMMISSION = (
    "coalesce(sum(coalesce(o.commission_amount, o.subtotal * r.commission_rate_percent / 100)), 0)"
)


def upgrade() -> None:
    script = SQL.read_text(encoding="utf-8")
    # Multi-statement script: run it through asyncpg directly, like 0006, 0008, 0009 and 0010.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    # The view first (it reads orders.commission_amount): the upgrade's own definition with the
    # commission column swapped back to 0002's, so no other column can drift.
    view = SQL.read_text(encoding="utf-8").split("CREATE OR REPLACE VIEW admin_dashboard_stats AS", 1)[1]
    if _NEW_COMMISSION not in view:
        raise RuntimeError("0011_billing_slabs.sql no longer matches its downgrade")
    old_view = view.replace(_NEW_COMMISSION, _OLD_COMMISSION)
    op.execute("CREATE OR REPLACE VIEW admin_dashboard_stats AS" + old_view)
    # Orders billed after 0011 may carry a packing charge or round-off the old total check doesn't
    # know about: keep checking new rows (NOT VALID) and validate only when every row passes.
    op.execute("ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_total_matches")
    op.execute(
        "ALTER TABLE orders ADD CONSTRAINT orders_total_matches CHECK"
        " (total_amount = subtotal + delivery_fee + tax_amount - discount_amount) NOT VALID"
    )
    op.execute(
        """
        DO $$
        BEGIN
          IF NOT EXISTS (SELECT 1 FROM orders WHERE packing_charge <> 0 OR round_off <> 0) THEN
            ALTER TABLE orders VALIDATE CONSTRAINT orders_total_matches;
          END IF;
        END $$
        """
    )
    for col in (
        "packing_charge",
        "round_off",
        "distance_m",
        "bill",
        "rates_used",
        "commission_amount",
        "commission_gst",
        "restaurant_payout",
        "rider_pay",
    ):
        op.execute(f"ALTER TABLE orders DROP COLUMN IF EXISTS {col}")
    op.execute("ALTER TABLE restaurants DROP COLUMN IF EXISTS packing_charge")
    op.execute("DROP TABLE IF EXISTS delivery_slabs")
    op.execute("DROP TABLE IF EXISTS billing_settings")
