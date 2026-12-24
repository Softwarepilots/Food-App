from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

# Party -> wallet_entries / payout_statements column. Fixed strings only (no user input in SQL).
_COL = {"restaurant": "restaurant_id", "rider": "rider_id"}

_ENTRY_SELECT = (
    "SELECT e.id, e.kind::text AS kind, e.amount, e.order_id, o.order_number, e.note, e.created_at"
    " FROM wallet_entries e LEFT JOIN orders o ON o.id = e.order_id"
)
_STATEMENT_COLUMNS = "s.id, s.week_ending, s.amount, s.paid_at, s.reference, s.created_at"
_ORDER_KINDS = "('earning', 'rider_earning', 'cash_collected')"


# ---------- wallets (#110-#112) ----------
async def balance(db: AsyncSession, party: str, party_id: UUID) -> Decimal:
    return await db.scalar(
        text(f"SELECT coalesce(sum(amount), 0) FROM wallet_entries WHERE {_COL[party]} = :p"),  # noqa: S608
        {"p": party_id},
    )


async def recent_entries(db: AsyncSession, party: str, party_id: UUID, limit: int) -> list[dict]:
    rows = await db.execute(
        text(f"{_ENTRY_SELECT} WHERE e.{_COL[party]} = :p ORDER BY e.created_at DESC, e.id DESC LIMIT :l"),  # noqa: S608
        {"p": party_id, "l": limit},
    )
    return [dict(m) for m in rows.mappings()]


async def statements_of(db: AsyncSession, party: str, party_id: UUID, limit: int) -> list[dict]:
    rows = await db.execute(
        text(
            f"SELECT {_STATEMENT_COLUMNS} FROM payout_statements s WHERE s.{_COL[party]} = :p"  # noqa: S608
            " ORDER BY s.week_ending DESC LIMIT :l"
        ),
        {"p": party_id, "l": limit},
    )
    return [dict(m) for m in rows.mappings()]


