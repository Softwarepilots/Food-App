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
            " status::text AS status, is_verified, rating_avg, total_deliveries"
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
            " status::text AS status, is_verified, rating_avg, total_deliveries"
            " FROM delivery_partners WHERE user_id = :u"
        ),
        {"u": user_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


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
    """Back online for the next job, one more delivery on the count."""
    await db.execute(
        text(
            "UPDATE delivery_partners SET total_deliveries = total_deliveries + 1, status = 'online'"
            " WHERE user_id = :u"
        ),
        {"u": user_id},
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
