"""Garuda Pilot phone login: riders may have no email/password, plus users.gender (#66).

Revision ID: 0008_pilot_phone_login
Revises: 0007_seed_restaurant_categories
"""

from pathlib import Path

from alembic import op

revision = "0008_pilot_phone_login"
down_revision = "0007_seed_restaurant_categories"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0008_pilot_phone_login.sql"


def upgrade() -> None:
    script = SQL.read_text(encoding="utf-8")
    # Multi-statement script: run it through asyncpg directly, like 0006.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def downgrade() -> None:
    # Fails while phone-only riders exist: give them an email + password (or remove them) first.
    op.execute("ALTER TABLE users DROP COLUMN IF EXISTS gender")
    op.execute("ALTER TABLE users DROP CONSTRAINT IF EXISTS users_password_roles_have_credentials")
    op.execute(
        "ALTER TABLE users ADD CONSTRAINT users_password_roles_have_credentials CHECK ("
        "role = 'customer' OR (email IS NOT NULL AND password_hash IS NOT NULL))"
    )
