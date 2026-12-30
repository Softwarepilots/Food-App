"""Restaurant owner endpoints #31-#36 and admin approvals #45-#47."""

from datetime import datetime, time
from uuid import uuid4
from zoneinfo import ZoneInfo

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.core.security import hash_password
from app.modules.restaurants.schemas import BusinessHoursIn, RestaurantCreateIn, RestaurantRejectIn

BODY = {
    "name": "Spice Garden",
    "description": "South Indian tiffin",
    "address_line": "4 Market St",
    "city": "Karaikal",
    "latitude": 10.9254,
    "longitude": 79.838,
    "pan_number": "ABCDE1234F",
    "fssai_number": "12345678901234",
    "shop_license_number": "KKL/2024/118",
    "gst_number": "34ABCDE1234F1Z5",
}

LOCATION = {"address_line": "12 Beach Rd", "city": "Karaikal", "latitude": 10.93, "longitude": 79.85}

WEEK = [
    {"day_of_week": d, "opening_time": "09:00:00", "closing_time": "22:00:00", "is_closed": d == 6}
    for d in range(7)
]


# ---------- unit: validation mirrors the restaurants CHECK constraints ----------
def test_create_schema_normalises_and_accepts_empty_gst():
    body = RestaurantCreateIn(**{**BODY, "pan_number": " abcde1234f ", "gst_number": ""})
    assert body.pan_number == "ABCDE1234F"
    assert body.gst_number is None  # "" from the app must not hit the gst CHECK


@pytest.mark.parametrize(
    "field,value",
    [
        ("pan_number", "ABCD1234F"),
        ("fssai_number", "1234"),
        ("gst_number", "34ABCDE1234F1X5"),
        ("latitude", 91),
        ("longitude", -181),
        ("name", "   "),
        ("shop_license_number", ""),
    ],
)
def test_create_schema_rejects(field, value):
    with pytest.raises(ValidationError) as e:
        RestaurantCreateIn(**{**BODY, field: value})
    assert e.value.errors()[0]["loc"][0] == field


def test_business_hours_schema():
    assert len(BusinessHoursIn(entries=WEEK).entries) == 7
    # Overnight hours are allowed; a closed day may have equal times.
    night = [{**WEEK[0], "opening_time": "18:00", "closing_time": "02:00"}, *WEEK[1:]]
    BusinessHoursIn(entries=night)
    closed = [{**WEEK[0], "closing_time": "09:00", "is_closed": True}, *WEEK[1:]]
    BusinessHoursIn(entries=closed)


@pytest.mark.parametrize(
    "entries",
    [
        WEEK[:6],  # a missing day
        [*WEEK[:6], WEEK[0]],  # Monday twice, no Sunday
        [{**WEEK[0], "closing_time": "09:00:00"}, *WEEK[1:]],  # open day, equal times
        [{**WEEK[0], "day_of_week": 7}, *WEEK[1:]],
    ],
)
def test_business_hours_schema_rejects(entries):
    with pytest.raises(ValidationError):
        BusinessHoursIn(entries=entries)


async def test_restaurant_routes_need_a_token(client):
    assert (await client.get("/api/v1/restaurants/mine/")).status_code == 401
    assert (await client.post("/api/v1/restaurants/", json=BODY)).status_code == 401
    status = f"/api/v1/restaurants/{uuid4()}/status/"
    assert (await client.patch(status, json={"is_accepting_orders": True})).status_code == 401
    loc = f"/api/v1/restaurants/{uuid4()}/location/"
    assert (await client.patch(loc, json=LOCATION)).status_code == 401
    assert (await client.get(f"/api/v1/restaurants/{uuid4()}/dashboard/")).status_code == 401
    hours = f"/api/v1/restaurants/{uuid4()}/business-hours/"
    assert (await client.get(hours)).status_code == 401
    assert (await client.put(hours, json={"entries": WEEK})).status_code == 401
    assert (await client.get("/api/v1/restaurants/admin/all/")).status_code == 401
    assert (await client.post(f"/api/v1/restaurants/{uuid4()}/approve/")).status_code == 401
    rej = f"/api/v1/restaurants/{uuid4()}/reject/"
    assert (await client.post(rej, json={"reason": "x"})).status_code == 401
    assert (await client.get("/api/v1/restaurants/")).status_code == 401
    assert (await client.get("/api/v1/restaurants/categories/")).status_code == 401
    assert (await client.post(f"/api/v1/restaurants/{uuid4()}/favorite/")).status_code == 401
    assert (await client.delete(f"/api/v1/restaurants/{uuid4()}/favorite/")).status_code == 401
    assert (await client.get(f"/api/v1/restaurants/{uuid4()}/")).status_code == 401
    assert (await client.get(f"/api/v1/menu/restaurants/{uuid4()}/menu/")).status_code == 401
    assert (await client.get(f"/api/v1/menu/foods/{uuid4()}/reviews/")).status_code == 401
    assert (await client.get("/api/v1/restaurants/favorites/")).status_code == 401


