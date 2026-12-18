"""Baseline: the full schema from migrations/sql/0001_baseline.sql.

Revision ID: 0001_baseline
Revises:
"""

from pathlib import Path

from alembic import op

revision = "0001_baseline"
down_revision = None
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0001_baseline.sql"


def _script() -> str:
    # Alembic already wraps the migration in a transaction; drop the file's own BEGIN/COMMIT.
    lines = SQL.read_text(encoding="utf-8").splitlines()
    return "\n".join(ln for ln in lines if ln.strip().upper() not in ("BEGIN;", "COMMIT;"))


def upgrade() -> None:
    script = _script()
    # Multi-statement script: run it through asyncpg directly (simple query protocol).
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    raise NotImplementedError("Baseline can't be downgraded. Restore from a backup instead.")
