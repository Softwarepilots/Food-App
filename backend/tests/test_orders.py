"""Place order: #24."""

from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.orders.schemas import OrderCreateIn, OrderReviewIn
from tests.test_restaurants import BODY, _owner_headers

# A pinned Karaikal address ~0.7 km (estimated road distance) from test_restaurants.BODY.
ADDRESS = {
    "address_line1": "12 Beach Rd",
    "city": "Karaikal",
    "state": "Puducherry",
    "pincode": "609602",
    "latitude": 10.93,
    "longitude": 79.84,
}


# ---------- unit: request shape ----------
def _body(**over) -> dict:
    item = {"food_id": str(uuid4()), "quantity": 1}
    base = {"restaurant_id": str(uuid4()), "address_id": str(uuid4()), "payment_method": "cod"}
    return {**base, "items": [item], **over}


def test_order_schema_accepts_app_payload():
    b = OrderCreateIn(**_body(items=[{"food_id": str(uuid4()), "quantity": 2, "addon_quantities": {}}]))
    assert b.items[0].quantity == 2 and b.idempotency_key is None


@pytest.mark.parametrize(
    "over",
    [
        {"items": []},
        {"items": [{"food_id": str(uuid4()), "quantity": 0}]},
        {"items": [{"food_id": str(uuid4()), "quantity": 21}]},  # order_items CHECK 1-20
        {"payment_method": "card"},
        {"items": "x"},
    ],
)
def test_order_schema_rejects(over):
    with pytest.raises(ValidationError):
        OrderCreateIn(**_body(**over))


async def test_place_order_needs_a_customer_token(client):
    assert (await client.post("/api/v1/orders/", json=_body())).status_code == 401


# ---------- integration ----------
async def _open_restaurant_with_menu(client) -> tuple[str, dict, dict]:
    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    async with engine.begin() as conn:

        async def one(sql: str, **p):
            r = await conn.execute(text(sql), p)
            return r.scalar() if r.returns_rows else None  # UPDATEs return no rows

        await one(
            "UPDATE restaurants SET approval_status = 'approved', is_accepting_orders = true WHERE id = :r",
            r=rid,
        )
        # Most tests order one dish; the minimum-order rule has its own tests (test_billing.py).
        await one("UPDATE billing_settings SET minimum_order = 0")
        # Overnight hours 00:01 -> 00:00 on every day: open except for one minute.
        await one("DELETE FROM business_hours WHERE restaurant_id = :r", r=rid)  # #32's 09-23 default
        for d in range(7):
            await one(
                "INSERT INTO business_hours (restaurant_id, day_of_week, opening_time, closing_time)"
                " VALUES (:r, :d, '00:01', '00:00')",
                r=rid,
                d=d,
            )
        ids = {
            "dosa": await one(
                "INSERT INTO foods (restaurant_id, name, base_price, discount_amount, food_type)"
                " VALUES (:r, 'Masala Dosa', 120, 20, 'veg') RETURNING id",
                r=rid,
            ),
            "off": await one(
                "INSERT INTO foods (restaurant_id, name, base_price, food_type, is_available)"
                " VALUES (:r, 'Chicken 65', 180, 'non_veg', false) RETURNING id",
                r=rid,
            ),
            "biryani": await one(
                "INSERT INTO foods (restaurant_id, name, base_price, food_type) VALUES (:r, 'Biryani', 200,"
                " 'non_veg') RETURNING id",
                r=rid,
            ),
        }
        ids["half"] = await one(
            "INSERT INTO food_variants (food_id, name, price) VALUES (:f, 'Half', 150) RETURNING id",
            f=ids["biryani"],
        )
        ids["chutney"] = await one(
            "INSERT INTO food_addons (food_id, name, price, max_quantity) VALUES (:f, 'Chutney', 15, 3)"
            " RETURNING id",
            f=ids["dosa"],
        )
    return rid, ids, owner


