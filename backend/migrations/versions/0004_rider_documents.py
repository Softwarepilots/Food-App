"""Rider KYC: identity files, live selfie and payout bank account (Setup screen D4).

Revision ID: 0004_rider_documents
Revises: 0002_restaurant_documents (see the note on down_revision)
"""

from pathlib import Path

from alembic import op

revision = "0004_rider_documents"
# The live database is already at 0003_banner_image, whose file is missing from this repository. When it
# arrives, change this to "0003_banner_image". The SQL is safe to run again on that database.
down_revision = "0002_restaurant_documents"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0004_rider_documents.sql"


def _script() -> str:
    # Same as 0001: Alembic already wraps the migration in a transaction; drop the file's own BEGIN/COMMIT.
    lines = SQL.read_text(encoding="utf-8").splitlines()
    return "\n".join(ln for ln in lines if ln.strip().upper() not in ("BEGIN;", "COMMIT;"))


def upgrade() -> None:
    script = _script()
    # Multi-statement script (with a $$ function body): run it through asyncpg directly.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    # Drops the rows only; the files stay in the "documents" bucket until removed there.
    op.execute("DROP TABLE IF EXISTS rider_bank_accounts, rider_documents")
    op.execute("DROP TYPE IF EXISTS rider_document_type")
