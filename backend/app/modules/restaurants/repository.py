from datetime import date, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import func, select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.modules.restaurants.models import Restaurant, RestaurantDocument


async def by_owner(db: AsyncSession, owner_id: UUID) -> Restaurant | None:
    # owner_id is UNIQUE: 0 or 1 rows.
    return await db.scalar(select(Restaurant).where(Restaurant.owner_id == owner_id))


async def owner_id_of(db: AsyncSession, restaurant_id: UUID) -> UUID | None:
    return await db.scalar(select(Restaurant.owner_id).where(Restaurant.id == restaurant_id))


# ---------- earnings (#98) ----------
# Per order (migration 0011): the commission + its GST and the payout frozen by #24. Orders placed
# before 0011 have neither, so they fall back to subtotal x the restaurant's current rate, summed
# unrounded, as admin_dashboard_stats does.
_COMMISSION = "coalesce(o.commission_amount + o.commission_gst, o.subtotal * r.commission_rate_percent / 100)"
_PAYOUT = "coalesce(o.restaurant_payout, o.subtotal - o.subtotal * r.commission_rate_percent / 100)"
_EARNINGS_SELECT = (
    "SELECT coalesce(sum(o.subtotal), 0) AS sales,"  # noqa: S608 (fixed fragments, values bound)
    f" coalesce(sum({_COMMISSION}), 0) AS commission, coalesce(sum({_PAYOUT}), 0) AS payout,"
    " count(*) AS n"
    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"
    " WHERE o.restaurant_id = :r AND o.status = 'delivered' AND o.delivered_at >= :s"
)


async def delivered_totals(
    db: AsyncSession, restaurant_id: UUID, start: datetime, end: datetime | None
) -> tuple[Decimal, Decimal, Decimal, int]:
    """(sales, commission, payout, orders) for the restaurant's orders delivered in [start, end);
    no end = now."""
    row = (
        await db.execute(
            text(_EARNINGS_SELECT + " AND (CAST(:e AS timestamptz) IS NULL OR o.delivered_at < :e)"),
            {"r": restaurant_id, "s": start, "e": end},
        )
    ).one()
    return row.sales, row.commission, row.payout, row.n


async def delivered_by_day(
    db: AsyncSession, restaurant_id: UUID, start: datetime
) -> dict[date, tuple[Decimal, Decimal, Decimal, int]]:
    """Per local (Asia/Kolkata) day since `start`: {day: (sales, commission, payout, orders)}."""
    rows = await db.execute(
        text(
            _EARNINGS_SELECT.replace(
                "SELECT ", "SELECT (o.delivered_at AT TIME ZONE 'Asia/Kolkata')::date AS day, ", 1
            )
            + " GROUP BY 1"
        ),
        {"r": restaurant_id, "s": start},
    )
    return {r.day: (r.sales, r.commission, r.payout, r.n) for r in rows}


async def delivered_rows(
    db: AsyncSession, restaurant_id: UUID, offset: int, limit: int
) -> tuple[list[dict], int]:
    """#105: one row per delivered order, newest first, with the #98 commission and payout."""
    params = {"r": restaurant_id, "offset": offset, "limit": limit}
    total = await db.scalar(
        text("SELECT count(*) FROM orders WHERE restaurant_id = :r AND status = 'delivered'"), params
    )
    rows = await db.execute(
        text(
            "SELECT o.id AS order_id, o.order_number, o.delivered_at, o.subtotal AS sales,"  # noqa: S608
            f" {_COMMISSION} AS commission, o.commission_gst, {_PAYOUT} AS payout,"
            " coalesce((o.bill ->> 'restaurant_discount')::numeric, 0) AS restaurant_discount"
            " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"
            " WHERE o.restaurant_id = :r AND o.status = 'delivered'"
            " ORDER BY o.delivered_at DESC, o.id OFFSET :offset LIMIT :limit"
        ),
        params,
    )
    return [dict(m) for m in rows.mappings()], total or 0


# ---------- payout bank account (#103/#104) ----------
_BANK_COLUMNS = "account_holder_name, account_number, ifsc_code, bank_name, updated_at"


