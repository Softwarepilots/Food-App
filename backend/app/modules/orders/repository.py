from decimal import Decimal
from typing import Literal
from uuid import UUID

from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.users.models import Address


async def id_by_idempotency_key(db: AsyncSession, customer_id: UUID, key: UUID) -> UUID | None:
    return await db.scalar(
        text("SELECT id FROM orders WHERE customer_id = :c AND idempotency_key = :k"),
        {"c": customer_id, "k": key},
    )


async def address_of(db: AsyncSession, user_id: UUID, address_id: UUID) -> Address | None:
    # Filtering on user_id is the ownership check.
    return await db.scalar(select(Address).where(Address.id == address_id, Address.user_id == user_id))


async def foods_for_order(db: AsyncSession, restaurant_id: UUID, food_ids: list[UUID]) -> list[dict]:
    """Only this restaurant's dishes, with the food_pricing price. FOR SHARE: an owner can't
    re-price or delete a dish half-way through this order's transaction."""
    rows = await db.execute(
        text(
            "SELECT f.id, f.name, f.is_available, f.is_in_stock, p.price_after_discount"
            " FROM foods f JOIN food_pricing p ON p.food_id = f.id"
            " WHERE f.restaurant_id = :r AND f.id = ANY(:ids) FOR SHARE OF f"
        ),
        {"r": restaurant_id, "ids": food_ids},
    )
    return [dict(m) for m in rows.mappings()]


async def insert_order(db: AsyncSession, values: dict) -> UUID:
    # order_number, status ('placed') and payment_status ('pending') use column defaults.
    # The AFTER INSERT trigger writes the first order_status_history row.
    # bill / rates_used go in as JSON text: SQLAlchemy's asyncpg jsonb codec encodes str, decodes to dict.
    return await db.scalar(
        text(
            "INSERT INTO orders (customer_id, restaurant_id, delivery_address_id, delivery_address_text,"
            " delivery_latitude, delivery_longitude, payment_method, subtotal, packing_charge, delivery_fee,"
            " extra_fees, tax_amount, discount_amount, round_off, coupon_id, total_amount, notes,"
            " accept_deadline, idempotency_key, distance_m, bill, rates_used, commission_amount,"
            " commission_gst, restaurant_payout, rider_pay)"
            " VALUES (:customer_id, :restaurant_id, :delivery_address_id, :delivery_address_text,"
            " :delivery_latitude, :delivery_longitude, CAST(:payment_method AS payment_method), :subtotal,"
            " :packing_charge, :delivery_fee, :extra_fees, :tax_amount, :discount_amount, :round_off,"
            " :coupon_id, :total_amount, :notes, now() + interval '5 minutes', :idempotency_key, :distance_m,"
            " CAST(:bill AS jsonb), CAST(:rates_used AS jsonb), :commission_amount, :commission_gst,"
            " :restaurant_payout, :rider_pay)"
            " RETURNING id"
        ),
        values,
    )


async def insert_item(db: AsyncSession, values: dict) -> UUID:
    return await db.scalar(
        text(
            "INSERT INTO order_items (order_id, food_id, variant_id, food_name, variant_name, quantity,"
            " unit_price, line_total, notes)"
            " VALUES (:order_id, :food_id, :variant_id, :food_name, :variant_name, :quantity,"
            " :unit_price, :line_total, :notes) RETURNING id"
        ),
        values,
    )


async def insert_item_addon(db: AsyncSession, values: dict) -> None:
    await db.execute(
        text(
            "INSERT INTO order_item_addons (order_item_id, addon_id, addon_name, unit_price, quantity)"
            " VALUES (:order_item_id, :addon_id, :addon_name, :unit_price, :quantity)"
        ),
        values,
    )


