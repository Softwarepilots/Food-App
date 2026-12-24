"""Wallets & weekly payout statements, rider cash limit, optional UPI IDs (#110-#120).

Revision ID: 0012_wallets
Revises: 0011_billing_slabs
"""

from pathlib import Path

from alembic import op

revision = "0012_wallets"
down_revision = "0011_billing_slabs"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0012_wallets.sql"


def upgrade() -> None:
    script = SQL.read_text(encoding="utf-8")
    # Multi-statement script: run it through asyncpg directly, like 0006 and 0008-0011.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    # The ledger goes with its tables (entries first: they point at statements). Money already
    # paid out stays recorded only in admin_audit_logs after this.
    op.execute("DROP TABLE IF EXISTS wallet_entries")
    op.execute("DROP TABLE IF EXISTS payout_statements")
    op.execute("DROP FUNCTION IF EXISTS wallet_entries_append_only()")
    op.execute("DROP FUNCTION IF EXISTS payout_statements_guard()")
    op.execute("DROP TYPE IF EXISTS wallet_entry_kind")
    op.execute("ALTER TABLE delivery_partners DROP COLUMN IF EXISTS upi_id")
    op.execute("ALTER TABLE restaurants DROP COLUMN IF EXISTS upi_id")
    op.execute("ALTER TABLE billing_settings DROP COLUMN IF EXISTS rider_cash_limit")