async def bank_account(db: AsyncSession, restaurant_id: UUID) -> dict | None:
    row = await db.execute(
        text(f"SELECT {_BANK_COLUMNS} FROM restaurant_bank_accounts WHERE restaurant_id = :r"),  # noqa: S608
        {"r": restaurant_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def save_bank_account(db: AsyncSession, restaurant_id: UUID, values: dict) -> dict:
    row = await db.execute(
        text(
            "INSERT INTO restaurant_bank_accounts"  # noqa: S608
            " (restaurant_id, account_holder_name, account_number, ifsc_code, bank_name)"
            " VALUES (:r, :account_holder_name, :account_number, :ifsc_code, :bank_name)"
            " ON CONFLICT (restaurant_id) DO UPDATE SET"
            " account_holder_name = EXCLUDED.account_holder_name,"
            " account_number = EXCLUDED.account_number, ifsc_code = EXCLUDED.ifsc_code,"
            f" bank_name = EXCLUDED.bank_name RETURNING {_BANK_COLUMNS}"
        ),
        {"r": restaurant_id, **values},
    )
    return dict(row.mappings().one())


async def set_delivery_radius(db: AsyncSession, restaurant: Restaurant, km: Decimal | None) -> None:
    restaurant.delivery_radius_km = km


async def is_open_now(db: AsyncSession, restaurant_id: UUID) -> bool:
    """The DB function checks approval, is_active, is_accepting_orders and today's business hours (IST)."""
    return bool(
        await db.scalar(
            text("SELECT restaurant_is_open_now(r) FROM restaurants r WHERE r.id = :id"),
            {"id": restaurant_id},
        )
    )


async def by_id(db: AsyncSession, restaurant_id: UUID) -> Restaurant | None:
    """Fetch a restaurant by its PK. Used by any endpoint that takes {id} in the path."""
    return await db.scalar(select(Restaurant).where(Restaurant.id == restaurant_id))


async def set_accepting_orders(db: AsyncSession, restaurant: Restaurant, value: bool) -> None:
    """Flip is_accepting_orders. The DB CHECK enforces approved + active precondition."""
    restaurant.is_accepting_orders = value


async def set_location(
    db: AsyncSession,
    restaurant: Restaurant,
    address_line: str,
    city: str,
    latitude: Decimal,
    longitude: Decimal,
) -> None:
    restaurant.address_line = address_line
    restaurant.city = city
    restaurant.latitude = latitude
    restaurant.longitude = longitude


async def today_stats(db: AsyncSession, restaurant_id: UUID) -> dict | None:
    """One row of the restaurant_today_stats view (orders joined for today, IST)."""
    row = await db.execute(
        text("SELECT * FROM restaurant_today_stats WHERE restaurant_id = :id"), {"id": restaurant_id}
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def business_hours(db: AsyncSession, restaurant_id: UUID) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT day_of_week, opening_time, closing_time, is_closed FROM business_hours"
            " WHERE restaurant_id = :id ORDER BY day_of_week"
        ),
        {"id": restaurant_id},
    )
    return [dict(m) for m in rows.mappings()]


async def upsert_business_hours(db: AsyncSession, restaurant_id: UUID, entries: list[dict]) -> None:
    """Inserts days not stored yet and updates the rest (PK is restaurant_id + day_of_week)."""
    await db.execute(
        text(
            "INSERT INTO business_hours (restaurant_id, day_of_week, opening_time, closing_time, is_closed)"
            " VALUES (:restaurant_id, :day_of_week, :opening_time, :closing_time, :is_closed)"
            " ON CONFLICT (restaurant_id, day_of_week) DO UPDATE SET"
            " opening_time = EXCLUDED.opening_time, closing_time = EXCLUDED.closing_time,"
            " is_closed = EXCLUDED.is_closed"
        ),
        [{"restaurant_id": restaurant_id, **e} for e in entries],
    )


async def hour_slots(db: AsyncSession, restaurant_id: UUID) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT slot, opening_time, closing_time, is_enabled FROM business_hour_slots"
            " WHERE restaurant_id = :id ORDER BY slot"
        ),
        {"id": restaurant_id},
    )
    return [dict(m) for m in rows.mappings()]


async def replace_hour_slots(db: AsyncSession, restaurant_id: UUID, slots: list[dict]) -> None:
    await db.execute(text("DELETE FROM business_hour_slots WHERE restaurant_id = :id"), {"id": restaurant_id})
    if slots:
        await db.execute(
            text(
                "INSERT INTO business_hour_slots"
                " (restaurant_id, slot, opening_time, closing_time, is_enabled)"
                " VALUES (:restaurant_id, :slot, :opening_time, :closing_time, :is_enabled)"
            ),
            [{"restaurant_id": restaurant_id, **x} for x in slots],
        )


