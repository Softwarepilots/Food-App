"""Seed restaurant_categories for the Home category chips (#14, #86/#87).

Revision ID: 0007_seed_restaurant_categories
Revises: 0006_order_messages
"""

from pathlib import Path

from alembic import op

revision = "0007_seed_restaurant_categories"
down_revision = "0006_order_messages"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0007_seed_restaurant_categories.sql"
SLUGS = (
    "biryani",
    "south-indian",
    "north-indian",
    "chinese",
    "seafood",
    "pizza",
    "burgers",
    "rolls",
    "tiffin",
    "meals",
    "desserts",
    "beverages",
)


def upgrade() -> None:
    op.execute(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    # Links to these categories cascade away with them.
    slugs = ", ".join(f"'{s}'" for s in SLUGS)
    op.execute(f"DELETE FROM restaurant_categories WHERE slug IN ({slugs})")  # noqa: S608