def test_reject_needs_a_reason():
    assert RestaurantRejectIn(reason="  FSSAI mismatch ").reason == "FSSAI mismatch"
    with pytest.raises(ValidationError):
        RestaurantRejectIn(reason="   ")  # restaurants_rejection_has_reason


# ---------- integration: need TEST_DATABASE_URL ----------
async def _owner_headers(client, n: int = 1) -> dict:
    r = await client.post(
        "/api/v1/auth/register/",
        json={
            "email": f"owner{n}@x.in",
            "phone_number": f"+91980000000{n}",
            "full_name": "Ravi",
            "password": "longpassword",
            "role": "restaurant_owner",
        },
    )
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['data']['access']}"}


@pytest.mark.usefixtures("db_clean")
async def test_create_then_mine_then_duplicate(client):
    h = await _owner_headers(client)
    assert (await client.get("/api/v1/restaurants/mine/", headers=h)).json()["data"] == []

    r = await client.post("/api/v1/restaurants/", json=BODY, headers=h)
    assert r.status_code == 201, r.text
    data = r.json()["data"]
    assert data["approval_status"] == "pending" and data["display_status"] == "pending"
    assert data["is_accepting_orders"] is False

    mine = (await client.get("/api/v1/restaurants/mine/", headers=h)).json()["data"]
    assert [x["id"] for x in mine] == [data["id"]]

    dup = await client.post("/api/v1/restaurants/", json=BODY, headers=h)
    assert dup.status_code == 409 and dup.json()["error"]["code"] == "conflict"


@pytest.mark.usefixtures("db_clean")
async def test_accepting_orders_switch(client):
    h = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]["id"]
    url = f"/api/v1/restaurants/{rid}/status/"

    # Pending approval: turning on is refused with a clear 409, turning off is harmless.
    r = await client.patch(url, json={"is_accepting_orders": True}, headers=h)
    assert r.status_code == 409 and r.json()["error"]["code"] == "conflict"
    assert (await client.patch(url, json={"is_accepting_orders": False}, headers=h)).status_code == 200

    # Another owner can't touch it, and doesn't learn it exists.
    other = await _owner_headers(client, 2)
    assert (await client.patch(url, json={"is_accepting_orders": False}, headers=other)).status_code == 404

    async with engine.begin() as conn:  # stand-in for admin approval (#46 not built yet)
        await conn.execute(
            text("UPDATE restaurants SET approval_status = 'approved' WHERE id = :id"), {"id": rid}
        )
    r = await client.patch(url, json={"is_accepting_orders": True}, headers=h)
    assert r.status_code == 200 and r.json()["data"]["is_accepting_orders"] is True