@pytest.mark.usefixtures("db_clean")
async def test_place_order_prices_on_server(client, sent_otps):
    from tests.test_auth import _customer_login

    rid, ids, _ = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    key = str(uuid4())
    body = {
        "restaurant_id": rid,
        "address_id": aid,
        "payment_method": "cod",
        "idempotency_key": key,
        "items": [
            {"food_id": str(ids["dosa"]), "quantity": 2, "addon_quantities": {str(ids["chutney"]): 2}},
            {"food_id": str(ids["biryani"]), "variant_id": str(ids["half"]), "quantity": 1},
        ],
    }
    r = await client.post("/api/v1/orders/", json=body, headers=customer)
    assert r.status_code == 201, r.text
    o = r.json()["data"]
    # Dosa: (120 - 20) + 2 x 15 = 130 x 2 = 260. Biryani half: 150. Food GST 5% of 410 = 20.50.
    # ~0.7 km -> the 25.00 slab = 21.19 + 3.81 GST. 410 + 20.50 + 25 = 455.50 -> pays 456 (+0.50).
    assert (o["subtotal"], o["tax_amount"], o["delivery_fee"]) == ("410.00", "24.31", "21.19")
    assert (o["total_amount"], o["round_off"], o["packing_charge"]) == ("456.00", "0.50", "0.00")
    assert o["status"] == "placed" and o["payment_status"] == "pending"
    assert o["bill"]["payable"] == "456.00" and o["bill"]["delivery_fee_total"] == "25.00"
    # A customer never sees the restaurant's payout or the rider's pay.
    assert o["restaurant_payout"] is None and o["commission_amount"] is None and o["rider_pay"] is None
    assert o["delivery_address_text"] == "12 Beach Rd, Karaikal, Puducherry 609602"
    assert o["order_number"].startswith("GRD-") and o["accept_deadline"]
    dosa = next(i for i in o["items"] if i["food_name"] == "Masala Dosa")
    assert dosa["unit_price"] == "130.00" and dosa["addon_names"] == ["Chutney"]

    # Retry with the same key: the same order, 200, nothing new.
    again = await client.post("/api/v1/orders/", json=body, headers=customer)
    assert again.status_code == 200 and again.json()["data"]["id"] == o["id"]
    async with engine.connect() as conn:
        n = (await conn.execute(text("SELECT count(*) FROM orders"))).scalar()
        hist = (await conn.execute(text("SELECT to_status::text FROM order_status_history"))).scalars().all()
    assert n == 1 and hist == ["placed"]

    def post(**over):
        return client.post(
            "/api/v1/orders/", json={**body, "idempotency_key": None, **over}, headers=customer
        )

    # Rules: unavailable dish, sizes required, add-on limit, foreign address, closed.
    assert (await post(items=[{"food_id": str(ids["off"]), "quantity": 1}])).status_code == 400
    assert (await post(items=[{"food_id": str(ids["biryani"]), "quantity": 1}])).status_code == 400
    too_many = [{"food_id": str(ids["dosa"]), "quantity": 1, "addon_quantities": {str(ids["chutney"]): 4}}]
    assert (await post(items=too_many)).status_code == 400
    assert (await post(items=[{"food_id": str(uuid4()), "quantity": 1}])).status_code == 400
    assert (await post(address_id=str(uuid4()))).status_code == 404
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE restaurants SET is_accepting_orders = false WHERE id = :r"), {"r": rid}
        )
    assert (await post()).status_code == 409
    assert (await post(restaurant_id=str(uuid4()))).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_online_order_is_hidden_from_the_restaurant_until_paid(client, sent_otps):
    """#29/#30's payment gate: an unpaid online order doesn't exist yet from the restaurant's
    side. #67-69 (payments module) are what flip payment_status to 'paid'."""
    from tests.test_auth import _customer_login

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {
        "restaurant_id": rid,
        "address_id": aid,
        "payment_method": "online",
        "items": [{"food_id": str(ids["dosa"]), "quantity": 1}],
    }
    r = await client.post("/api/v1/orders/", json=body, headers=customer)
    assert r.status_code == 201, r.text
    order = r.json()["data"]
    assert order["payment_method"] == "online" and order["payment_status"] == "pending"

    # The customer sees it; the restaurant doesn't, and can't move it, while it's unpaid.
    mine = await client.get(f"/api/v1/orders/{order['id']}/", headers=customer)
    assert mine.status_code == 200
    queue = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    assert queue.json()["data"] == [] and queue.json()["meta"]["count"] == 0
    patch = await client.patch(
        f"/api/v1/orders/{order['id']}/status/",
        json={"status": "accepted", "prep_time_minutes": 20},
        headers=owner,
    )
    assert patch.status_code == 404

    # Simulates #67-69 marking it paid (webhook or confirm, tested against razorpay_client
    # separately — this isolates the orders-module gate from the payments-module plumbing).
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE orders SET payment_status = 'paid' WHERE id = :o"), {"o": order["id"]}
        )
    queue = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    assert [o["id"] for o in queue.json()["data"]] == [order["id"]]
    patch = await client.patch(
        f"/api/v1/orders/{order['id']}/status/",
        json={"status": "accepted", "prep_time_minutes": 20},
        headers=owner,
    )
    assert patch.status_code == 200, patch.text


