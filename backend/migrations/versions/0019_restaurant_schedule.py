"""Restaurant meal slots, holidays / special timings, temporary closure and busy mode.

Revision ID: 0019_restaurant_schedule
Revises: 0018_rate_card
"""

from pathlib import Path

from alembic import op

revision = "0019_restaurant_schedule"
down_revision = "0018_rate_card"
branch_labels = None
depends_on = None

SQL = Path(__file__).resolve().parent.parent / "sql" / "0019_restaurant_schedule.sql"


def _run(script: str) -> None:
    # Multi-statement script: run it through asyncpg directly, like 0006 and 0008-0018.
    op.get_bind().connection.dbapi_connection.run_async(lambda conn: conn.execute(script))


def upgrade() -> None:
    _run(SQL.read_text(encoding="utf-8"))


def downgrade() -> None:
    # Back to the 0001 open-now (per-day hours only); slots, special days and pauses are dropped.
    _run(
        """
        CREATE OR REPLACE FUNCTION restaurant_is_open_now(r restaurants) RETURNS boolean
        LANGUAGE sql STABLE AS $$
          WITH local_now AS (
            SELECT (now() AT TIME ZONE 'Asia/Kolkata') AS ts
          ), current_day AS (
            SELECT extract(isodow FROM ts)::int - 1 AS dow, ts::time AS tm,
                   (extract(isodow FROM ts)::int - 1 + 6) % 7 AS prev_dow
            FROM local_now
          )
          SELECT r.approval_status = 'approved' AND r.is_active AND r.is_accepting_orders
            AND EXISTS (
              SELECT 1 FROM business_hours bh, current_day d
              WHERE bh.restaurant_id = r.id AND NOT bh.is_closed
                AND ((bh.day_of_week = d.dow AND bh.opening_time <= bh.closing_time
                      AND d.tm >= bh.opening_time AND d.tm < bh.closing_time)
                  OR (bh.day_of_week = d.dow AND bh.opening_time > bh.closing_time
                      AND d.tm >= bh.opening_time)
                  OR (bh.day_of_week = d.prev_dow AND bh.opening_time > bh.closing_time
                      AND d.tm < bh.closing_time))
            )
        $$;
        ALTER TABLE restaurants DROP COLUMN IF EXISTS closed_until, DROP COLUMN IF EXISTS busy_until;
        DROP TABLE IF EXISTS restaurant_special_days;
        DROP TABLE IF EXISTS business_hour_slots;
        """
    )