@pytest.mark.usefixtures("db_clean")
async def test_dashboard_today_figures(client):
    h = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]["id"]
    url = f"/api/v1/restaurants/{rid}/dashboard/"

    r = await client.get(url, headers=h)
    assert r.status_code == 200, r.text
    d = r.json()["data"]
    assert d["restaurant_name"] == "Spice Garden" and d["display_status"] == "pending"
    assert d["today_orders_count"] == 0 and d["pending_orders_count"] == 0
    assert float(d["today_sales"]) == 0

    # Another owner gets 404, not someone else's numbers.
    assert (await client.get(url, headers=await _owner_headers(client, 2))).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_business_hours_replace_week(client):
    h = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]["id"]
    url = f"/api/v1/restaurants/{rid}/business-hours/"

    # #32 seeded 09:00-23:00 every day, so a new restaurant isn't "Closed" all week.
    seeded = (await client.get(url, headers=h)).json()["data"]
    assert [d["day_of_week"] for d in seeded] == list(range(7))
    assert all(
        d["opening_time"] == "09:00:00" and d["closing_time"] == "23:00:00" and not d["is_closed"]
        for d in seeded
    )

    r = await client.put(url, json={"entries": WEEK}, headers=h)
    assert r.status_code == 200, r.text
    assert [d["day_of_week"] for d in r.json()["data"]] == list(range(7))

    # Saving again updates in place (upsert), still 7 rows.
    week2 = [{**WEEK[0], "opening_time": "18:00:00", "closing_time": "02:00:00"}, *WEEK[1:]]
    data = (await client.put(url, json={"entries": week2}, headers=h)).json()["data"]
    assert len(data) == 7 and data[0]["opening_time"] == "18:00:00"
    assert (await client.get(url, headers=h)).json()["data"] == data

    bad = [{**WEEK[0], "closing_time": "09:00:00"}, *WEEK[1:]]
    assert (await client.put(url, json={"entries": bad}, headers=h)).status_code == 400

    other = await _owner_headers(client, 2)
    assert (await client.get(url, headers=other)).status_code == 404
    assert (await client.put(url, json={"entries": WEEK}, headers=other)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_new_restaurant_is_open_in_default_hours_once_switched_on(client, sent_otps):
    """The bug: a new restaurant had no hours, so customers saw Closed while the owner saw Active."""
    from tests.test_auth import _customer_login

    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE restaurants SET approval_status = 'approved' WHERE id = :id"), {"id": rid}
        )
    r = await client.patch(
        f"/api/v1/restaurants/{rid}/status/", json={"is_accepting_orders": True}, headers=owner
    )
    assert r.status_code == 200, r.text

    now = datetime.now(ZoneInfo("Asia/Kolkata")).time()
    expected = "open" if time(9) <= now < time(23) else "closed"
    assert r.json()["data"]["display_status"] == expected

    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    listed = (await client.get("/api/v1/restaurants/", headers=customer)).json()["data"]
    assert [(x["id"], x["display_status"]) for x in listed] == [(rid, expected)]


@pytest.mark.usefixtures("db_clean")
async def test_only_restaurant_owners(client, sent_otps):
    phone = "+919876543210"
    await client.post("/api/v1/auth/otp/request/", json={"phone_number": phone})
    v = await client.post("/api/v1/auth/otp/verify/", json={"phone_number": phone, "otp": sent_otps[phone]})
    customer = {"Authorization": f"Bearer {v.json()['data']['access']}"}
    r = await client.post("/api/v1/restaurants/", json=BODY, headers=customer)
    assert r.status_code == 403


async def _admin_headers(client) -> dict:
    # Admins are never self-registered: insert one directly, then log in.
    async with engine.begin() as conn:
        await conn.execute(
            text(
                "INSERT INTO users (role, full_name, email, phone_number, password_hash)"
                " VALUES ('admin', 'Admin', 'admin@x.in', '+919800000099', :h)"
            ),
            {"h": hash_password("longpassword")},
        )
    r = await client.post(
        "/api/v1/auth/login/", json={"email": "admin@x.in", "password": "longpassword", "role": "admin"}
    )
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['data']['access']}"}


