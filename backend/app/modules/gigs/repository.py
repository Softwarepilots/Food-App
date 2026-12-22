from uuid import UUID

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

# "Not over yet" in Karaikal time: a slot stays listed until it ends.
_UPCOMING = "(s.shift_date + s.end_time) > (now() AT TIME ZONE 'Asia/Kolkata')"
_COLUMNS = (
    "s.id, s.shift_date AS date, s.start_time, s.end_time, s.rate_min_per_hour, s.rate_max_per_hour,"
    " s.is_peak, s.capacity, s.booked_count, s.booked_count >= s.capacity AS is_full,"
    " EXISTS (SELECT 1 FROM shift_bookings b WHERE b.shift_id = s.id AND b.partner_id = :me"
    " AND b.status = 'booked') AS is_booked_by_me"
)


async def upcoming(db: AsyncSession, me: UUID, offset: int, limit: int) -> tuple[list[dict], int]:
    """P1: slots that haven't ended, soonest first (shifts_upcoming_idx)."""
    total = await db.scalar(text(f"SELECT count(*) FROM shifts s WHERE {_UPCOMING}"))  # noqa: S608
    rows = await db.execute(
        text(
            f"SELECT {_COLUMNS} FROM shifts s WHERE {_UPCOMING}"  # noqa: S608 (fixed fragments only)
            " ORDER BY s.shift_date, s.start_time OFFSET :off LIMIT :lim"
        ),
        {"me": me, "off": offset, "lim": limit},
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def mine(db: AsyncSession, me: UUID) -> list[dict]:
    """P2: the rider's active bookings that haven't ended, soonest first."""
    rows = await db.execute(
        text(
            f"SELECT {_COLUMNS} FROM shifts s JOIN shift_bookings b ON b.shift_id = s.id"  # noqa: S608
            f" WHERE b.partner_id = :me AND b.status = 'booked' AND {_UPCOMING}"
            " ORDER BY s.shift_date, s.start_time"
        ),
        {"me": me},
    )
    return [dict(m) for m in rows.mappings()]


async def one(db: AsyncSession, me: UUID, shift_id: UUID) -> dict | None:
    rows = await db.execute(
        text(
            f"SELECT {_COLUMNS}, (s.shift_date + s.start_time) <= (now() AT TIME ZONE 'Asia/Kolkata')"  # noqa: S608
            " AS has_started FROM shifts s WHERE s.id = :s"
        ),
        {"me": me, "s": shift_id},
    )
    m = rows.mappings().first()
    return dict(m) if m else None


async def book(db: AsyncSession, me: UUID, shift_id: UUID) -> None:
    # Only the INSERT: the trigger adds 1 to booked_count, or raises "Shift is full" (-> 409).
    await db.execute(
        text("INSERT INTO shift_bookings (shift_id, partner_id) VALUES (:s, :me)"), {"s": shift_id, "me": me}
    )


async def cancel(db: AsyncSession, me: UUID, shift_id: UUID) -> bool:
    """False when there was no active booking. The trigger takes 1 off booked_count."""
    row = await db.execute(
        text(
            "UPDATE shift_bookings SET status = 'cancelled', cancelled_at = now()"
            " WHERE shift_id = :s AND partner_id = :me AND status = 'booked' RETURNING id"
        ),
        {"s": shift_id, "me": me},
    )
    return row.first() is not None


async def create(db: AsyncSession, values: dict) -> UUID:
    return await db.scalar(
        text(
            "INSERT INTO shifts (city, shift_date, start_time, end_time, rate_min_per_hour,"
            " rate_max_per_hour, is_peak, capacity) VALUES (:city, :date, :start_time, :end_time,"
            " :rate_min_per_hour, :rate_max_per_hour, :is_peak, :capacity) RETURNING id"
        ),
        values,
    )