_SPECIAL_COLUMNS = "day, is_closed, opening_time, closing_time, note"


async def special_days(db: AsyncSession, restaurant_id: UUID, since: date) -> list[dict]:
    rows = await db.execute(
        text(
            f"SELECT {_SPECIAL_COLUMNS} FROM restaurant_special_days"  # noqa: S608 constant columns
            " WHERE restaurant_id = :id AND day >= :since ORDER BY day LIMIT 100"
        ),
        {"id": restaurant_id, "since": since},
    )
    return [dict(m) for m in rows.mappings()]


async def upsert_special_day(db: AsyncSession, restaurant_id: UUID, day: date, values: dict) -> dict:
    row = await db.execute(
        text(
            "INSERT INTO restaurant_special_days"  # noqa: S608 constant columns
            " (restaurant_id, day, is_closed, opening_time, closing_time, note)"
            " VALUES (:r, :day, :is_closed, :opening_time, :closing_time, :note)"
            " ON CONFLICT (restaurant_id, day) DO UPDATE SET is_closed = EXCLUDED.is_closed,"
            " opening_time = EXCLUDED.opening_time, closing_time = EXCLUDED.closing_time,"
            f" note = EXCLUDED.note RETURNING {_SPECIAL_COLUMNS}"
        ),
        {"r": restaurant_id, "day": day, **values},
    )
    return dict(row.mappings().one())


async def delete_special_day(db: AsyncSession, restaurant_id: UUID, day: date) -> bool:
    gone = await db.scalar(
        text("DELETE FROM restaurant_special_days WHERE restaurant_id = :r AND day = :day RETURNING day"),
        {"r": restaurant_id, "day": day},
    )
    return gone is not None


async def for_review(db: AsyncSession, restaurant_id: UUID) -> Restaurant | None:
    """Locks the row, so two admins deciding at once can't both pass the pending check."""
    return await db.scalar(select(Restaurant).where(Restaurant.id == restaurant_id).with_for_update())


async def admin_page(
    db: AsyncSession, approval_status: str | None, offset: int, limit: int
) -> tuple[list[Restaurant], int]:
    """#45: newest first, optionally one approval status (restaurants_approval_idx)."""
    q = select(Restaurant)
    if approval_status:
        q = q.where(Restaurant.approval_status == approval_status)
    total = await db.scalar(select(func.count()).select_from(q.subquery()))
    rows = await db.scalars(q.order_by(Restaurant.created_at.desc()).offset(offset).limit(limit))
    return list(rows), total or 0


async def set_commission(
    db: AsyncSession, restaurant: Restaurant, rate: Decimal, packing_charge: Decimal | None = None
) -> None:
    restaurant.commission_rate_percent = rate
    if packing_charge is not None:
        restaurant.packing_charge = packing_charge


async def top_restaurants(db: AsyncSession, limit: int) -> list[dict]:
    """A1 Dashboard "Top Performing Partners": approved restaurants ranked by delivered orders."""
    rows = await db.execute(
        text(
            "SELECT r.id, r.name, u.phone_number AS owner_phone, r.cuisine_tags, r.city,"
            " r.average_rating, r.commission_rate_percent, r.is_active,"
            " count(o.id) FILTER (WHERE o.status = 'delivered') AS completed_orders"
            " FROM restaurants r"
            " JOIN users u ON u.id = r.owner_id"
            " LEFT JOIN orders o ON o.restaurant_id = r.id"
            " WHERE r.approval_status = 'approved'"
            " GROUP BY r.id, u.phone_number"
            " ORDER BY completed_orders DESC, r.average_rating DESC"
            " LIMIT :limit"
        ),
        {"limit": limit},
    )
    return [dict(m) for m in rows.mappings()]