async def statement_of_user(db: AsyncSession, statement_id: UUID, user_id: UUID) -> dict | None:
    """#112: the statement only if it is the user's own (their restaurant's, or theirs as a rider)."""
    row = await db.execute(
        text(
            f"SELECT {_STATEMENT_COLUMNS} FROM payout_statements s"  # noqa: S608
            " LEFT JOIN restaurants r ON r.id = s.restaurant_id"
            " WHERE s.id = :s AND (r.owner_id = :u OR s.rider_id = :u)"
        ),
        {"s": statement_id, "u": user_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def statement_entries(db: AsyncSession, statement_id: UUID) -> list[dict]:
    rows = await db.execute(
        text(f"{_ENTRY_SELECT} WHERE e.statement_id = :s ORDER BY e.created_at, e.id"),  # noqa: S608
        {"s": statement_id},
    )
    return [dict(m) for m in rows.mappings()]


async def rider_cash_limit(db: AsyncSession) -> Decimal:
    limit = await db.scalar(text("SELECT rider_cash_limit FROM billing_settings WHERE id = 1"))
    return Decimal(2000) if limit is None else limit  # 0011 seeds the row; this guards a deleted one


async def has_rider_profile(db: AsyncSession, user_id: UUID) -> bool:
    return bool(await db.scalar(text("SELECT 1 FROM delivery_partners WHERE user_id = :u"), {"u": user_id}))


async def restaurant_of_owner(db: AsyncSession, owner_id: UUID, restaurant_id: UUID) -> dict | None:
    row = await db.execute(
        text("SELECT id, upi_id FROM restaurants WHERE id = :r AND owner_id = :u"),
        {"r": restaurant_id, "u": owner_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


# ---------- UPI (#119, #120) ----------
async def set_restaurant_upi(db: AsyncSession, restaurant_id: UUID, upi_id: str | None) -> None:
    await db.execute(
        text("UPDATE restaurants SET upi_id = :v WHERE id = :r"), {"v": upi_id, "r": restaurant_id}
    )


async def set_rider_upi(db: AsyncSession, user_id: UUID, upi_id: str | None) -> bool:
    """False when the rider has no profile yet."""
    row = await db.execute(
        text("UPDATE delivery_partners SET upi_id = :v WHERE user_id = :u RETURNING user_id"),
        {"v": upi_id, "u": user_id},
    )
    return row.first() is not None


# ---------- posting (#41, #43) ----------
async def payment_method_of(db: AsyncSession, order_id: UUID) -> str | None:
    return await db.scalar(text("SELECT payment_method::text FROM orders WHERE id = :o"), {"o": order_id})


async def order_for_posting(db: AsyncSession, order_id: UUID) -> dict | None:
    """What #43 posts. The restaurant's payout and the rider's pay are frozen by #24 since 0011;
    older orders fall back to subtotal minus commission at the current rate, and the delivery fee
    (the same fallbacks as #98 and #93)."""
    row = await db.execute(
        text(
            "SELECT o.restaurant_id, o.delivery_partner_id, o.payment_method::text AS payment_method,"
            " o.payment_status::text AS payment_status, o.total_amount,"
            " coalesce(o.restaurant_payout,"
            "   round(o.subtotal - o.subtotal * r.commission_rate_percent / 100, 2)) AS restaurant_payout,"
            " coalesce(o.rider_pay, o.delivery_fee) AS rider_pay"
            " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id WHERE o.id = :o"
        ),
        {"o": order_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def post_order_entry(
    db: AsyncSession, party: str, party_id: UUID, kind: str, amount: Decimal, order_id: UUID
) -> None:
    """Once per (order, kind): wallet_entries_order_kind_key turns a repeat into a no-op."""
    await db.execute(
        text(
            f"INSERT INTO wallet_entries ({_COL[party]}, kind, amount, order_id)"  # noqa: S608
            " VALUES (:p, CAST(:k AS wallet_entry_kind), :a, :o)"
            f" ON CONFLICT (order_id, kind) WHERE kind IN {_ORDER_KINDS} DO NOTHING"
        ),
        {"p": party_id, "k": kind, "a": amount, "o": order_id},
    )


async def insert_entry(
    db: AsyncSession,
    party: str,
    party_id: UUID,
    kind: str,
    amount: Decimal,
    *,
    note: str | None = None,
    statement_id: UUID | None = None,
    created_by: UUID | None = None,
) -> dict:
    row = await db.execute(
        text(
            f"INSERT INTO wallet_entries ({_COL[party]}, kind, amount, note, statement_id, created_by)"  # noqa: S608
            " VALUES (:p, CAST(:k AS wallet_entry_kind), :a, :n, :s, :c)"
            " RETURNING id, kind::text AS kind, amount, order_id, NULL::text AS order_number, note,"
            " created_at"
        ),
        {"p": party_id, "k": kind, "a": amount, "n": note, "s": statement_id, "c": created_by},
    )
    return dict(row.mappings().one())


# ---------- statements (#116 and the Monday job) ----------
async def parties_with_open_entries(db: AsyncSession, before: datetime) -> list[tuple[str, UUID]]:
    rows = await db.execute(
        text(
            "SELECT DISTINCT CASE WHEN restaurant_id IS NOT NULL THEN 'restaurant' ELSE 'rider' END AS party,"
            " coalesce(restaurant_id, rider_id) AS party_id"
            " FROM wallet_entries WHERE statement_id IS NULL AND created_at < :b"
        ),
        {"b": before},
    )
    return [(r.party, r.party_id) for r in rows]


async def lock_open_entries(
    db: AsyncSession, party: str, party_id: UUID, before: datetime
) -> list[tuple[int, Decimal]]:
    """The party's unstatemented entries from before `before`, locked so a second run (or a
    concurrent one) can't put them on another statement."""
    rows = await db.execute(
        text(
            f"SELECT id, amount FROM wallet_entries WHERE {_COL[party]} = :p"  # noqa: S608
            " AND statement_id IS NULL AND created_at < :b ORDER BY id FOR UPDATE"
        ),
        {"p": party_id, "b": before},
    )
    return [(r.id, r.amount) for r in rows]


async def create_statement(
    db: AsyncSession, party: str, party_id: UUID, week_ending: date, amount: Decimal
) -> UUID | None:
    """None if the party already has a statement for that week (unique per party and week)."""
    return await db.scalar(
        text(
            f"INSERT INTO payout_statements ({_COL[party]}, week_ending, amount)"  # noqa: S608
            " VALUES (:p, :w, :a) ON CONFLICT DO NOTHING RETURNING id"
        ),
        {"p": party_id, "w": week_ending, "a": amount},
    )


async def link_entries(db: AsyncSession, entry_ids: list[int], statement_id: UUID) -> None:
    await db.execute(
        text("UPDATE wallet_entries SET statement_id = :s WHERE id = ANY(CAST(:ids AS bigint[]))"),
        {"s": statement_id, "ids": entry_ids},
    )


async def statement_for_update(db: AsyncSession, statement_id: UUID) -> dict | None:
    row = await db.execute(
        text(
            "SELECT id, restaurant_id, rider_id, amount, paid_at FROM payout_statements"
            " WHERE id = :s FOR UPDATE"
        ),
        {"s": statement_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def mark_paid(db: AsyncSession, statement_id: UUID, reference: str, admin_id: UUID) -> None:
    await db.execute(
        text("UPDATE payout_statements SET reference = :r, paid_at = now(), paid_by = :a WHERE id = :s"),
        {"r": reference, "a": admin_id, "s": statement_id},
    )


# ---------- admin lists (#113, #115, #118) ----------
_ADMIN_STATEMENT_SELECT = (
    f"SELECT {_STATEMENT_COLUMNS},"  # noqa: S608  fixed strings only
    " CASE WHEN s.restaurant_id IS NOT NULL THEN 'restaurant' ELSE 'rider' END AS party,"
    " coalesce(s.restaurant_id, s.rider_id) AS party_id, coalesce(r.name, u.full_name) AS name,"
    " coalesce(r.upi_id, p.upi_id) AS upi_id,"
    " coalesce(rb.account_holder_name, CASE WHEN pb.user_id IS NOT NULL THEN u.full_name END)"
    "   AS account_holder_name,"
    " coalesce(rb.account_number, pb.account_number) AS account_number,"
    " coalesce(rb.ifsc_code, pb.ifsc_code) AS ifsc_code, rb.bank_name"
    " FROM payout_statements s"
    " LEFT JOIN restaurants r ON r.id = s.restaurant_id"
    " LEFT JOIN restaurant_bank_accounts rb ON rb.restaurant_id = s.restaurant_id"
    " LEFT JOIN delivery_partners p ON p.user_id = s.rider_id"
    " LEFT JOIN users u ON u.id = s.rider_id"
    " LEFT JOIN rider_bank_accounts pb ON pb.user_id = s.rider_id"
)
_ADMIN_STATEMENT_WHERE = (
    " WHERE (CAST(:status AS text) = 'all' OR (CAST(:status AS text) = 'paid') = (s.paid_at IS NOT NULL))"
    " AND (CAST(:party AS text) = 'all'"
    "   OR (CAST(:party AS text) = 'restaurant') = (s.restaurant_id IS NOT NULL))"
)


async def admin_statements(
    db: AsyncSession, status: str, party: str, offset: int, limit: int | None
) -> tuple[list[dict], int]:
    """Newest week first. limit None = every row (the CSV)."""
    params = {"status": status, "party": party, "o": offset, "l": limit}
    total = await db.scalar(
        text("SELECT count(*) FROM payout_statements s" + _ADMIN_STATEMENT_WHERE),  # noqa: S608
        params,
    )
    rows = await db.execute(
        text(
            _ADMIN_STATEMENT_SELECT + _ADMIN_STATEMENT_WHERE + " ORDER BY s.week_ending DESC, name, s.id"
            " OFFSET :o LIMIT :l"
        ),
        params,
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def admin_statements_by_id(db: AsyncSession, ids: list[UUID]) -> list[dict]:
    if not ids:
        return []
    rows = await db.execute(
        text(_ADMIN_STATEMENT_SELECT + " WHERE s.id = ANY(CAST(:ids AS uuid[])) ORDER BY name, s.id"),
        {"ids": ids},
    )
    return [dict(m) for m in rows.mappings()]


def _escape_like(term: str) -> str:
    return term.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


async def admin_balances(
    db: AsyncSession, party: str, search: str | None, offset: int, limit: int
) -> tuple[list[dict], int]:
    """#113: every restaurant, or every rider with a profile, largest |balance| first."""
    params = {"q": f"%{_escape_like(search)}%" if search else None, "o": offset, "l": limit}
    if party == "restaurant":
        source = (
            " FROM restaurants r JOIN users u ON u.id = r.owner_id"
            " LEFT JOIN (SELECT restaurant_id, sum(amount) AS total FROM wallet_entries"
            "   WHERE restaurant_id IS NOT NULL GROUP BY restaurant_id) b ON b.restaurant_id = r.id"
            " LEFT JOIN restaurant_bank_accounts ba ON ba.restaurant_id = r.id"
            " WHERE CAST(:q AS text) IS NULL OR r.name ILIKE :q ESCAPE '\\'"
            " OR u.phone_number ILIKE :q ESCAPE '\\'"
        )
        columns = (
            "SELECT 'restaurant' AS party, r.id AS party_id, r.name, u.phone_number AS phone,"
            " coalesce(b.total, 0) AS balance, r.upi_id, ba.account_holder_name, ba.account_number,"
            " ba.ifsc_code, ba.bank_name"
        )
        order = " ORDER BY abs(coalesce(b.total, 0)) DESC, r.name, r.id"
    else:
        source = (
            " FROM delivery_partners p JOIN users u ON u.id = p.user_id"
            " LEFT JOIN (SELECT rider_id, sum(amount) AS total FROM wallet_entries"
            "   WHERE rider_id IS NOT NULL GROUP BY rider_id) b ON b.rider_id = p.user_id"
            " LEFT JOIN rider_bank_accounts ba ON ba.user_id = p.user_id"
            " WHERE CAST(:q AS text) IS NULL OR u.full_name ILIKE :q ESCAPE '\\'"
            " OR u.phone_number ILIKE :q ESCAPE '\\'"
        )
        columns = (
            "SELECT 'rider' AS party, p.user_id AS party_id, u.full_name AS name, u.phone_number AS phone,"
            " coalesce(b.total, 0) AS balance, p.upi_id,"
            " CASE WHEN ba.user_id IS NOT NULL THEN u.full_name END AS account_holder_name,"
            " ba.account_number, ba.ifsc_code, NULL::text AS bank_name"
        )
        order = " ORDER BY abs(coalesce(b.total, 0)) DESC, u.full_name, p.user_id"
    total = await db.scalar(text("SELECT count(*)" + source), params)
    rows = await db.execute(text(columns + source + order + " OFFSET :o LIMIT :l"), params)
    return [dict(m) for m in rows.mappings()], total or 0


async def party_exists(db: AsyncSession, party: str, party_id: UUID) -> bool:
    sql = (
        "SELECT 1 FROM restaurants WHERE id = :p"
        if party == "restaurant"
        else "SELECT 1 FROM delivery_partners WHERE user_id = :p"
    )
    return bool(await db.scalar(text(sql), {"p": party_id}))