@pytest.mark.usefixtures("db_clean")
async def test_admin_approve_and_reject(client):
    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    admin = await _admin_headers(client)

    # Owners can't see the admin list or decide.
    assert (await client.get("/api/v1/restaurants/admin/all/", headers=owner)).status_code == 403
    assert (await client.post(f"/api/v1/restaurants/{rid}/approve/", headers=owner)).status_code == 403

    pending = await client.get("/api/v1/restaurants/admin/all/?approval_status=pending", headers=admin)
    assert pending.status_code == 200, pending.text
    assert [x["id"] for x in pending.json()["data"]] == [rid] and pending.json()["meta"]["count"] == 1

    r = await client.post(f"/api/v1/restaurants/{rid}/approve/", headers=admin)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["approval_status"] == "approved"
    # Already decided -> 409; an unknown id -> 404.
    again = await client.post(f"/api/v1/restaurants/{rid}/reject/", json={"reason": "x"}, headers=admin)
    assert again.status_code == 409
    assert (await client.post(f"/api/v1/restaurants/{uuid4()}/approve/", headers=admin)).status_code == 404

    # Approval lets the owner switch on ordering.
    status = f"/api/v1/restaurants/{rid}/status/"
    assert (await client.patch(status, json={"is_accepting_orders": True}, headers=owner)).status_code == 200

    # A second restaurant gets rejected with a reason.
    owner2 = await _owner_headers(client, 2)
    rid2 = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner2)).json()["data"]["id"]
    reject = f"/api/v1/restaurants/{rid2}/reject/"
    assert (await client.post(reject, json={"reason": " "}, headers=admin)).status_code == 400
    r = await client.post(reject, json={"reason": "FSSAI mismatch"}, headers=admin)
    d = r.json()["data"]
    assert d["approval_status"] == "rejected" and d["rejection_reason"] == "FSSAI mismatch"

    async with engine.connect() as conn:
        logs = (
            await conn.execute(
                text("SELECT action, entity_id::text, reason FROM admin_audit_logs ORDER BY id")
            )
        ).all()
    assert [(a, e) for a, e, _ in logs] == [("restaurant.approve", rid), ("restaurant.reject", rid2)]
    assert logs[1][2] == "FSSAI mismatch"


@pytest.mark.usefixtures("db_clean")
async def test_admin_sets_commission(client):
    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    admin = await _admin_headers(client)
    url = f"/api/v1/restaurants/{rid}/commission/"

    # Defaults to 15.00 (schema server_default), visible on the admin list.
    listed = (await client.get("/api/v1/restaurants/admin/all/", headers=admin)).json()["data"]
    assert listed[0]["commission_rate_percent"] == "15.00"

    assert (await client.patch(url, json={"commission_rate_percent": 12.5}, headers=owner)).status_code == 403
    r = await client.patch(url, json={"commission_rate_percent": 12.5}, headers=admin)
    assert r.status_code == 200 and r.json()["data"]["commission_rate_percent"] == "12.50"

    assert (await client.patch(url, json={"commission_rate_percent": 101}, headers=admin)).status_code == 400
    missing = f"/api/v1/restaurants/{uuid4()}/commission/"
    assert (
        await client.patch(missing, json={"commission_rate_percent": 10}, headers=admin)
    ).status_code == 404

    async with engine.connect() as conn:
        action = (
            await conn.execute(text("SELECT action FROM admin_audit_logs WHERE entity_id = :r"), {"r": rid})
        ).scalar()
    assert action == "restaurant.commission"


@pytest.mark.usefixtures("db_clean")
async def test_admin_top_restaurants(client):
    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    admin = await _admin_headers(client)

    # Pending restaurants don't show up on the leaderboard.
    empty = await client.get("/api/v1/restaurants/admin/top/", headers=admin)
    assert empty.status_code == 200 and empty.json()["data"] == []
    assert (await client.get("/api/v1/restaurants/admin/top/", headers=owner)).status_code == 403

    async with engine.begin() as conn:
        await conn.execute(
            text(
                "UPDATE restaurants SET approval_status = 'approved', is_accepting_orders = true"
                " WHERE id = :id"
            ),  # fmt: skip
            {"id": rid},
        )
    top = (await client.get("/api/v1/restaurants/admin/top/", headers=admin)).json()["data"]
    assert len(top) == 1
    row = top[0]
    assert row["id"] == rid and row["completed_orders"] == 0
    assert row["commission_rate_percent"] == "15.00" and row["owner_phone"]