# Shared by #24, #29, #30 (and later #25/#26): an order plus the names the apps show.
_ORDER_SELECT = (
    "SELECT o.id, o.order_number, o.restaurant_id, r.name AS restaurant_name,"
    " r.cover_image_url AS restaurant_image_url, o.delivery_address_text,"
    # Where to pick up (public restaurant info): the Pilot's New Order card and map.
    " concat_ws(', ', r.address_line, r.city) AS restaurant_address,"
    " r.latitude AS restaurant_latitude, r.longitude AS restaurant_longitude,"
    " o.status::text AS status, o.payment_status::text AS payment_status,"
    " o.payment_method::text AS payment_method, o.subtotal, o.delivery_fee, o.tax_amount,"
    " o.discount_amount, cp.code AS coupon_code, o.total_amount, o.notes, o.created_at,"
    " o.accept_deadline, o.estimated_prep_minutes, o.estimated_delivery_at,"
    " dp.full_name AS delivery_partner_name, dp.phone_number AS delivery_partner_phone,"
    " c.full_name AS customer_name, c.phone_number AS customer_phone,"
    # The customer's review (one per order, #28), so C14 shows it instead of the form again.
    " rv.rating AS review_rating, rv.delivery_rating AS review_delivery_rating,"
    " rv.comment AS review_comment, rv.updated_at AS review_updated_at,"
    # Billing (0011). The service blanks what the viewer's role may not see (OrderOut).
    " o.bill, o.packing_charge, o.round_off, o.restaurant_payout, o.commission_amount,"
    " o.commission_gst, coalesce(o.rider_pay, o.delivery_fee) AS rider_pay,"
    # Pickup handover (0015). The service shows pickup_code to the restaurant and admin only.
    " o.rider_arrived_at, o.picked_up_at, o.pickup_code"
    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"
    " JOIN users c ON c.id = o.customer_id"
    " LEFT JOIN users dp ON dp.id = o.delivery_partner_id"
    " LEFT JOIN coupons cp ON cp.id = o.coupon_id"
    " LEFT JOIN order_reviews rv ON rv.order_id = o.id"
)


async def order_row(db: AsyncSession, order_id: UUID) -> dict | None:
    m = (await db.execute(text(_ORDER_SELECT + " WHERE o.id = :o"), {"o": order_id})).mappings().first()
    return dict(m) if m else None


_Where = Literal[
    " WHERE o.restaurant_id = :r AND (o.payment_method = 'cod' OR o.payment_status = 'paid')",
    " WHERE o.customer_id = :c",
]


async def _page(
    db: AsyncSession, where: _Where, params: dict, offset: int, limit: int
) -> tuple[list[dict], int]:
    # `where` is one of two fixed strings (see _Where); values always go in as bound params.
    total = await db.scalar(text("SELECT count(*) FROM orders o" + where), params)  # noqa: S608
    rows = await db.execute(
        text(_ORDER_SELECT + where + " ORDER BY o.created_at DESC OFFSET :off LIMIT :lim"),
        {**params, "off": offset, "lim": limit},
    )
    return [dict(m) for m in rows.mappings()], total or 0


# Straight-line km from the Pilot's point (:lat, :lng) to the restaurant (NULL without a point).
_PILOT_KM_SQL = (
    "(6371 * 2 * asin(least(1, sqrt("
    "power(sin(radians(r.latitude::float8 - CAST(:lat AS float8)) / 2), 2)"
    " + cos(radians(CAST(:lat AS float8))) * cos(radians(r.latitude::float8))"
    " * power(sin(radians(r.longitude::float8 - CAST(:lng AS float8)) / 2), 2)))))"
)
# Built only from the constant fragments above; every value is a bound parameter.
_JOB_BOARD_WHERE = (
    " WHERE o.status = 'ready_for_pickup' AND o.delivery_partner_id IS NULL"  # noqa: S608
    " AND (CAST(:r AS uuid) IS NULL OR o.restaurant_id = :r)"
    # A Pilot taken off an order (0017) or who declined it (#127) isn't offered it again.
    " AND NOT EXISTS (SELECT 1 FROM order_rider_releases x WHERE x.order_id = o.id AND x.rider_id = :me)"
    f" AND (CAST(:lat AS float8) IS NULL OR {_PILOT_KM_SQL} <= :radius)"
)