# ---------- customer browse (C5) ----------
# Which dish types make a restaurant count as "veg" or "non-veg" for the Home toggle.
_VEG_TYPES = {"veg": ["veg", "vegan"], "non_veg": ["non_veg", "egg"]}
# Great-circle distance in km (haversine) from :lat/:lng; NULL when the restaurant has no location.
_DISTANCE_SQL = (
    "round((6371 * 2 * asin(sqrt("
    "power(sin(radians(r.latitude::float8 - :lat) / 2), 2)"
    " + cos(radians(:lat)) * cos(radians(r.latitude::float8))"
    " * power(sin(radians(r.longitude::float8 - :lng) / 2), 2))))::numeric, 2)"
)


# The bill's estimated road distance in metres (app/modules/orders/billing.estimate_distance_m):
# haversine metres rounded half up, x 1.3, rounded half up again. Kept identical so #13 never lists
# a restaurant that #24 / #107 would refuse as too far.
_ROAD_METRES_SQL = (
    "floor(floor(6371000 * 2 * asin(least(1, sqrt("
    "power(sin(radians(r.latitude::float8 - :lat) / 2), 2)"
    " + cos(radians(:lat)) * cos(radians(r.latitude::float8))"
    " * power(sin(radians(r.longitude::float8 - :lng) / 2), 2)))) + 0.5) * 1.3 + 0.5)"
)
# How far a restaurant delivers: the last delivery slab, or its own radius (#106) when shorter.
# No slabs and no radius -> NULL -> not listed (nothing could be ordered).
_DELIVERY_LIMIT_SQL = (
    "least(r.delivery_radius_km * 1000, (SELECT max(s.max_distance_m) FROM delivery_slabs s))"
)


def _escape_like(term: str) -> str:
    return term.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


async def browse(
    db: AsyncSession,
    customer_id: UUID,
    *,
    search: str | None = None,
    category: str | None = None,
    category_keywords: list[str] | None = None,
    cuisine: str | None = None,
    city: str | None = None,
    only_open: bool = False,
    veg: str | None = None,
    lat: float | None = None,
    lng: float | None = None,
    restaurant_id: UUID | None = None,
    favorites_only: bool = False,
    offset: int = 0,
    limit: int = 1,
) -> tuple[list[dict], int]:
    """#13 (and #15 with `restaurant_id`): approved, active restaurants with is_open_now,
    is_favorite and distance_km, best rated first."""
    where = ["r.approval_status = 'approved'", "r.is_active"]
    params: dict = {"me": customer_id, "offset": offset, "limit": limit}
    order_by = "r.average_rating DESC, r.total_reviews DESC, r.name"
    if favorites_only:
        # #16: the caller's saved restaurants, most recently saved first.
        where.append("EXISTS (SELECT 1 FROM favorites fo WHERE fo.user_id = :me AND fo.restaurant_id = r.id)")
        order_by = (
            "(SELECT fo.created_at FROM favorites fo WHERE fo.user_id = :me AND fo.restaurant_id = r.id) DESC"
        )
    if restaurant_id is not None:
        where.append("r.id = :rid")
        params["rid"] = restaurant_id
    if search:
        where.append(
            "(r.name ILIKE :q ESCAPE '\\'"
            " OR EXISTS (SELECT 1 FROM unnest(r.cuisine_tags) t WHERE t ILIKE :q ESCAPE '\\'))"
        )
        params["q"] = f"%{_escape_like(search)}%"
    if category:
        # Swiggy-style: an admin link (#87), or a dish / cuisine tag matching the category's keywords.
        patterns = [f"%{_escape_like(k)}%" for k in (category_keywords or [])]
        where.append(
            "(EXISTS (SELECT 1 FROM restaurant_category_links l JOIN restaurant_categories c"
            " ON c.id = l.category_id WHERE l.restaurant_id = r.id AND c.slug = :category)"
            " OR EXISTS (SELECT 1 FROM foods f WHERE f.restaurant_id = r.id"
            " AND f.name ILIKE ANY(CAST(:cat_patterns AS text[])))"
            " OR EXISTS (SELECT 1 FROM unnest(r.cuisine_tags) t"
            " WHERE t ILIKE ANY(CAST(:cat_patterns AS text[]))))"
        )
        params["category"] = category
        params["cat_patterns"] = patterns
    if cuisine:
        where.append("EXISTS (SELECT 1 FROM unnest(r.cuisine_tags) t WHERE lower(t) = lower(:cuisine))")
        params["cuisine"] = cuisine
    if city:
        where.append("lower(r.city) = lower(:city)")
        params["city"] = city
    if only_open:
        where.append("restaurant_is_open_now(r)")
    if veg:
        where.append(
            "EXISTS (SELECT 1 FROM foods f"
            " WHERE f.restaurant_id = r.id AND f.food_type::text = ANY(:food_types))"
        )
        params["food_types"] = _VEG_TYPES[veg]
    distance = "NULL::numeric"
    if lat is not None and lng is not None:
        distance = _DISTANCE_SQL
        params |= {"lat": lat, "lng": lng}
        # #106 + 0011: hide restaurants that don't deliver this far, by the bill's own estimate.
        where.append(f"{_ROAD_METRES_SQL} <= {_DELIVERY_LIMIT_SQL}")
        # Customers explore only within CUSTOMER_EXPLORE_KM (straight line) of where they are.
        where.append(f"{_DISTANCE_SQL} <= :explore_km")
        params["explore_km"] = settings.customer_explore_km

    # Safe to interpolate: `where` holds only the fixed fragments above; every user value is bound.
    cond = " AND ".join(where)
    total = await db.scalar(text(f"SELECT count(*) FROM restaurants r WHERE {cond}"), params)  # noqa: S608
    rows = await db.execute(
        text(
            "SELECT r.id, r.name, r.cover_image_url, r.cuisine_tags, r.address_line, r.city,"  # noqa: S608
            " r.avg_prep_time_minutes, r.average_rating, r.total_reviews,"
            " restaurant_is_open_now(r) AS is_open_now,"
            " EXISTS (SELECT 1 FROM favorites fv WHERE fv.user_id = :me AND fv.restaurant_id = r.id)"
            f" AS is_favorite, {distance} AS distance_km"
            f" FROM restaurants r WHERE {cond}"
            f" ORDER BY {order_by}"
            " OFFSET :offset LIMIT :limit"
        ),
        params,
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def categories_for(db: AsyncSession, restaurant_ids: list[UUID]) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT l.restaurant_id, c.id, c.slug, c.name, c.icon_url FROM restaurant_category_links l"
            " JOIN restaurant_categories c ON c.id = l.category_id"
            " WHERE l.restaurant_id = ANY(:ids) ORDER BY c.sort_order, c.name"
        ),
        {"ids": restaurant_ids},
    )
    return [dict(m) for m in rows.mappings()]


