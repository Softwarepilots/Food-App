"""In-app chat between an order's customer and its assigned rider (#75 / #76).

Revision ID: 0006_order_messages
Revises: 0005_merge_heads
"""

from pathlib import Path

from alembic import op

revision = "0006_order_messages"
down_revision = "0005_merge_heads"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0006_order_messages.sql"


def upgrade() -> None:
    script = SQL.read_text(encoding="utf-8")
    # Multi-statement script: run it through asyncpg directly, like 0004.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    op.execute("DROP TABLE IF EXISTS order_messages")