@pytest.mark.usefixtures("db_clean")
async def test_customer_browse_and_favorites(client, sent_otps):
    from tests.test_auth import _customer_login

    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}

    # Customer endpoints refuse partners.
    assert (await client.get("/api/v1/restaurants/", headers=owner)).status_code == 403

    # Pending restaurants are not listed, and can't be favourited.
    assert (await client.get("/api/v1/restaurants/", headers=customer)).json()["data"] == []
    assert (await client.post(f"/api/v1/restaurants/{rid}/favorite/", headers=customer)).status_code == 404

    async with engine.begin() as conn:
        await conn.execute(
            text(
                "UPDATE restaurants SET approval_status = 'approved', cuisine_tags = '{Chettinad}'"
                " WHERE id = :id"
            ),
            {"id": rid},
        )
        cat = (
            await conn.execute(
                text(
                    # Upsert: migration 0007 seeds 'biryani' already.
                    "INSERT INTO restaurant_categories (slug, name) VALUES ('biryani', 'Biryani')"
                    " ON CONFLICT (slug) DO UPDATE SET name = EXCLUDED.name RETURNING id"
                )
            )
        ).scalar()
        link = text("INSERT INTO restaurant_category_links VALUES (:r, :c)")
        await conn.execute(link, {"r": rid, "c": cat})
        await conn.execute(
            text(
                "INSERT INTO foods (restaurant_id, name, base_price, food_type)"
                " VALUES (:r, 'Idli', 40, 'veg')"
            ),
            {"r": rid},
        )

    async def ids(query: str = "") -> list[str]:
        r = await client.get(f"/api/v1/restaurants/{query}", headers=customer)
        assert r.status_code == 200, r.text
        return [x["id"] for x in r.json()["data"]]

    card = (await client.get("/api/v1/restaurants/", headers=customer)).json()["data"][0]
    assert card["id"] == rid and card["is_favorite"] is False and card["distance_km"] is None
    assert [c["slug"] for c in card["categories"]] == ["biryani"]
    assert await ids("?category=biryani") == [rid] and await ids("?category=pizza") == []
    assert await ids("?veg=veg") == [rid] and await ids("?veg=non_veg") == []
    assert await ids("?search=chetti") == [rid] and await ids("?search=%25") == []
    assert await ids("?city=KARAIKAL") == [rid] and await ids("?only_open=true") == []  # no hours set
    assert (await client.get("/api/v1/restaurants/?veg=vegan", headers=customer)).status_code == 400
    near = (await client.get("/api/v1/restaurants/?lat=10.9254&lng=79.838", headers=customer)).json()["data"]
    assert float(near[0]["distance_km"]) == 0

    cats = (await client.get("/api/v1/restaurants/categories/", headers=customer)).json()["data"]
    assert "biryani" in [c["slug"] for c in cats]  # #14 lists every category

    fav = f"/api/v1/restaurants/{rid}/favorite/"
    for _ in range(2):  # idempotent
        r = await client.post(fav, headers=customer)
        assert r.status_code == 200 and r.json()["data"] == {"is_favorite": True}

    async def is_fav() -> bool:
        return (await client.get("/api/v1/restaurants/", headers=customer)).json()["data"][0]["is_favorite"]

    assert await is_fav() is True
    saved = (await client.get("/api/v1/restaurants/favorites/", headers=customer)).json()
    assert [c["id"] for c in saved["data"]] == [rid] and saved["meta"]["count"] == 1
    assert saved["data"][0]["is_favorite"] is True
    assert (await client.get("/api/v1/restaurants/favorites/", headers=owner)).status_code == 403
    assert (await client.delete(fav, headers=customer)).json()["data"] == {"is_favorite": False}
    assert await is_fav() is False
    assert (await client.get("/api/v1/restaurants/favorites/", headers=customer)).json()["data"] == []