async def images_for(db: AsyncSession, restaurant_ids: list[UUID]) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT restaurant_id, id, image_url FROM restaurant_images"
            " WHERE restaurant_id = ANY(:ids) ORDER BY sort_order, id"
        ),
        {"ids": restaurant_ids},
    )
    return [dict(m) for m in rows.mappings()]


async def all_categories(db: AsyncSession) -> list[dict]:
    """#14: every Home category ("What's on your mind?"), always shown like Swiggy's row."""
    rows = await db.execute(
        text("SELECT id, slug, name, icon_url FROM restaurant_categories ORDER BY sort_order, name")
    )
    return [dict(m) for m in rows.mappings()]


_HOME_CATEGORY_COLUMNS = (
    "c.id, c.slug, c.name, c.icon_url, c.sort_order,"
    " (SELECT count(*) FROM restaurant_category_links l WHERE l.category_id = c.id) AS restaurant_count"
)


async def home_categories(db: AsyncSession) -> list[dict]:
    rows = await db.execute(
        text(f"SELECT {_HOME_CATEGORY_COLUMNS} FROM restaurant_categories c ORDER BY c.sort_order, c.name")  # noqa: S608
    )
    return [dict(m) for m in rows.mappings()]


async def home_category(db: AsyncSession, category_id: UUID) -> dict | None:
    row = await db.execute(
        text(f"SELECT {_HOME_CATEGORY_COLUMNS} FROM restaurant_categories c WHERE c.id = :id"),  # noqa: S608
        {"id": category_id},
    )
    m = row.mappings().first()
    return dict(m) if m else None


async def category_slug_taken(db: AsyncSession, slug: str) -> bool:
    row = await db.execute(text("SELECT 1 FROM restaurant_categories WHERE slug = :s"), {"s": slug})
    return row.first() is not None


async def insert_home_category(db: AsyncSession, slug: str, name: str, sort_order: int | None) -> UUID:
    row = await db.execute(
        text(
            "INSERT INTO restaurant_categories (slug, name, sort_order) VALUES (:s, :n,"
            " coalesce(:o, (SELECT coalesce(max(sort_order), 0) + 1 FROM restaurant_categories)))"
            " RETURNING id"
        ),
        {"s": slug, "n": name, "o": sort_order},
    )
    return row.scalar_one()


