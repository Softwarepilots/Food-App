"""Garuda Partner round 2: restaurant offers (#99-#101, and their effect on #24/#53/#54), analytics
(#102), payout bank account (#103/#104), payout ledger (#105) and delivery radius (#106, #13)."""

from datetime import UTC, datetime, timedelta
from decimal import Decimal
from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.core.periods import IST
from app.modules.coupons.schemas import RestaurantCouponPatchIn
from app.modules.restaurants.schemas import DeliveryRadiusPatch, RestaurantBankAccountIn
from app.modules.restaurants.service import analytics_days
from tests.test_orders import ADDRESS

BANK = {"account_holder_name": "Spice Garden", "account_number": "1234 5678 9012", "ifsc_code": "sbin0001234"}


# ---------- unit ----------
def test_offer_patch_refuses_null_for_not_null_columns():
    assert RestaurantCouponPatchIn(valid_until=None, usage_limit=None).model_fields_set == {
        "valid_until",
        "usage_limit",
    }
    for bad in ({"is_active": None}, {"min_order_value": None}, {"usage_limit": 0}):
        with pytest.raises(ValidationError):
            RestaurantCouponPatchIn(**bad)


def test_delivery_radius_matches_the_db_check():
    assert DeliveryRadiusPatch(delivery_radius_km=None).delivery_radius_km is None
    assert DeliveryRadiusPatch(delivery_radius_km=7.5).delivery_radius_km == Decimal("7.5")
    for ok in (1, 30):
        DeliveryRadiusPatch(delivery_radius_km=ok)
    for bad in (0.5, 31, 2.55):
        with pytest.raises(ValidationError):
            DeliveryRadiusPatch(delivery_radius_km=bad)
    with pytest.raises(ValidationError):
        DeliveryRadiusPatch()  # the key is required; null means "no limit"


def test_bank_account_schema_mirrors_the_rider_rules():
    b = RestaurantBankAccountIn(**BANK, bank_name="  ")
    assert (b.account_number, b.ifsc_code, b.bank_name) == ("123456789012", "SBIN0001234", None)
    for bad in (
        {"account_number": "12345678"},  # 8 digits
        {"ifsc_code": "SBIN1001234"},  # 5th character must be 0
        {"account_holder_name": "  "},
    ):
        with pytest.raises(ValidationError):
            RestaurantBankAccountIn(**{**BANK, **bad})


def test_analytics_windows():
    now = datetime(2026, 12, 24, 20, 0, tzinfo=IST)  # a Thursday
    days, n = analytics_days("7d", now)
    assert (
        n == 7
        and len(days) == 7
        and days[-1].isoformat() == "2026-12-24"
        and days[0].isoformat() == "2026-12-18"
    )
    days, n = analytics_days("30d", now)
    assert n == 30 and len(days) == 30 and days[0].isoformat() == "2026-11-25"
    weeks, n = analytics_days("90d", now)
    assert len(weeks) == 13 and all(w.weekday() == 0 for w in weeks)
    assert weeks[-1].isoformat() == "2026-12-21" and n == 12 * 7 + 4  # 12 whole weeks + Mon-Thu
    # Late evening UTC is already the next day in India.
    utc = datetime(2026, 12, 24, 19, 0, tzinfo=UTC)
    assert analytics_days("7d", utc)[0][-1].isoformat() == "2026-12-25"


async def test_new_routes_need_an_owner_token(client):
    rid = uuid4()
    for method, path in (
        ("get", f"/restaurants/{rid}/coupons/"),
        ("post", f"/restaurants/{rid}/coupons/"),
        ("patch", f"/restaurants/{rid}/coupons/{uuid4()}/"),
        ("get", f"/restaurants/{rid}/analytics/"),
        ("get", f"/restaurants/{rid}/bank-account/"),
        ("put", f"/restaurants/{rid}/bank-account/"),
        ("get", f"/restaurants/{rid}/payouts/"),
        ("patch", f"/restaurants/{rid}/delivery-radius/"),
    ):
        assert (await client.request(method.upper(), f"/api/v1{path}")).status_code == 401, path