@pytest.mark.usefixtures("db_clean")
async def test_customer_detail_and_menu(client, sent_otps):
    from tests.test_auth import _customer_login

    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    detail = f"/api/v1/restaurants/{rid}/"
    menu = f"/api/v1/menu/restaurants/{rid}/menu/"

    # Pending: neither the page nor the menu is visible; unknown ids look the same.
    assert (await client.get(detail, headers=customer)).status_code == 404
    assert (await client.get(menu, headers=customer)).status_code == 404
    assert (await client.get(f"/api/v1/restaurants/{uuid4()}/", headers=customer)).status_code == 404
    assert (await client.get(menu, headers=owner)).status_code == 403  # customers only

    async with engine.begin() as conn:
        approve = text("UPDATE restaurants SET approval_status = 'approved' WHERE id = :id")
        await conn.execute(approve, {"id": rid})
        cat = (
            await conn.execute(
                text("INSERT INTO menu_categories (restaurant_id, name) VALUES (:r, 'Dosa') RETURNING id"),
                {"r": rid},
            )
        ).scalar()
        dosa = (
            await conn.execute(
                text(
                    "INSERT INTO foods (restaurant_id, category_id, name, base_price, discount_amount,"
                    " food_type) VALUES (:r, :c, 'Masala Dosa', 120, 20, 'veg') RETURNING id"
                ),
                {"r": rid, "c": cat},
            )
        ).scalar()
        await conn.execute(
            text(
                "INSERT INTO foods (restaurant_id, name, base_price, food_type, is_available)"
                " VALUES (:r, 'Chicken 65', 180, 'non_veg', false)"
            ),
            {"r": rid},
        )
        await conn.execute(
            text(
                "INSERT INTO food_variants (food_id, name, price, is_default)"
                " VALUES (:f, 'Regular', 120, true)"
            ),
            {"f": dosa},
        )
        await conn.execute(
            text(
                "INSERT INTO food_addons (food_id, name, price, max_quantity) VALUES (:f, 'Chutney', 15, 3)"
            ),
            {"f": dosa},
        )
        await conn.execute(text("DELETE FROM business_hours WHERE restaurant_id = :r"), {"r": rid})
        await conn.execute(
            text(
                "INSERT INTO business_hours (restaurant_id, day_of_week, opening_time, closing_time)"
                " VALUES (:r, 0, '09:00', '22:00')"
            ),
            {"r": rid},
        )

    d = (await client.get(detail, headers=customer)).json()["data"]
    assert d["id"] == rid and d["description"] == "South Indian tiffin"
    assert d["delivery_radius_km"] is None and d["is_favorite"] is False  # no limit until #106
    assert [h["day_of_week"] for h in d["business_hours"]] == [0]

    m = (await client.get(menu, headers=customer)).json()["data"]
    food = m["categories"][0]["foods"][0]
    assert m["categories"][0]["name"] == "Dosa" and food["name"] == "Masala Dosa"
    # Server-side pricing from food_pricing: (120 - 20) + 5% GST.
    assert food["pricing"]["price_after_discount"] == "100.00" and food["pricing"]["final_price"] == "105.00"
    assert food["is_orderable"] is True and food["variants"][0]["is_orderable"] is True
    assert food["addons"][0]["max_quantity"] == 3
    # A switched-off dish is listed but not orderable.
    (chicken,) = m["uncategorized"]
    assert chicken["name"] == "Chicken 65" and chicken["is_orderable"] is False


@pytest.mark.usefixtures("db_clean")
async def test_food_reviews_visibility(client, sent_otps):
    from tests.test_auth import _customer_login

    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    dish = (
        await client.post(
            f"/api/v1/menu/restaurants/{rid}/foods/",
            json={"name": "Masala Dosa", "base_price": 120},
            headers=owner,
        )
    ).json()["data"]["id"]
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    url = f"/api/v1/menu/foods/{dish}/reviews/"

    assert (await client.get(url, headers=customer)).status_code == 404  # restaurant still pending
    async with engine.begin() as conn:
        approve = text("UPDATE restaurants SET approval_status = 'approved' WHERE id = :id")
        await conn.execute(approve, {"id": rid})

    r = await client.get(url, headers=customer)
    assert r.status_code == 200 and r.json()["data"] == [] and r.json()["meta"]["count"] == 0
    assert (await client.get(url, headers=owner)).status_code == 403  # customers only
    missing = f"/api/v1/menu/foods/{uuid4()}/reviews/"
    assert (await client.get(missing, headers=customer)).status_code == 404