async def update_home_category(db: AsyncSession, category_id: UUID, values: dict) -> None:
    # Column names come from a fixed allow-list in the service, never from the request.
    sets = ", ".join(f"{k} = :{k}" for k in values)
    await db.execute(
        text(f"UPDATE restaurant_categories SET {sets} WHERE id = :id"),  # noqa: S608
        {**values, "id": category_id},
    )


async def delete_home_category(db: AsyncSession, category_id: UUID) -> None:
    await db.execute(text("DELETE FROM restaurant_categories WHERE id = :id"), {"id": category_id})


async def categories_with_selection(db: AsyncSession, restaurant_id: UUID) -> list[dict]:
    """#86: every category, flagged when this restaurant is linked to it."""
    rows = await db.execute(
        text(
            "SELECT c.id, c.slug, c.name, c.icon_url,"
            " EXISTS (SELECT 1 FROM restaurant_category_links l"
            " WHERE l.category_id = c.id AND l.restaurant_id = :r) AS selected"
            " FROM restaurant_categories c ORDER BY c.sort_order, c.name"
        ),
        {"r": restaurant_id},
    )
    return [dict(m) for m in rows.mappings()]


async def existing_category_ids(db: AsyncSession, ids: list[UUID]) -> set[UUID]:
    if not ids:
        return set()
    rows = await db.execute(text("SELECT id FROM restaurant_categories WHERE id = ANY(:ids)"), {"ids": ids})
    return set(rows.scalars())


async def replace_category_links(db: AsyncSession, restaurant_id: UUID, ids: list[UUID]) -> None:
    await db.execute(
        text("DELETE FROM restaurant_category_links WHERE restaurant_id = :r"), {"r": restaurant_id}
    )
    if ids:
        await db.execute(
            text(
                "INSERT INTO restaurant_category_links (restaurant_id, category_id)"
                " SELECT :r, unnest(CAST(:ids AS uuid[]))"
            ),
            {"r": restaurant_id, "ids": ids},
        )


async def is_listed(db: AsyncSession, restaurant_id: UUID) -> bool:
    """A customer may only see (and favourite) approved, active restaurants."""
    return bool(
        await db.scalar(
            text("SELECT 1 FROM restaurants WHERE id = :id AND approval_status = 'approved' AND is_active"),
            {"id": restaurant_id},
        )
    )


async def add_favorite(db: AsyncSession, user_id: UUID, restaurant_id: UUID) -> None:
    await db.execute(
        text("INSERT INTO favorites (user_id, restaurant_id) VALUES (:u, :r) ON CONFLICT DO NOTHING"),
        {"u": user_id, "r": restaurant_id},
    )


async def remove_favorite(db: AsyncSession, user_id: UUID, restaurant_id: UUID) -> None:
    await db.execute(
        text("DELETE FROM favorites WHERE user_id = :u AND restaurant_id = :r"),
        {"u": user_id, "r": restaurant_id},
    )


async def document_by_type(
    db: AsyncSession, restaurant_id: UUID, document_type: str, *, for_update: bool = False
) -> RestaurantDocument | None:
    """(restaurant_id, document_type) is UNIQUE: 0 or 1 rows."""
    q = select(RestaurantDocument).where(
        RestaurantDocument.restaurant_id == restaurant_id, RestaurantDocument.document_type == document_type
    )
    return await db.scalar(q.with_for_update() if for_update else q)


async def document_for_review(
    db: AsyncSession, restaurant_id: UUID, document_id: UUID
) -> RestaurantDocument | None:
    """Row lock: two admins, or an admin and a re-upload (#54), can't overwrite each other."""
    q = select(RestaurantDocument).where(
        RestaurantDocument.id == document_id, RestaurantDocument.restaurant_id == restaurant_id
    )
    return await db.scalar(q.with_for_update())


async def documents(db: AsyncSession, restaurant_id: UUID) -> list[RestaurantDocument]:
    q = (
        select(RestaurantDocument)
        .where(RestaurantDocument.restaurant_id == restaurant_id)
        .order_by(RestaurantDocument.document_type)
    )
    return list(await db.scalars(q))