# ---------- integration: need TEST_DATABASE_URL ----------
@pytest.mark.usefixtures("db_clean")
async def test_restaurant_offers(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import BODY, _admin_headers, _owner_headers

    rid, ids, owner = await _open_restaurant_with_menu(client)
    other = await _owner_headers(client, 2)
    other_rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=other)).json()["data"]["id"]
    admin = await _admin_headers(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    url = f"/api/v1/restaurants/{rid}/coupons/"

    assert (await client.get(url, headers=owner)).json()["data"] == []
    offer = {"code": "spice10", "discount_type": "flat", "discount_value": 10, "description": "₹10 off"}
    made = await client.post(url, json=offer, headers=owner)
    assert made.status_code == 201, made.text
    c = made.json()["data"]
    assert (c["code"], c["restaurant_id"], c["discount_value"], c["is_active"]) == (
        "SPICE10",
        rid,
        "10.00",
        True,
    )

    # Who may do what: another owner gets 404 (not 403), other roles 403.
    assert (await client.get(url, headers=other)).status_code == 404
    assert (await client.post(url, json=offer, headers=other)).status_code == 404
    assert (await client.get(url, headers=customer)).status_code == 403
    assert (await client.get(f"/api/v1/restaurants/{uuid4()}/coupons/", headers=owner)).status_code == 404

    # Codes are unique across Garuda, the platform's included.
    dup = await client.post(url, json={**offer, "code": "Spice10"}, headers=owner)
    assert dup.status_code == 400 and "code" in dup.json()["error"]["details"]
    platform = await client.post(
        "/api/v1/coupons/admin/",
        json={"code": "WELCOME", "discount_type": "flat", "discount_value": 5},
        headers=admin,
    )
    assert platform.status_code == 201 and platform.json()["data"]["restaurant_id"] is None
    clash = await client.post(url, json={**offer, "code": "welcome"}, headers=owner)
    assert clash.status_code == 400 and "code" in clash.json()["error"]["details"]
    bad = await client.post(
        url, json={**offer, "discount_type": "percentage", "discount_value": 101}, headers=owner
    )
    assert bad.status_code == 400

    other_offer = await client.post(
        f"/api/v1/restaurants/{other_rid}/coupons/", json={**offer, "code": "OTHER20"}, headers=other
    )
    assert other_offer.status_code == 201  # allowed before approval

    # #101: edit own; someone else's or a platform coupon is 404.
    patch = f"{url}{c['id']}/"
    p = await client.patch(patch, json={"description": "Flat ₹10", "usage_limit": 50}, headers=owner)
    assert p.status_code == 200 and (p.json()["data"]["description"], p.json()["data"]["usage_limit"]) == (
        "Flat ₹10",
        50,
    )
    other_id = other_offer.json()["data"]["id"]
    assert (
        await client.patch(f"{url}{other_id}/", json={"is_active": False}, headers=owner)
    ).status_code == 404
    platform_id = platform.json()["data"]["id"]
    assert (
        await client.patch(f"{url}{platform_id}/", json={"is_active": False}, headers=owner)
    ).status_code == 404
    assert (await client.patch(patch, json={"is_active": False}, headers=other)).status_code == 404
    past = (datetime.now(UTC) - timedelta(days=1)).isoformat()
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE coupons SET valid_from = now() WHERE id = :c"), {"c": c["id"]})
    window = await client.patch(patch, json={"valid_until": past}, headers=owner)
    assert window.status_code == 400 and "valid_until" in window.json()["error"]["details"]
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE coupons SET valid_from = NULL WHERE id = :c"), {"c": c["id"]})

    # #53: platform coupons, plus the cart restaurant's own when asked.
    async def codes(query: str = "") -> set[str]:
        r = await client.get(f"/api/v1/coupons/{query}", headers=customer)
        assert r.status_code == 200, r.text
        return {x["code"] for x in r.json()["data"]}

    assert await codes() == {"WELCOME"}
    assert await codes(f"?restaurant_id={rid}") == {"WELCOME", "SPICE10"}
    assert await codes(f"?restaurant_id={other_rid}") == {"WELCOME", "OTHER20"}

    # #54: a restaurant's offer needs that restaurant.
    validate = "/api/v1/coupons/validate/"
    msg = "This coupon isn't valid for this restaurant."
    for body in (
        {"code": "SPICE10", "subtotal": 100},
        {"code": "SPICE10", "subtotal": 100, "restaurant_id": other_rid},
    ):
        r = await client.post(validate, json=body, headers=customer)
        assert r.status_code == 400 and r.json()["error"]["details"]["code"] == [msg]
    good = await client.post(
        validate, json={"code": "SPICE10", "subtotal": 100, "restaurant_id": rid}, headers=customer
    )
    assert good.status_code == 200 and good.json()["data"]["discount_amount"] == "10.00"
    anywhere = await client.post(
        validate, json={"code": "WELCOME", "subtotal": 100, "restaurant_id": other_rid}, headers=customer
    )
    assert anywhere.status_code == 200

    # #24: only on an order from that restaurant.
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    wrong = await client.post("/api/v1/orders/", json={**order, "coupon_code": "OTHER20"}, headers=customer)
    assert wrong.status_code == 400 and wrong.json()["error"]["details"]["code"] == [msg]
    placed = await client.post("/api/v1/orders/", json={**order, "coupon_code": "SPICE10"}, headers=customer)
    assert placed.status_code == 201, placed.text
    assert placed.json()["data"]["discount_amount"] == "10.00"
    listed = (await client.get(url, headers=owner)).json()["data"]
    assert [x["times_used"] for x in listed] == [1]

    # Switched off: gone from #53 and refused by #54.
    await client.patch(patch, json={"is_active": False}, headers=owner)
    assert await codes(f"?restaurant_id={rid}") == {"WELCOME"}


@pytest.mark.usefixtures("db_clean")
async def test_analytics_and_payouts(client, sent_otps):
    from tests.test_restaurants import _owner_headers
    from tests.test_tracking import _out_for_delivery

    oid, _customer, owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    async with engine.connect() as conn:
        rid = str(await conn.scalar(text("SELECT restaurant_id FROM orders WHERE id = :o"), {"o": oid}))
    analytics = f"/api/v1/restaurants/{rid}/analytics/"
    payouts = f"/api/v1/restaurants/{rid}/payouts/"
    other = await _owner_headers(client, 6)
    for url in (analytics, payouts):
        assert (await client.get(url, headers=r1)).status_code == 403
        assert (await client.get(url, headers=other)).status_code == 404
    bad = await client.get(analytics, params={"range": "1y"}, headers=owner)
    assert bad.status_code == 400 and "range" in bad.json()["error"]["details"]

    empty = (await client.get(analytics, headers=owner)).json()["data"]
    assert (empty["range"], empty["total_orders"], empty["earnings"], empty["orders_change_percent"]) == (
        "7d",
        0,
        "0.00",
        None,
    )
    assert len(empty["buckets"]) == 7
    assert (await client.get(payouts, headers=owner)).json()["data"] == []

    await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    from tests.test_riders import _at, _pick_up

    await _pick_up(client, oid, r1)
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=r1
        )
    ).status_code == 200
    today = datetime.now(UTC).astimezone(IST).date()

    # Same payout as #98: 100 subtotal - 15% commission - 18% GST on it = 82.30.
    earnings = (await client.get(f"/api/v1/restaurants/{rid}/earnings/", headers=owner)).json()["data"]
    for rng, n in (("7d", 7), ("30d", 30), ("90d", 13)):
        a = (await client.get(analytics, params={"range": rng}, headers=owner)).json()["data"]
        assert (a["total_orders"], a["earnings"], a["previous_earnings"]) == (1, earnings["total"], "0.00")
        assert a["earnings"] == "82.30" and a["earnings_change_percent"] is None
        assert len(a["buckets"]) == n and a["buckets"][-1]["orders"] == 1
        assert a["buckets"][-1]["earnings"] == "82.30"
        assert sum(b["orders"] for b in a["buckets"]) == 1
    assert a["buckets"][-1]["start_date"] == (today - timedelta(days=today.weekday())).isoformat()

    page = (await client.get(payouts, headers=owner)).json()
    assert page["meta"]["count"] == 1
    row = page["data"][0]
    assert (row["order_id"], row["sales"], row["commission"], row["payout"]) == (
        oid,
        "100.00",
        "17.70",
        "82.30",
    )
    assert (row["commission_gst"], row["restaurant_discount"]) == ("2.70", "0.00")
    assert row["order_number"].startswith("GRD-") and row["delivered_at"]

    # Eight days ago: out of this week's window, into the previous one.
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE orders SET delivered_at = delivered_at - interval '8 days' WHERE id = :o"),
            {"o": oid},
        )
    a = (await client.get(analytics, headers=owner)).json()["data"]
    assert (a["total_orders"], a["previous_total_orders"], a["earnings"], a["previous_earnings"]) == (
        0,
        1,
        "0.00",
        "82.30",
    )
    assert a["orders_change_percent"] == -100.0 and a["earnings_change_percent"] == -100.0


