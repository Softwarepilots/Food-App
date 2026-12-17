"""Optional hosted image_url for banners: migrations/sql/0003_banner_image.sql.

Revision ID: 0003_banner_image
Revises: 0002_commerce_admin
"""

from pathlib import Path

from alembic import op

revision = "0003_banner_image"
down_revision = "0002_commerce_admin"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0003_banner_image.sql"


def _script() -> str:
    # Alembic already wraps the migration in a transaction; drop the file's own BEGIN/COMMIT.
    lines = SQL.read_text(encoding="utf-8").splitlines()
    return "\n".join(ln for ln in lines if ln.strip().upper() not in ("BEGIN;", "COMMIT;"))


def upgrade() -> None:
    script = _script()
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    raise NotImplementedError("Not supported. Restore from a backup instead.")