def test_location_schema_rejects_bad_points():
    from app.modules.restaurants.schemas import RestaurantLocationPatch

    assert RestaurantLocationPatch(**LOCATION).city == "Karaikal"
    for bad in ({"latitude": 91}, {"longitude": -181}, {"address_line": "  "}, {"city": ""}):
        with pytest.raises(ValidationError):
            RestaurantLocationPatch(**{**LOCATION, **bad})


@pytest.mark.usefixtures("db_clean")
async def test_owner_moves_restaurant_location(client):
    h = await _owner_headers(client)
    created = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]
    # #31/#32 now carry the pin so Settings can open the map on it.
    assert (created["latitude"], created["longitude"]) == ("10.925400", "79.838000")
    url = f"/api/v1/restaurants/{created['id']}/location/"

    r = await client.patch(url, json=LOCATION, headers=h)
    assert r.status_code == 200, r.text
    d = r.json()["data"]
    assert (d["address_line"], d["city"], d["latitude"], d["longitude"]) == (
        "12 Beach Rd",
        "Karaikal",
        "10.930000",
        "79.850000",
    )
    mine = (await client.get("/api/v1/restaurants/mine/", headers=h)).json()["data"][0]
    assert mine["address_line"] == "12 Beach Rd"

    # Someone else's restaurant: 404, so existence doesn't leak.
    other = await _owner_headers(client, 2)
    assert (await client.patch(url, json=LOCATION, headers=other)).status_code == 404
    bad = await client.patch(url, json={**LOCATION, "latitude": 100}, headers=h)
    assert bad.status_code == 400 and bad.json()["error"]["code"] == "validation_error"


# ---------- admin: Home categories per restaurant (#86 / #87) ----------
async def test_admin_category_routes_need_a_token(client):
    url = f"/api/v1/restaurants/admin/{uuid4()}/categories/"
    assert (await client.get(url)).status_code == 401
    assert (await client.put(url, json={"category_ids": []})).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_admin_sets_categories_and_home_chips_follow(client, sent_otps):
    from tests.test_auth import _customer_login

    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    admin = await _admin_headers(client)
    url = f"/api/v1/restaurants/admin/{rid}/categories/"
    async with engine.begin() as conn:
        await conn.execute(text("DELETE FROM restaurant_category_links"))

    # Owners can't use it; unknown restaurant is 404.
    assert (await client.get(url, headers=owner)).status_code == 403
    assert (
        await client.get(f"/api/v1/restaurants/admin/{uuid4()}/categories/", headers=admin)
    ).status_code == 404

    rows = (await client.get(url, headers=admin)).json()["data"]
    by_slug = {c["slug"]: c for c in rows}
    assert {"biryani", "south-indian", "desserts"} <= by_slug.keys()  # seeded by 0007
    assert not any(c["selected"] for c in rows)

    pick = [by_slug["biryani"]["id"], by_slug["desserts"]["id"], by_slug["biryani"]["id"]]
    r = await client.put(url, json={"category_ids": pick}, headers=admin)
    assert r.status_code == 200, r.text
    assert sorted(c["slug"] for c in r.json()["data"] if c["selected"]) == ["biryani", "desserts"]

    bad = await client.put(url, json={"category_ids": [str(uuid4())]}, headers=admin)
    assert bad.status_code == 400 and "category_ids" in bad.json()["error"]["details"]

    # #14 always lists every category (Swiggy-style row), linked or not.
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    chips = (await client.get("/api/v1/restaurants/categories/", headers=customer)).json()["data"]
    assert {"biryani", "south-indian", "tiffin", "seafood"} <= {c["slug"] for c in chips}

    async def ids(query: str) -> list[str]:
        r = await client.get(f"/api/v1/restaurants/{query}", headers=customer)
        assert r.status_code == 200, r.text
        return [x["id"] for x in r.json()["data"]]

    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE restaurants SET approval_status = 'approved' WHERE id = :id"), {"id": rid}
        )
    # Linked by the admin above.
    assert await ids("?category=desserts") == [rid]
    # Not linked, but a dish matches the category's keywords.
    assert await ids("?category=tiffin") == []
    async with engine.begin() as conn:
        await conn.execute(
            text("INSERT INTO foods (restaurant_id, name, base_price) VALUES (:r, 'Ghee Pongal', 60)"),
            {"r": rid},
        )
    assert await ids("?category=tiffin") == [rid] and await ids("?category=south-indian") == [rid]
    assert await ids("?category=pizza") == []

    await client.put(url, json={"category_ids": []}, headers=admin)
    assert await ids("?category=desserts") == []

    async with engine.connect() as conn:
        n = (
            await conn.execute(
                text("SELECT count(*) FROM admin_audit_logs WHERE action = 'restaurant.categories'")
            )
        ).scalar()
    assert n == 2