@pytest.mark.usefixtures("db_clean")
async def test_bank_account(client):
    from tests.test_restaurants import BODY, _owner_headers

    owner = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    other = await _owner_headers(client, 2)
    url = f"/api/v1/restaurants/{rid}/bank-account/"

    first = await client.get(url, headers=owner)
    assert first.status_code == 200 and first.json()["data"] is None
    saved = await client.put(url, json=BANK, headers=owner)
    assert saved.status_code == 200, saved.text
    d = saved.json()["data"]
    assert (d["account_holder_name"], d["account_last4"], d["ifsc_code"], d["bank_name"]) == (
        "Spice Garden",
        "9012",
        "SBIN0001234",
        None,
    )
    assert "account_number" not in d and "123456789012" not in saved.text

    again = await client.put(
        url, json={**BANK, "account_number": "987654321", "bank_name": "SBI"}, headers=owner
    )
    assert (again.json()["data"]["account_last4"], again.json()["data"]["bank_name"]) == ("4321", "SBI")
    assert (await client.get(url, headers=owner)).json()["data"]["account_last4"] == "4321"

    bad = await client.put(url, json={**BANK, "ifsc_code": "SBIN1001234"}, headers=owner)
    assert bad.status_code == 400 and "ifsc_code" in bad.json()["error"]["details"]
    assert (await client.get(url, headers=other)).status_code == 404
    assert (await client.put(url, json=BANK, headers=other)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_delivery_radius_hides_far_customers(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _owner_headers

    rid, _ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    url = f"/api/v1/restaurants/{rid}/delivery-radius/"
    mine = (await client.get("/api/v1/restaurants/mine/", headers=owner)).json()["data"][0]
    assert mine["delivery_radius_km"] is None

    async def listed(query: str) -> bool:
        r = await client.get(f"/api/v1/restaurants/{query}", headers=customer)
        assert r.status_code == 200, r.text
        return rid in [x["id"] for x in r.json()["data"]]

    assert not await listed("?lat=11.2&lng=79.838")  # ~30 km: past the last delivery slab (8 km)
    far = "?lat=10.97&lng=79.838"  # ~5 km straight, ~6.4 km estimated road distance
    assert await listed(far)  # inside the slabs, no radius yet

    r = await client.patch(url, json={"delivery_radius_km": 5}, headers=owner)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["delivery_radius_km"] == 5.0 and r.json()["data"]["id"] == rid
    assert not await listed(far)
    assert await listed("?lat=10.93&lng=79.84")  # under 1 km
    assert await listed("")  # without lat/lng the radius isn't applied
    detail = (await client.get(f"/api/v1/restaurants/{rid}/", headers=customer)).json()["data"]
    assert detail["delivery_radius_km"] == "5.0"

    assert (await client.patch(url, json={"delivery_radius_km": None}, headers=owner)).json()["data"][
        "delivery_radius_km"
    ] is None
    assert await listed(far)

    bad = await client.patch(url, json={"delivery_radius_km": 31}, headers=owner)
    assert bad.status_code == 400 and "delivery_radius_km" in bad.json()["error"]["details"]
    other = await _owner_headers(client, 2)
    assert (await client.patch(url, json={"delivery_radius_km": 5}, headers=other)).status_code == 404
    assert (await client.patch(url, json={"delivery_radius_km": 5}, headers=customer)).status_code == 403