async def job_board(
    db: AsyncSession,
    offset: int,
    limit: int,
    restaurant_id: UUID | None = None,
    *,
    rider_id: UUID | None = None,
    lat: float | None = None,
    lng: float | None = None,
    radius_km: float = 0,
) -> tuple[list[dict], int]:
    """#40: ready and unclaimed. With the Pilot's point: only restaurants within `radius_km`,
    nearest first; without one, oldest first (orders_job_board_idx). `restaurant_id`: only that
    restaurant's orders (a rider adding a second order to the one they already hold)."""
    # One fixed SQL text for every case (constants only; every value is a bound parameter).
    params = {"r": restaurant_id, "me": rider_id, "lat": lat, "lng": lng, "radius": radius_km}
    total = await db.scalar(
        text(
            "SELECT count(*) FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"  # noqa: S608
            + _JOB_BOARD_WHERE
        ),
        params,
    )
    rows = await db.execute(
        text(
            _ORDER_SELECT
            + _JOB_BOARD_WHERE
            + f" ORDER BY {_PILOT_KM_SQL} NULLS LAST, o.created_at OFFSET :off LIMIT :lim"
        ),
        {**params, "off": offset, "lim": limit},
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def claim_for_update(db: AsyncSession, order_id: UUID) -> dict | None:
    """#41: locks the order so two riders can't both claim it."""
    m = (
        (
            await db.execute(
                text(
                    "SELECT status::text AS status, delivery_partner_id, restaurant_id FROM orders"
                    " WHERE id = :o FOR UPDATE"
                ),
                {"o": order_id},
            )
        )
        .mappings()
        .first()
    )
    return dict(m) if m else None


async def assign_rider(db: AsyncSession, order_id: UUID, rider_id: UUID, pickup_code: str) -> None:
    # Status stays ready_for_pickup until the rider enters the code at the restaurant (#125);
    # orders_rider_locked stops a second rider overwriting the first.
    await db.execute(
        text(
            "UPDATE orders SET delivery_partner_id = :r, pickup_code = :c, rider_assigned_at = now()"
            " WHERE id = :o"
        ),
        {"r": rider_id, "c": pickup_code, "o": order_id},
    )


async def pickup_row_for_update(db: AsyncSession, rider_id: UUID, order_id: UUID) -> dict | None:
    """#124 / #125: lock + ownership in one (only the assigned rider)."""
    m = (
        (
            await db.execute(
                text(
                    "SELECT status::text AS status, pickup_code, rider_arrived_at FROM orders"
                    " WHERE id = :o AND delivery_partner_id = :r FOR UPDATE"
                ),
                {"o": order_id, "r": rider_id},
            )
        )
        .mappings()
        .first()
    )
    return dict(m) if m else None


async def rider_places(db: AsyncSession, order_id: UUID) -> dict:
    """#124 / #43 geofence: the restaurant's pin and the customer's pin (either may be NULL on
    old rows)."""
    m = (
        (
            await db.execute(
                text(
                    "SELECT r.latitude AS restaurant_lat, r.longitude AS restaurant_lng,"
                    " o.delivery_latitude AS customer_lat, o.delivery_longitude AS customer_lng"
                    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id WHERE o.id = :o"
                ),
                {"o": order_id},
            )
        )
        .mappings()
        .one()
    )
    return dict(m)


async def mark_arrived(db: AsyncSession, order_id: UUID) -> None:
    await db.execute(
        text("UPDATE orders SET rider_arrived_at = coalesce(rider_arrived_at, now()) WHERE id = :o"),
        {"o": order_id},
    )


async def mark_picked_up(db: AsyncSession, order_id: UUID) -> None:
    # The status trigger checks ready_for_pickup -> out_for_delivery, stamps picked_up_at and logs
    # history. Entering the code means the rider was there, so arrival is stamped too.
    await db.execute(
        text(
            "UPDATE orders SET status = 'out_for_delivery',"
            " rider_arrived_at = coalesce(rider_arrived_at, now()) WHERE id = :o"
        ),
        {"o": order_id},
    )


async def rider_orders(db: AsyncSession, rider_id: UUID, offset: int, limit: int) -> tuple[list[dict], int]:
    """#42: the rider's own deliveries, newest first (orders_partner_idx)."""
    total = await db.scalar(
        text("SELECT count(*) FROM orders WHERE delivery_partner_id = :r"), {"r": rider_id}
    )
    rows = await db.execute(
        text(
            _ORDER_SELECT
            + " WHERE o.delivery_partner_id = :r ORDER BY o.created_at DESC OFFSET :off LIMIT :lim"
        ),
        {"r": rider_id, "off": offset, "lim": limit},
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def rider_order_for_update(db: AsyncSession, rider_id: UUID, order_id: UUID) -> str | None:
    """#43: lock + ownership in one (only the assigned rider). Returns the status."""
    return await db.scalar(
        text("SELECT status::text FROM orders WHERE id = :o AND delivery_partner_id = :r FOR UPDATE"),
        {"o": order_id, "r": rider_id},
    )


async def mark_delivered(db: AsyncSession, order_id: UUID) -> None:
    # The trigger checks out_for_delivery -> delivered, stamps delivered_at and logs history.
    # Cash on delivery is collected at the door, so it counts as paid now.
    await db.execute(
        text(
            "UPDATE orders SET status = 'delivered', payment_status = CASE WHEN payment_method = 'cod'"
            " THEN 'paid'::payment_status ELSE payment_status END WHERE id = :o"
        ),
        {"o": order_id},
    )


async def rider_pay_of(db: AsyncSession, order_id: UUID) -> Decimal | None:
    """The rider's pay for the order (#43 "Delivery completed" notification): the frozen rider_pay,
    or the delivery fee on orders placed before migration 0011 (same as #93)."""
    return await db.scalar(
        text("SELECT coalesce(rider_pay, delivery_fee) FROM orders WHERE id = :o"), {"o": order_id}
    )


async def admin_orders(
    db: AsyncSession, status: str | None, offset: int, limit: int
) -> tuple[list[dict], int]:
    """#52: every order, newest first, optionally by status (orders_status_idx)."""
    params = {"s": status, "off": offset, "lim": limit}
    total = await db.scalar(
        text(
            "SELECT count(*) FROM orders"
            " WHERE CAST(:s AS order_status) IS NULL OR status = CAST(:s AS order_status)"
        ),
        params,
    )
    rows = await db.execute(
        text(
            "SELECT o.id, o.order_number, r.name AS restaurant_name, c.full_name AS customer_name,"
            " o.status::text AS status, o.total_amount, o.created_at,"
            " o.bill, o.packing_charge, o.round_off, o.restaurant_payout, o.commission_amount,"
            " o.commission_gst, coalesce(o.rider_pay, o.delivery_fee) AS rider_pay"
            " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id JOIN users c ON c.id = o.customer_id"
            " WHERE CAST(:s AS order_status) IS NULL OR o.status = CAST(:s AS order_status)"
            " ORDER BY o.created_at DESC OFFSET :off LIMIT :lim"
        ),
        params,
    )
    return [dict(m) for m in rows.mappings()], total or 0


async def restaurant_orders(
    db: AsyncSession, restaurant_id: UUID, offset: int, limit: int
) -> tuple[list[dict], int]:
    """#29: newest first (orders_restaurant_idx). An unpaid online order is hidden from the
    restaurant until #67-69 mark it paid, so nobody preps food nobody's paid for yet."""
    where = " WHERE o.restaurant_id = :r AND (o.payment_method = 'cod' OR o.payment_status = 'paid')"
    return await _page(db, where, {"r": restaurant_id}, offset, limit)


async def customer_orders(
    db: AsyncSession, customer_id: UUID, offset: int, limit: int
) -> tuple[list[dict], int]:
    """#25: newest first (orders_customer_idx). Filtering on customer_id is the ownership check."""
    return await _page(db, " WHERE o.customer_id = :c", {"c": customer_id}, offset, limit)


async def items_of(db: AsyncSession, order_ids: list[UUID]) -> list[dict]:
    """Item lines (with add-on names) for many orders in one query."""
    rows = await db.execute(
        text(
            "SELECT oi.order_id, oi.id, oi.food_name, oi.variant_name, oi.quantity, oi.unit_price,"
            " oi.line_total, oi.notes, coalesce(array_agg(a.addon_name ORDER BY a.addon_name)"
            " FILTER (WHERE a.addon_name IS NOT NULL), '{}') AS addon_names"
            " FROM order_items oi LEFT JOIN order_item_addons a ON a.order_item_id = oi.id"
            " WHERE oi.order_id = ANY(:ids) GROUP BY oi.id ORDER BY oi.food_name, oi.id"
        ),
        {"ids": order_ids},
    )
    return [dict(m) for m in rows.mappings()]


async def status_for_update(db: AsyncSession, restaurant_id: UUID, order_id: UUID) -> str | None:
    """Locks the row so two taps (or owner + customer cancel) can't race. Filtering on
    restaurant_id is the ownership check. An unpaid online order doesn't exist yet from the
    restaurant's side (#67-69), same gate as #29."""
    return await db.scalar(
        text(
            "SELECT status::text FROM orders WHERE id = :o AND restaurant_id = :r"
            " AND (payment_method = 'cod' OR payment_status = 'paid') FOR UPDATE"
        ),
        {"o": order_id, "r": restaurant_id},
    )


async def set_status(
    db: AsyncSession, order_id: UUID, status: str, prep_minutes: int | None, reason: str | None
) -> None:
    # The BEFORE UPDATE trigger re-checks the step, stamps accepted_at/ready_at/cancelled_*,
    # and writes order_status_history.
    await db.execute(
        text(
            "UPDATE orders SET status = CAST(:s AS order_status),"
            " estimated_prep_minutes = coalesce(:p, estimated_prep_minutes),"
            " cancellation_reason = coalesce(:reason, cancellation_reason)"
            " WHERE id = :o"
        ),
        {"s": status, "p": prep_minutes, "reason": reason, "o": order_id},
    )


# ---------- customer side (C14) ----------
async def customer_status_for_update(db: AsyncSession, customer_id: UUID, order_id: UUID) -> str | None:
    """Row lock + ownership in one: another customer's order looks missing (404)."""
    return await db.scalar(
        text("SELECT status::text FROM orders WHERE id = :o AND customer_id = :c FOR UPDATE"),
        {"o": order_id, "c": customer_id},
    )


async def owns(db: AsyncSession, customer_id: UUID, order_id: UUID) -> bool:
    return bool(
        await db.scalar(
            text("SELECT 1 FROM orders WHERE id = :o AND customer_id = :c"), {"o": order_id, "c": customer_id}
        )
    )


async def status_history(db: AsyncSession, order_id: UUID) -> list[dict]:
    rows = await db.execute(
        text(
            "SELECT to_status::text AS to_status, changed_at FROM order_status_history"
            " WHERE order_id = :o ORDER BY changed_at, id"
        ),
        {"o": order_id},
    )
    return [dict(m) for m in rows.mappings()]


async def upsert_review(
    db: AsyncSession,
    order_id: UUID,
    customer_id: UUID,
    rating: int,
    delivery_rating: int | None,
    comment: str | None,
) -> None:
    # One review per order; resubmitting updates it. The order_reviews_allowed trigger re-checks
    # "delivered and yours" on both paths.
    await db.execute(
        text(
            "INSERT INTO order_reviews (order_id, customer_id, rating, delivery_rating, comment)"
            " VALUES (:o, :c, :r, :d, :m)"
            " ON CONFLICT (order_id) DO UPDATE SET rating = EXCLUDED.rating,"
            " delivery_rating = EXCLUDED.delivery_rating, comment = EXCLUDED.comment"
        ),
        {"o": order_id, "c": customer_id, "r": rating, "d": delivery_rating, "m": comment},
    )


async def refresh_ratings(db: AsyncSession, order_id: UUID) -> None:
    """Recompute the restaurant's and the rider's averages from all their reviews.
    ponytail: two reviews committing at the same instant can each miss the other's row;
    the next review corrects it. Add a nightly recompute if that ever matters."""
    await db.execute(
        text(
            "UPDATE restaurants r SET average_rating = s.avg, total_reviews = s.n"
            " FROM (SELECT o.restaurant_id, round(avg(v.rating), 2) AS avg, count(*) AS n"
            "       FROM order_reviews v JOIN orders o ON o.id = v.order_id"
            "       WHERE o.restaurant_id = (SELECT restaurant_id FROM orders WHERE id = :o)"
            "       GROUP BY o.restaurant_id) s"
            " WHERE r.id = s.restaurant_id"
        ),
        {"o": order_id},
    )
    await db.execute(
        text(
            "UPDATE delivery_partners p SET rating_avg = coalesce(s.avg, 0)"
            " FROM (SELECT o.delivery_partner_id, round(avg(v.delivery_rating), 2) AS avg"
            "       FROM order_reviews v JOIN orders o ON o.id = v.order_id"
            "       WHERE o.delivery_partner_id = (SELECT delivery_partner_id FROM orders WHERE id = :o)"
            "       GROUP BY o.delivery_partner_id) s"
            " WHERE p.user_id = s.delivery_partner_id"
        ),
        {"o": order_id},
    )


_TRACKING_SELECT = (
    "SELECT o.id AS order_id, o.status::text AS status,"
    " r.latitude AS restaurant_latitude, r.longitude AS restaurant_longitude,"
    " o.delivery_latitude, o.delivery_longitude,"
    " l.latitude AS rider_latitude, l.longitude AS rider_longitude,"
    " l.heading AS rider_heading, l.recorded_at AS rider_recorded_at"
    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id"
    " LEFT JOIN delivery_partner_locations l"
    "   ON l.partner_id = o.delivery_partner_id AND o.status = 'out_for_delivery'"
)
_TRACKING_BY_CUSTOMER = _TRACKING_SELECT + " WHERE o.id = :o AND o.customer_id = :u"
_TRACKING_BY_RIDER = _TRACKING_SELECT + " WHERE o.id = :o AND o.delivery_partner_id = :u"


async def tracking_row(db: AsyncSession, order_id: UUID, user_id: UUID, role: str) -> dict | None:
    """Ownership in the WHERE: the order's customer or its assigned rider, else no row (404).
    The rider's point joins only while out for delivery, so a finished order stops showing it."""
    sql = _TRACKING_BY_CUSTOMER if role == "customer" else _TRACKING_BY_RIDER
    m = (await db.execute(text(sql), {"o": order_id, "u": user_id})).mappings().first()
    return dict(m) if m else None


_CHAT_ORDER = "SELECT o.id, o.status::text AS status, o.delivery_partner_id FROM orders o WHERE o.id = :o"
_CHAT_BY_CUSTOMER = _CHAT_ORDER + " AND o.customer_id = :u"
_CHAT_BY_RIDER = _CHAT_ORDER + " AND o.delivery_partner_id = :u"


async def chat_order(db: AsyncSession, order_id: UUID, user_id: UUID, role: str) -> dict | None:
    """Ownership in the WHERE, as for tracking: the order's customer or its assigned rider, else
    no row (404)."""
    sql = _CHAT_BY_CUSTOMER if role == "customer" else _CHAT_BY_RIDER
    m = (await db.execute(text(sql), {"o": order_id, "u": user_id})).mappings().first()
    return dict(m) if m else None


_MESSAGES = """
SELECT m.id, m.sender_id, m.sender_role::text AS sender_role, m.body, m.created_at
FROM order_messages m
WHERE m.order_id = :o
ORDER BY m.created_at, m.id
LIMIT :limit
"""
# Row-value compare on (created_at, id) so two messages in the same microsecond are never skipped.
_MESSAGES_AFTER = """
SELECT m.id, m.sender_id, m.sender_role::text AS sender_role, m.body, m.created_at
FROM order_messages m
WHERE m.order_id = :o
  AND (m.created_at, m.id) > (
    SELECT a.created_at, a.id FROM order_messages a WHERE a.id = :after AND a.order_id = :o
  )
ORDER BY m.created_at, m.id
LIMIT :limit
"""


async def messages(db: AsyncSession, order_id: UUID, after: UUID | None, limit: int) -> list[dict]:
    """Oldest first. With `after`, only newer messages (the polling cursor); an unknown `after`
    returns nothing rather than the whole thread."""
    sql = _MESSAGES_AFTER if after else _MESSAGES
    params: dict = {"o": order_id, "limit": limit}
    if after:
        params["after"] = after
    return [dict(m) for m in (await db.execute(text(sql), params)).mappings().all()]


async def insert_message(
    db: AsyncSession, order_id: UUID, sender_id: UUID, sender_role: str, body: str
) -> dict:
    sql = """
    INSERT INTO order_messages (order_id, sender_id, sender_role, body)
    VALUES (:o, :s, CAST(:r AS user_role), :b)
    RETURNING id, sender_id, sender_role::text AS sender_role, body, created_at
    """
    m = (await db.execute(text(sql), {"o": order_id, "s": sender_id, "r": sender_role, "b": body})).mappings()
    return dict(m.one())
