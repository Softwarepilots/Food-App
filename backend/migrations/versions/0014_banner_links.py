"""Banner links: what a Home banner opens (a restaurant, a category or Offers).

Revision ID: 0014_banner_links
Revises: 0013_terms_acceptances
"""

from pathlib import Path

from alembic import op

revision = "0014_banner_links"
down_revision = "0013_terms_acceptances"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0014_banner_links.sql"


def upgrade() -> None:
    op.execute(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    op.execute(
        "ALTER TABLE banners DROP CONSTRAINT IF EXISTS banners_link_check, "
        "DROP COLUMN IF EXISTS link_value, DROP COLUMN IF EXISTS link_type"
    )
