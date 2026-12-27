"""Terms acceptances: who accepted which terms version, and when (#66 terms_version).

Revision ID: 0013_terms_acceptances
Revises: 0012_wallets
"""

from pathlib import Path

from alembic import op

revision = "0013_terms_acceptances"
down_revision = "0012_wallets"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0013_terms_acceptances.sql"


def upgrade() -> None:
    script = SQL.read_text(encoding="utf-8")
    # Multi-statement script: run it through asyncpg directly, like 0006 and 0008-0012.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    op.execute("DROP TABLE IF EXISTS terms_acceptances")
    op.execute("DROP FUNCTION IF EXISTS terms_acceptances_append_only()")
