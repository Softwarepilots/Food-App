"""Restaurant compliance documents: FSSAI licence, PAN card, GSTIN certificate.

Revision ID: 0002_restaurant_documents
Revises: 0001_baseline
"""

from pathlib import Path

from alembic import op

revision = "0002_restaurant_documents"
down_revision = "0001_baseline"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0002_restaurant_documents.sql"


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
    op.execute("DROP TABLE IF EXISTS restaurant_documents")
    op.execute("DROP FUNCTION IF EXISTS restaurant_documents_reset_review()")
    op.execute("DROP TYPE IF EXISTS restaurant_document_type")
