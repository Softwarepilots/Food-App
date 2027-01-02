from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings


async def create_partner(
    db: AsyncSession, user_id: UUID, vehicle_type: str, vehicle_number: str, license_number: str
) -> dict | None:
    """None when the rider already has a profile (user_id is the PK). ON CONFLICT keeps a
    double tap from turning into a database error."""
    row = await db.execute(
        text(
            "INSERT INTO delivery_partners (user_id, vehicle_type, vehicle_number, license_number)"
            " VALUES (:u, CAST(:t AS vehicle_type), :v, :l)"
            " ON CONFLICT (user_id) DO NOTHING"
            " RETURNING user_id, vehicle_type::text AS vehicle_type, vehicle_number, license_number,"
            " status::text AS status, is_verified, rating_avg, total_deliveries, upi_id"
        ),
        {"u": user_id, "t": vehicle_type, "v": vehicle_number, "l": license_number},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def partner_of(db: AsyncSession, user_id: UUID) -> dict | None:
    """The rider's own profile (user_id is the PK): 0 or 1 rows."""
    row = await db.execute(
        text(
            "SELECT user_id, vehicle_type::text AS vehicle_type, vehicle_number, license_number,"
            " status::text AS status, is_verified, rating_avg, total_deliveries, upi_id"
            " FROM delivery_partners WHERE user_id = :u"
        ),
        {"u": user_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


# ---------- Setup documents and bank account (D4) ----------
async def documents_of(db: AsyncSession, user_id: UUID) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT document_type::text AS document_type, original_filename, content_type, file_size_bytes,"
            " updated_at, storage_path FROM rider_documents WHERE user_id = :u ORDER BY document_type"
        ),
        {"u": user_id},
    )
    return [dict(m) for m in rows.mappings()]


async def document_path_for_update(db: AsyncSession, user_id: UUID, document_type: str) -> str | None:
    """The stored file's path, locked so two uploads of the same type can't both think it's theirs
    to delete. Must run before save_document: afterwards the old path is gone."""
    return await db.scalar(
        text(
            "SELECT storage_path FROM rider_documents"
            " WHERE user_id = :u AND document_type = CAST(:t AS rider_document_type) FOR UPDATE"
        ),
        {"u": user_id, "t": document_type},
    )


async def save_document(db: AsyncSession, values: dict) -> dict:
    """Insert, or replace that type's file."""
    row = await db.execute(
        text(
            "INSERT INTO rider_documents (user_id, document_type, storage_bucket, storage_path,"
            " original_filename, content_type, file_size_bytes)"
            " VALUES (:user_id, CAST(:document_type AS rider_document_type), :storage_bucket, :storage_path,"
            " :original_filename, :content_type, :file_size_bytes)"
            " ON CONFLICT (user_id, document_type) DO UPDATE SET storage_bucket = EXCLUDED.storage_bucket,"
            " storage_path = EXCLUDED.storage_path, original_filename = EXCLUDED.original_filename,"
            " content_type = EXCLUDED.content_type, file_size_bytes = EXCLUDED.file_size_bytes"
            " RETURNING document_type::text AS document_type, original_filename, content_type,"
            " file_size_bytes, updated_at"
        ),
        values,
    )
    return dict(row.mappings().one())


async def save_bank_account(db: AsyncSession, user_id: UUID, account_number: str, ifsc_code: str) -> None:
    await db.execute(
        text(
            "INSERT INTO rider_bank_accounts (user_id, account_number, ifsc_code) VALUES (:u, :a, :i)"
            " ON CONFLICT (user_id) DO UPDATE SET account_number = EXCLUDED.account_number,"
            " ifsc_code = EXCLUDED.ifsc_code"
        ),
        {"u": user_id, "a": account_number, "i": ifsc_code},
    )


async def has_bank_account(db: AsyncSession, user_id: UUID) -> bool:
    return bool(await db.scalar(text("SELECT 1 FROM rider_bank_accounts WHERE user_id = :u"), {"u": user_id}))


async def set_status(db: AsyncSession, user_id: UUID, status: str) -> None:
    await db.execute(
        text("UPDATE delivery_partners SET status = CAST(:s AS partner_status) WHERE user_id = :u"),
        {"s": status, "u": user_id},
    )


async def set_on_delivery(db: AsyncSession, user_id: UUID) -> None:
    await db.execute(
        text("UPDATE delivery_partners SET status = 'on_delivery' WHERE user_id = :u"), {"u": user_id}
    )


async def finish_delivery(db: AsyncSession, user_id: UUID) -> None:
    """One more delivery on the count; back online unless the rider still carries another order
    (call after the delivered order left the active statuses)."""
    await db.execute(
        text(
            "UPDATE delivery_partners SET total_deliveries = total_deliveries + 1,"
            " status = CASE WHEN EXISTS (SELECT 1 FROM orders WHERE delivery_partner_id = :u"
            "   AND status IN ('ready_for_pickup', 'out_for_delivery'))"
            " THEN 'on_delivery'::partner_status ELSE 'online'::partner_status END"
            " WHERE user_id = :u"
        ),
        {"u": user_id},
    )


async def set_online(db: AsyncSession, user_id: UUID) -> None:
    await db.execute(
        text("UPDATE delivery_partners SET status = 'online' WHERE user_id = :u"), {"u": user_id}
    )


async def active_orders(db: AsyncSession, user_id: UUID) -> list[dict]:
    """The orders this rider holds right now (assigned and not finished), oldest first."""
    rows = await db.execute(
        text(
            "SELECT id, status::text AS status, restaurant_id FROM orders"
            " WHERE delivery_partner_id = :u AND status IN ('ready_for_pickup', 'out_for_delivery')"
            " ORDER BY created_at"
        ),
        {"u": user_id},
    )
    return [dict(m) for m in rows.mappings()]


# ---------- live location (#70) ----------
async def active_delivery_ids(db: AsyncSession, user_id: UUID) -> list[UUID]:
    """The orders this rider holds right now (up to settings.rider_max_orders), newest first: on
    the way to the restaurant (0017: so an idle Pilot can be noticed) or out for delivery."""
    rows = await db.scalars(
        text(
            "SELECT id FROM orders WHERE delivery_partner_id = :u"
            " AND status IN ('ready_for_pickup', 'out_for_delivery') ORDER BY created_at DESC"
        ),
        {"u": user_id},
    )
    return list(rows)


async def save_location(
    db: AsyncSession, user_id: UUID, latitude: Decimal, longitude: Decimal, heading: Decimal | None
) -> datetime:
    """Keep only the latest point per rider (the table's PK is partner_id). `moved_at` moves on
    only when the rider is more than RIDER_MOVE_M from the anchor (where they last moved to), so
    GPS jitter while standing still doesn't count as moving (0017's idle release)."""
    return await db.scalar(
        text(
            # Constant fragments only (_MOVED_SQL); every value is a bound parameter.
            "INSERT INTO delivery_partner_locations AS l (partner_id, latitude, longitude, heading,"  # noqa: S608
            " recorded_at, moved_at, anchor_latitude, anchor_longitude)"
            " VALUES (:u, :lat, :lng, :h, now(), now(), :lat, :lng)"
            " ON CONFLICT (partner_id) DO UPDATE SET latitude = EXCLUDED.latitude,"
            " longitude = EXCLUDED.longitude, heading = EXCLUDED.heading, recorded_at = EXCLUDED.recorded_at,"
            " moved_at = CASE WHEN " + _MOVED_SQL + " THEN now() ELSE l.moved_at END,"
            " anchor_latitude = CASE WHEN " + _MOVED_SQL + " THEN EXCLUDED.latitude"
            " ELSE l.anchor_latitude END,"
            " anchor_longitude = CASE WHEN " + _MOVED_SQL + " THEN EXCLUDED.longitude"
            " ELSE l.anchor_longitude END"
            " RETURNING recorded_at"
        ),
        {"u": user_id, "lat": latitude, "lng": longitude, "h": heading, "move_m": settings.rider_move_m},
    )


def _metres_sql(lat1: str, lng1: str, lat2: str, lng2: str) -> str:
    """Haversine metres between two points given as SQL column expressions (never user input)."""
    return (
        f"(6371000 * 2 * asin(least(1, sqrt(power(sin(radians({lat2}::float8 - {lat1}::float8) / 2), 2)"
        f" + cos(radians({lat1}::float8)) * cos(radians({lat2}::float8))"
        f" * power(sin(radians({lng2}::float8 - {lng1}::float8) / 2), 2)))))"
    )


# No anchor yet (rows from before 0017) counts as moved.
_MOVED_SQL = (
    "(l.anchor_latitude IS NULL OR "
    + _metres_sql("l.anchor_latitude", "l.anchor_longitude", "EXCLUDED.latitude", "EXCLUDED.longitude")
    + " > :move_m)"
)
_NEAR_RESTAURANT_SQL = _metres_sql("l.latitude", "l.longitude", "r.latitude", "r.longitude")


# ---------- idle release (0017, arq worker) ----------
async def idle_assignments(db: AsyncSession, idle_min: int, geofence_m: int) -> list[dict]:
    """Orders a Pilot accepted `idle_min`+ minutes ago and still hasn't reached: no Arrived tap and
    not standing at the restaurant (a Pilot there who forgot to tap Arrived keeps it). Moving
    doesn't count any more (Jan 2027): a Pilot who isn't there in time loses the order."""
    rows = await db.execute(
        text(
            # Constant fragments only (_NEAR_RESTAURANT_SQL); every value is a bound parameter.
            "SELECT o.id, o.order_number, o.delivery_partner_id AS rider_id FROM orders o"  # noqa: S608
            " JOIN restaurants r ON r.id = o.restaurant_id"
            " LEFT JOIN delivery_partner_locations l ON l.partner_id = o.delivery_partner_id"
            " WHERE o.status = 'ready_for_pickup' AND o.delivery_partner_id IS NOT NULL"
            " AND o.rider_arrived_at IS NULL"
            " AND o.rider_assigned_at < now() - make_interval(mins => :idle)"
            " AND (l.partner_id IS NULL OR r.latitude IS NULL OR " + _NEAR_RESTAURANT_SQL + " > :geofence)"
            " ORDER BY o.rider_assigned_at"
        ),
        {"idle": idle_min, "geofence": geofence_m},
    )
    return [dict(m) for m in rows.mappings()]


async def release_order(db: AsyncSession, order_id: UUID, rider_id: UUID, reason: str) -> bool:
    """Take the rider off the order and log it. False if it changed meanwhile (the rider tapped
    Arrived, someone cancelled): the UPDATE re-checks every condition under the row lock."""
    released = await db.scalar(
        text(
            "UPDATE orders SET delivery_partner_id = NULL, pickup_code = NULL, rider_assigned_at = NULL"
            " WHERE id = :o AND delivery_partner_id = :r AND status = 'ready_for_pickup'"
            " AND rider_arrived_at IS NULL RETURNING id"
        ),
        {"o": order_id, "r": rider_id},
    )
    if released is None:
        return False
    await db.execute(
        text("INSERT INTO order_rider_releases (order_id, rider_id, reason) VALUES (:o, :r, :why)"),
        {"o": order_id, "r": rider_id, "why": reason},
    )
    return True


async def decline_order(db: AsyncSession, order_id: UUID, rider_id: UUID) -> bool:
    """Log the Pilot's "no" to an open, unassigned order. False if it isn't open any more."""
    row = await db.scalar(
        text(
            "INSERT INTO order_rider_releases (order_id, rider_id, reason)"
            " SELECT o.id, :r, 'declined' FROM orders o"
            " WHERE o.id = :o AND o.status = 'ready_for_pickup' AND o.delivery_partner_id IS NULL"
            " AND NOT EXISTS (SELECT 1 FROM order_rider_releases x"
            "   WHERE x.order_id = o.id AND x.rider_id = :r AND x.reason = 'declined')"
            " RETURNING id"
        ),
        {"o": order_id, "r": rider_id},
    )
    if row is not None:
        return True
    # Already declined before: still a success.
    return bool(
        await db.scalar(
            text(
                "SELECT 1 FROM order_rider_releases WHERE order_id = :o AND rider_id = :r"
                " AND reason = 'declined'"
            ),
            {"o": order_id, "r": rider_id},
        )
    )


# ---------- admin (A7) ----------
async def admin_partners(
    db: AsyncSession, is_verified: bool | None, offset: int, limit: int
) -> tuple[list[dict], int]:
    """#50: newest riders first (delivery_partners_verified_idx), optionally by verification."""
    params = {"v": is_verified, "o": offset, "l": limit}
    # `CAST(:v AS boolean) IS NULL` = no filter ("All").
    total = await db.scalar(
        text(
            "SELECT count(*) FROM delivery_partners p WHERE CAST(:v AS boolean) IS NULL OR p.is_verified = :v"
        ),
        params,
    )
    rows = await db.execute(
        text(
            "SELECT p.user_id, u.full_name, u.phone_number, p.vehicle_type::text AS vehicle_type,"
            " p.vehicle_number, p.status::text AS status, p.is_verified, p.total_deliveries, p.rating_avg"
            " FROM delivery_partners p JOIN users u ON u.id = p.user_id"
            " WHERE CAST(:v AS boolean) IS NULL OR p.is_verified = :v"
            " ORDER BY p.created_at DESC OFFSET :o LIMIT :l"
        ),
        params,
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def admin_partner(db: AsyncSession, user_id: UUID) -> dict | None:
    row = await db.execute(
        text(
            "SELECT p.user_id, u.full_name, u.phone_number, p.vehicle_type::text AS vehicle_type,"
            " p.vehicle_number, p.status::text AS status, p.is_verified, p.total_deliveries, p.rating_avg"
            " FROM delivery_partners p JOIN users u ON u.id = p.user_id WHERE p.user_id = :u"
        ),
        {"u": user_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def lock_for_verify(db: AsyncSession, user_id: UUID) -> dict | None:
    """Row lock, so a rider can't go online or claim an order while an admin unverifies them."""
    row = await db.execute(
        text(
            "SELECT is_verified, status::text AS status FROM delivery_partners WHERE user_id = :u FOR UPDATE"
        ),
        {"u": user_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def has_active_delivery(db: AsyncSession, user_id: UUID) -> bool:
    return bool(
        await db.scalar(
            text(
                "SELECT 1 FROM orders WHERE delivery_partner_id = :u AND status = 'out_for_delivery' LIMIT 1"
            ),
            {"u": user_id},
        )
    )


async def set_verified(db: AsyncSession, user_id: UUID, admin_id: UUID, value: bool) -> None:
    # Unverify also forces offline: delivery_partners_verified_to_work allows only
    # offline when unverified.
    await db.execute(
        text(
            "UPDATE delivery_partners SET is_verified = :v,"
            " verified_by = CASE WHEN :v THEN CAST(:a AS uuid) END,"
            " verified_at = CASE WHEN :v THEN now() END,"
            " status = CASE WHEN :v THEN status ELSE 'offline' END"
            " WHERE user_id = :u"
        ),
        {"v": value, "a": admin_id, "u": user_id},
    )


async def kyc_of(db: AsyncSession, user_id: UUID) -> dict | None:
    """#61: licence number and bank account of a rider with a profile (else None)."""
    row = await db.execute(
        text(
            "SELECT p.license_number, b.account_number, b.ifsc_code FROM delivery_partners p"
            " LEFT JOIN rider_bank_accounts b ON b.user_id = p.user_id WHERE p.user_id = :u"
        ),
        {"u": user_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


# ---------- earnings (#93) ----------
async def delivered_totals(
    db: AsyncSession, rider_id: UUID, start: datetime, end: datetime | None
) -> tuple[Decimal, int]:
    """Sum of rider pay (rider_pay, or delivery_fee on pre-0011 orders) and count of the rider's
    orders delivered in [start, end); no end = up to now."""
    row = (
        await db.execute(
            text(
                "SELECT coalesce(sum(coalesce(rider_pay, delivery_fee)), 0) AS total, count(*) AS n"
                " FROM orders"
                " WHERE delivery_partner_id = :u AND status = 'delivered' AND delivered_at >= :s"
                " AND (CAST(:e AS timestamptz) IS NULL OR delivered_at < :e)"
            ),
            {"u": rider_id, "s": start, "e": end},
        )
    ).one()
    return row.total, row.n


async def delivered_by_day(
    db: AsyncSession, rider_id: UUID, start: datetime
) -> dict[date, tuple[Decimal, int]]:
    """Per local (Asia/Kolkata) day since `start`: {day: (sum of rider pay, deliveries)}."""
    rows = await db.execute(
        text(
            "SELECT (delivered_at AT TIME ZONE 'Asia/Kolkata')::date AS day,"
            " sum(coalesce(rider_pay, delivery_fee)) AS amount,"
            " count(*) AS n FROM orders"
            " WHERE delivery_partner_id = :u AND status = 'delivered' AND delivered_at >= :s"
            " GROUP BY 1"
        ),
        {"u": rider_id, "s": start},
    )
    return {r.day: (r.amount, r.n) for r in rows}