# ---------- admin: Home categories CRUD + photo (#88-#92) ----------
async def test_home_category_admin_routes_need_a_token(client):
    assert (await client.get("/api/v1/restaurants/admin/categories/")).status_code == 401
    assert (await client.post("/api/v1/restaurants/admin/categories/", json={"name": "X"})).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_admin_manages_home_categories_with_photos(client, monkeypatch):
    from app.modules.restaurants import service as restaurants_service

    uploads = []

    async def fake_upload(bucket, path, content, content_type):
        uploads.append((bucket, path, content_type))
        return f"https://cdn.test/{bucket}/{path}"

    monkeypatch.setattr(restaurants_service, "upload_image", fake_upload)
    admin = await _admin_headers(client)
    owner = await _owner_headers(client)
    base = "/api/v1/restaurants/admin/categories/"
    async with engine.begin() as conn:
        await conn.execute(text("DELETE FROM restaurant_categories WHERE slug = 'kothu-parotta'"))

    assert (await client.get(base, headers=owner)).status_code == 403
    listed = (await client.get(base, headers=admin)).json()["data"]
    assert {"biryani", "pizza"} <= {c["slug"] for c in listed}
    assert all("restaurant_count" in c for c in listed)

    r = await client.post(base, json={"name": "  Kothu Parotta "}, headers=admin)
    assert r.status_code == 201, r.text
    cat = r.json()["data"]
    assert cat["slug"] == "kothu-parotta" and cat["name"] == "Kothu Parotta" and cat["icon_url"] is None
    assert (await client.post(base, json={"name": "kothu parotta"}, headers=admin)).status_code == 409

    r = await client.patch(f"{base}{cat['id']}/", json={"name": "Kothu", "sort_order": 0}, headers=admin)
    assert r.status_code == 200 and r.json()["data"]["name"] == "Kothu"
    assert r.json()["data"]["slug"] == "kothu-parotta"  # slug never changes

    files = {"file": ("kothu.png", b"\x89PNGfake", "image/png")}
    r = await client.post(f"{base}{cat['id']}/image/", files=files, headers=admin)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["icon_url"].startswith("https://cdn.test/categories/kothu-parotta-")
    assert uploads[0][0] == "categories" and uploads[0][2] == "image/png"

    # Customers see the photo on #14.
    rows = (await client.get(base, headers=admin)).json()["data"]
    assert next(c for c in rows if c["id"] == cat["id"])["icon_url"].startswith("https://cdn.test/")

    assert (await client.delete(f"{base}{cat['id']}/", headers=admin)).status_code == 200
    assert (await client.delete(f"{base}{cat['id']}/", headers=admin)).status_code == 404
    assert (await client.patch(f"{base}{uuid4()}/", json={"name": "x"}, headers=admin)).status_code == 404

    async with engine.connect() as conn:
        actions = (
            (
                await conn.execute(
                    text(
                        "SELECT action FROM admin_audit_logs"
                        " WHERE entity_type = 'restaurant_category' ORDER BY id"
                    )
                )
            )
            .scalars()
            .all()
        )
    assert actions == ["category.create", "category.update", "category.image", "category.delete"]
