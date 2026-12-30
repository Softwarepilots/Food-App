from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession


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
    """The orders this rider is carrying right now (up to settings.rider_max_orders), newest first."""
    rows = await db.scalars(
        text(
            "SELECT id FROM orders WHERE delivery_partner_id = :u AND status = 'out_for_delivery'"
            " ORDER BY created_at DESC"
        ),
        {"u": user_id},
    )
    return list(rows)


async def save_location(
    db: AsyncSession, user_id: UUID, latitude: Decimal, longitude: Decimal, heading: Decimal | None
) -> datetime:
    """Keep only the latest point per rider (the table's PK is partner_id)."""
    return await db.scalar(
        text(
            "INSERT INTO delivery_partner_locations (partner_id, latitude, longitude, heading, recorded_at)"
            " VALUES (:u, :lat, :lng, :h, now())"
            " ON CONFLICT (partner_id) DO UPDATE SET latitude = EXCLUDED.latitude,"
            " longitude = EXCLUDED.longitude, heading = EXCLUDED.heading, recorded_at = EXCLUDED.recorded_at"
            " RETURNING recorded_at"
        ),
        {"u": user_id, "lat": latitude, "lng": longitude, "h": heading},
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