@pytest.mark.usefixtures("db_clean")
async def test_place_order_with_coupon(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_restaurants import _admin_headers

    rid, ids, _ = await _open_restaurant_with_menu(client)
    admin = await _admin_headers(client)
    coupon = await client.post(
        "/api/v1/coupons/admin/",
        json={
            "code": "WELCOME10",
            "discount_type": "percentage",
            "discount_value": 10,
            "usage_limit": 1,
        },
        headers=admin,
    )
    assert coupon.status_code == 201, coupon.text

    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {
        "restaurant_id": rid,
        "address_id": aid,
        "payment_method": "cod",
        "coupon_code": "welcome10",  # citext: lowercase still matches
        "items": [{"food_id": str(ids["dosa"]), "quantity": 2}],
    }
    r = await client.post("/api/v1/orders/", json=body, headers=customer)
    assert r.status_code == 201, r.text
    o = r.json()["data"]
    # Subtotal (120-20)*2=200, GST 5%=10.00, Garuda's 10% off 200 = 20.00 (after GST).
    assert o["subtotal"] == "200.00" and o["discount_amount"] == "20.00"
    assert o["coupon_code"] == "WELCOME10" and o["bill"]["platform_discount"] == "20.00"
    assert o["total_amount"] == "215.00"  # 200 + 10 GST + 25 delivery slab - 20 coupon
    async with engine.connect() as conn:
        payout = await conn.scalar(text("SELECT restaurant_payout FROM orders WHERE id = :o"), {"o": o["id"]})
    assert str(payout) == "164.60"  # a platform coupon doesn't touch the payout: 200 - 30 - 5.40

    async with engine.connect() as conn:
        used = (await conn.execute(text("SELECT times_used FROM coupons WHERE code = 'WELCOME10'"))).scalar()
    assert used == 1

    # usage_limit reached: a second order with the same code is refused.
    second = await client.post("/api/v1/orders/", json={**body, "idempotency_key": None}, headers=customer)
    assert second.status_code == 400 and "code" in second.json()["error"]["details"]

    unknown = await client.post(
        "/api/v1/orders/", json={**body, "idempotency_key": None, "coupon_code": "NOPE"}, headers=customer
    )
    assert unknown.status_code == 400


@pytest.mark.usefixtures("db_clean")
async def test_only_customers_place_orders(client):
    owner = await _owner_headers(client, 2)
    r = await client.post("/api/v1/orders/", json=_body(), headers=owner)
    assert r.status_code == 403


# ---------- R7: #29 restaurant orders, #30 status ----------
@pytest.mark.usefixtures("db_clean")
async def test_restaurant_moves_orders_on(client, sent_otps):
    from tests.test_auth import _customer_login

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
            "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    first = (await client.post("/api/v1/orders/", json=body, headers=customer)).json()["data"]["id"]
    second = (await client.post("/api/v1/orders/", json=body, headers=customer)).json()["data"]["id"]

    # #29: newest first, with the customer's name and phone and the item lines.
    r = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    data = r.json()["data"]
    assert [o["id"] for o in data] == [second, first] and r.json()["meta"]["count"] == 2
    assert data[0]["customer_name"] == "Asha" and data[0]["customer_phone"]
    assert data[0]["items"][0]["food_name"] == "Masala Dosa"
    assert (await client.get("/api/v1/orders/restaurant-orders/", headers=customer)).status_code == 403

    # #25: the customer's own orders, paged; nobody else's.
    mine = (await client.get("/api/v1/orders/?page_size=1", headers=customer)).json()
    assert [o["id"] for o in mine["data"]] == [second] and mine["meta"]["count"] == 2 and mine["meta"]["next"]
    assert mine["data"][0]["restaurant_name"] and mine["data"][0]["items"][0]["food_name"] == "Masala Dosa"
    stranger = await _customer_login(client, sent_otps, phone="+919876500001")
    theirs = await client.get("/api/v1/orders/", headers={"Authorization": f"Bearer {stranger['access']}"})
    assert theirs.json()["data"] == [] and theirs.json()["meta"]["count"] == 0
    assert (await client.get("/api/v1/orders/", headers=owner)).status_code == 403

    def patch(order_id, headers=owner, **body):
        return client.patch(f"/api/v1/orders/{order_id}/status/", json=body, headers=headers)

    assert (await patch(first, status="accepted")).status_code == 400  # prep time required
    assert (await patch(first, status="ready_for_pickup")).status_code == 409  # skipping steps
    assert (await patch(first, status="out_for_delivery")).status_code == 400  # riders only
    ok = await patch(first, status="accepted", prep_time_minutes=20)
    assert ok.status_code == 200 and ok.json()["data"]["estimated_prep_minutes"] == 20
    assert (await patch(first, status="preparing")).json()["data"]["status"] == "preparing"
    assert (await patch(first, status="cancelled")).status_code == 409  # admin-only after preparing
    assert (await patch(first, status="ready_for_pickup")).json()["data"]["status"] == "ready_for_pickup"

    # Reject keeps the reason; another owner (or a customer) can't touch the order.
    other = await _owner_headers(client, 2)
    assert (await patch(second, headers=other, status="cancelled")).status_code == 404
    assert (await patch(second, headers=customer, status="cancelled")).status_code == 403
    assert (await patch(uuid4(), status="cancelled")).status_code == 404
    assert (await patch(second, status="cancelled", reason="Out of dosa batter")).status_code == 200
    async with engine.connect() as conn:
        reason, by = (
            await conn.execute(
                text("SELECT cancellation_reason, cancelled_by IS NOT NULL FROM orders WHERE id = :o"),
                {"o": second},
            )
        ).one()
        steps = (
            (
                await conn.execute(
                    text("SELECT to_status::text FROM order_status_history WHERE order_id = :o ORDER BY id"),
                    {"o": first},
                )
            )
            .scalars()
            .all()
        )
    assert reason == "Out of dosa batter" and by
    assert steps == ["placed", "accepted", "preparing", "ready_for_pickup"]


@pytest.mark.usefixtures("db_clean")
async def test_online_order_is_hidden_from_the_restaurant_until_paid(client, sent_otps):
    """#29/#30's payment gate (built for #67-69): an unpaid online order exists for the customer
    but the restaurant can't see or act on it until payment_status flips to 'paid'."""
    from tests.test_auth import _customer_login

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {"restaurant_id": rid, "address_id": aid, "payment_method": "online",
            "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    order = (await client.post("/api/v1/orders/", json=body, headers=customer)).json()["data"]
    order_id = order["id"]
    assert order["payment_status"] == "pending"

    # The customer sees it; the restaurant queue and status endpoint act as if it doesn't exist.
    mine = await client.get("/api/v1/orders/", headers=customer)
    assert order_id in [o["id"] for o in mine.json()["data"]]
    restaurant_queue = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    assert order_id not in [o["id"] for o in restaurant_queue.json()["data"]]
    patch = await client.patch(
        f"/api/v1/orders/{order_id}/status/",
        json={"status": "accepted", "prep_time_minutes": 10},
        headers=owner,
    )
    assert patch.status_code == 404

    # Simulate what #67-69 does on a confirmed payment, then the gate opens.
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET payment_status = 'paid' WHERE id = :o"), {"o": order_id})
    restaurant_queue = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    assert order_id in [o["id"] for o in restaurant_queue.json()["data"]]
    patch = await client.patch(
        f"/api/v1/orders/{order_id}/status/",
        json={"status": "accepted", "prep_time_minutes": 10},
        headers=owner,
    )
    assert patch.status_code == 200


def test_review_schema_ranges():
    assert OrderReviewIn(rating=5, delivery_rating=None).delivery_rating is None
    for bad in ({"rating": 0}, {"rating": 6}, {"rating": 5, "delivery_rating": 0}):
        with pytest.raises(ValidationError):
            OrderReviewIn(**bad)


# ---------- C14: #26 detail, #27 cancel, #28 review ----------
@pytest.mark.usefixtures("db_clean")
async def test_customer_detail_cancel_and_review(client, sent_otps):
    from tests.test_auth import _customer_login

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
            "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    one = (await client.post("/api/v1/orders/", json=body, headers=customer)).json()["data"]["id"]
    two = (await client.post("/api/v1/orders/", json=body, headers=customer)).json()["data"]["id"]

    # #26: own order with its timeline; anyone else's (or unknown) id is a 404.
    d = (await client.get(f"/api/v1/orders/{one}/", headers=customer)).json()["data"]
    assert d["id"] == one and [h["to_status"] for h in d["status_history"]] == ["placed"]
    stranger = await _customer_login(client, sent_otps, phone="+919876500001")
    other = {"Authorization": f"Bearer {stranger['access']}"}
    assert (await client.get(f"/api/v1/orders/{one}/", headers=other)).status_code == 404
    assert (await client.get(f"/api/v1/orders/{uuid4()}/", headers=customer)).status_code == 404
    assert (await client.get(f"/api/v1/orders/{one}/", headers=owner)).status_code == 403

    # #27: placed -> cancelled with a reason; again -> 409; someone else's -> 404.
    cancel = f"/api/v1/orders/{one}/cancel/"
    assert (await client.post(cancel, json={}, headers=other)).status_code == 404
    c = await client.post(cancel, json={"reason": "Ordered by mistake"}, headers=customer)
    assert c.status_code == 200 and c.json()["data"]["status"] == "cancelled"
    assert [h["to_status"] for h in c.json()["data"]["status_history"]] == ["placed", "cancelled"]
    assert (await client.post(cancel, headers=customer)).status_code == 409
    # Past "accepted" the customer can no longer cancel.
    await client.patch(f"/api/v1/orders/{two}/status/", json={"status": "accepted", "prep_time_minutes": 15},
                       headers=owner)  # fmt: skip
    await client.patch(f"/api/v1/orders/{two}/status/", json={"status": "preparing"}, headers=owner)
    assert (await client.post(f"/api/v1/orders/{two}/cancel/", headers=customer)).status_code == 409

    # #28: only once delivered; resubmitting updates the one review and the averages.
    review = f"/api/v1/orders/{two}/review/"
    assert (await client.post(review, json={"rating": 5}, headers=customer)).status_code == 409
    # No review yet -> `review` is null, so C14 shows the form.
    assert (await client.get(f"/api/v1/orders/{two}/", headers=customer)).json()["data"]["review"] is None
    async with engine.begin() as conn:
        rider = (
            await conn.execute(
                text(
                    "INSERT INTO users (email, phone_number, full_name, role, password_hash) VALUES"
                    " ('rider@x.in', '+919999999901', 'Ravi Rider', 'delivery_partner', 'x') RETURNING id"
                )
            )
        ).scalar()
        await conn.execute(
            text(
                "INSERT INTO delivery_partners (user_id, vehicle_number, license_number, is_verified)"
                " VALUES (:u, 'PY01AB1234', 'LIC123', true)"
            ),
            {"u": rider},
        )
        await conn.execute(text("UPDATE orders SET status = 'ready_for_pickup' WHERE id = :o"), {"o": two})
        await conn.execute(
            text("UPDATE orders SET delivery_partner_id = :r, status = 'out_for_delivery' WHERE id = :o"),
            {"r": rider, "o": two},
        )
        await conn.execute(text("UPDATE orders SET status = 'delivered' WHERE id = :o"), {"o": two})
    assert (await client.post(review, json={"rating": 5}, headers=other)).status_code == 404
    first = await client.post(
        review, json={"rating": 4, "delivery_rating": 5, "comment": "Hot"}, headers=customer
    )
    assert first.status_code == 200 and first.json()["data"] is None
    assert (
        await client.post(review, json={"rating": 2, "delivery_rating": 3}, headers=customer)
    ).status_code == 200
    async with engine.connect() as conn:
        n = (await conn.execute(text("SELECT count(*) FROM order_reviews"))).scalar()
        avg, total = (
            await conn.execute(
                text("SELECT average_rating, total_reviews FROM restaurants WHERE id = :r"), {"r": rid}
            )
        ).one()
        rider_avg = (
            await conn.execute(
                text("SELECT rating_avg FROM delivery_partners WHERE user_id = :u"), {"u": rider}
            )
        ).scalar()
    assert n == 1 and (str(avg), total, str(rider_avg)) == ("2.00", 1, "3.00")
    d = (await client.get(f"/api/v1/orders/{two}/", headers=customer)).json()["data"]
    assert d["delivery_partner_name"] == "Ravi Rider" and d["status"] == "delivered"
    # The latest review comes back on the order (detail and list), so the app stops asking.
    assert d["review"]["rating"] == 2 and d["review"]["delivery_rating"] == 3
    listed = (await client.get("/api/v1/orders/", headers=customer)).json()["data"]
    assert next(o for o in listed if o["id"] == str(two))["review"]["rating"] == 2
