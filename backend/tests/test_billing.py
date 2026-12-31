"""Billing (migration 0011): the pure bill maths, #107 quote, #24's frozen bill, #63 packing
charge and the admin rates screen (#108/#109)."""

from decimal import Decimal
from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.billing.schemas import BillingSettingsIn
from app.modules.billing.service import _slab_errors, km, metres
from app.modules.orders import billing
from app.modules.orders.billing import Rates, calculate_bill, rider_pay, slab_fee
from app.modules.orders.schemas import OrderCreateIn
from app.modules.orders.service import rupees_text
from tests.test_orders import ADDRESS
from tests.test_restaurants import BODY

DEFAULT = Rates()
TEN_PERCENT = 1000  # commission in basis points


# ---------- unit: ported from food_backend's orders/tests/test_billing.py ----------
def test_all_in():
    b = calculate_bill(
        [(30000, 1)],
        DEFAULT,
        distance_m=2000,
        commission_bps=TEN_PERCENT,
        packing=2000,
        restaurant_discount=3000,
    )
    assert b.delivery_fee + b.delivery_gst == b.delivery_fee_total == 2500
    assert (b.total, b.payable) == (32950, 33000)
    assert b.restaurant_payout == 25578


def test_discounts_never_go_negative():
    # No tips at Garuda, so the Django test's +500 tip is gone: everything is discounted away.
    b = calculate_bill(
        [(1000, 1)],
        DEFAULT,
        distance_m=2000,
        commission_bps=TEN_PERCENT,
        restaurant_discount=99999,
        platform_coupon=99999,
    )
    assert (b.food_taxable, b.payable, b.restaurant_discount, b.platform_coupon) == (0, 0, 1000, 2500)
    assert b.restaurant_payout == 0


@pytest.mark.parametrize("items", [[], [(100, 0)], [(-1, 1)]])
def test_bad_input(items):
    with pytest.raises(ValueError):
        calculate_bill(items, DEFAULT, distance_m=2000, commission_bps=TEN_PERCENT)


def test_negative_amounts_and_distance_are_refused():
    with pytest.raises(ValueError):
        calculate_bill([(100, 1)], DEFAULT, distance_m=-1, commission_bps=0)
    with pytest.raises(ValueError):
        calculate_bill([(100, 1)], DEFAULT, distance_m=10, commission_bps=0, packing=-1)


def test_distance_slabs():
    assert [slab_fee(m, DEFAULT) for m in (0, 2000, 2001, 6000, 8000)] == [2500, 2500, 3500, 4900, 6500]
    with pytest.raises(billing.OutOfRange):
        calculate_bill([(30000, 1)], DEFAULT, distance_m=8001, commission_bps=0)


def test_rider_pay():
    assert [rider_pay(m, DEFAULT) for m in (1000, 2000, 3500, 8000)] == [2000, 2000, 2900, 5600]


# ---------- unit: Garuda's additions ----------
def test_round_off_and_gst_split():
    # 410 food -> 20.50 GST; 25 slab -> 21.19 + 3.81; 455.50 -> 456 (+0.50).
    b = calculate_bill([(13000, 2), (15000, 1)], DEFAULT, distance_m=700, commission_bps=1500)
    assert (b.food_gst, b.delivery_fee, b.delivery_gst, b.total, b.round_off, b.payable) == (
        2050,
        2119,
        381,
        45550,
        50,
        45600,
    )
    assert billing.split_gst(381) == (190, 191) and billing.split_gst(2050) == (1025, 1025)
    # Commission 15% of 410 = 61.50, GST on it 11.07.
    assert (b.commission, b.commission_gst, b.restaurant_payout) == (6150, 1107, 41000 - 6150 - 1107)


def test_platform_coupon_is_after_gst_and_spares_the_payout():
    plain = calculate_bill([(20000, 1)], DEFAULT, distance_m=100, commission_bps=1500)
    coupon = calculate_bill([(20000, 1)], DEFAULT, distance_m=100, commission_bps=1500, platform_coupon=2000)
    offer = calculate_bill(
        [(20000, 1)], DEFAULT, distance_m=100, commission_bps=1500, restaurant_discount=2000
    )
    assert coupon.payable == plain.payable - 2000 and coupon.restaurant_payout == plain.restaurant_payout
    assert coupon.food_gst == plain.food_gst == 1000
    # A restaurant offer comes off before GST and lowers what the restaurant earns.
    assert offer.food_gst == 900 and offer.restaurant_payout < plain.restaurant_payout


def test_estimated_distance_and_limit():
    # Restaurant (test_restaurants.BODY) to ADDRESS: ~0.56 km straight, x 1.3.
    d = billing.estimate_distance_m(
        BODY["latitude"], BODY["longitude"], ADDRESS["latitude"], ADDRESS["longitude"]
    )
    assert 600 < d < 800
    assert billing.estimate_distance_m(10.0, 79.0, 10.0, 79.0) == 0
    assert billing.distance_km(3449) == Decimal("3.4") and billing.distance_km(3450) == Decimal("3.5")
    assert billing.delivery_limit_m(DEFAULT, None) == 8000
    assert billing.delivery_limit_m(DEFAULT, Decimal("5.0")) == 5000
    assert billing.delivery_limit_m(DEFAULT, Decimal("30.0")) == 8000
    assert billing.delivery_limit_m(Rates(slabs=()), None) is None


# ---------- unit: the Karaikal rate card (migration 0018) ----------
_SHEET_KM = (2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 20)
_SHEET_FEE = (20, 25, 30, 35, 40, 50, 60, 70, 80, 100, 130)
_SHEET_PAY = (22, 25, 30, 35, 40, 45, 55, 60, 68, 78, 100)
SHEET = Rates(
    minimum_order=0,
    slabs=tuple((k * 1000, f * 100) for k, f in zip(_SHEET_KM, _SHEET_FEE, strict=True)),
    rider_slabs=tuple((k * 1000, p * 100) for k, p in zip(_SHEET_KM, _SHEET_PAY, strict=True)),
    platform_fee=500,
    small_order_fee=1000,
    small_order_below=14900,
)


@pytest.mark.parametrize(
    ("distance_m", "fee", "pay"),
    [
        (0, 2000, 2200),
        (2000, 2000, 2200),
        (2001, 2500, 2500),
        (9500, 8000, 6800),
        (11000, 10000, 7800),
        (12001, 13000, 10000),
        (20000, 13000, 10000),
    ],
)
def test_sheet_customer_fee_and_pilot_pay(distance_m, fee, pay):
    assert (slab_fee(distance_m, SHEET), rider_pay(distance_m, SHEET)) == (fee, pay)


def test_sheet_ends_at_20_km():
    with pytest.raises(billing.OutOfRange):
        slab_fee(20001, SHEET)
    # Without a Pilot slab for the distance, the old base + per-km formula still pays.
    assert rider_pay(21000, SHEET) == 2000 + 600 * 19


def test_small_order_pays_platform_and_small_order_fee():
    # ₹100 food under ₹149: 5 food GST + ₹20 delivery + ₹5 platform + ₹10 small order = ₹140.
    b = calculate_bill([(10000, 1)], SHEET, distance_m=1500, commission_bps=TEN_PERCENT)
    assert (b.platform_fee_total, b.small_order_fee_total, b.payable) == (500, 1000, 14000)
    # GST is inside both fees: 5 / 1.18 = 4.24 and 10 / 1.18 = 8.47.
    assert (b.platform_fee, b.small_order_fee, b.fees_gst) == (424, 847, 229)
    assert b.restaurant_payout == 10000 - 1000 - 180  # the fees are Garuda's, not the restaurant's


def test_no_small_order_fee_from_the_threshold():
    b = calculate_bill([(14900, 1)], SHEET, distance_m=1500, commission_bps=0)
    assert (b.platform_fee_total, b.small_order_fee_total) == (500, 0)
    # 149 food + 7.45 GST + 20 delivery + 5 platform = 181.45, rounded to 181.
    assert (b.total, b.payable) == (14900 + 745 + 2000 + 500, 18100)


def test_money_helpers():
    assert billing.paise(Decimal("12.34")) == 1234 and billing.rupees(1234) == Decimal("12.34")
    assert billing.percent_to_bps(Decimal("12.25")) == 1225
    assert rupees_text(Decimal("149.00")) == "149" and rupees_text(Decimal("12.5")) == "12.50"
    assert (km(2000), km(2250), km(8000)) == (Decimal("2.0"), Decimal("2.25"), Decimal("8.0"))
    assert metres(Decimal("2.5")) == 2500


def test_expected_payable_is_optional_money():
    base = {
        "restaurant_id": str(uuid4()),
        "address_id": str(uuid4()),
        "payment_method": "cod",
        "items": [{"food_id": str(uuid4()), "quantity": 1}],
    }
    assert OrderCreateIn(**base).expected_payable is None
    assert OrderCreateIn(**base, expected_payable="235.00").expected_payable == Decimal("235.00")
    with pytest.raises(ValidationError):
        OrderCreateIn(**base, expected_payable="1.234")


_RATES = {
    "minimum_order": "99",
    "food_gst_percent": "5",
    "service_gst_percent": "18",
    "rider_base_pay": "25",
    "rider_base_distance_km": "1.5",
    "rider_per_km": "8",
    "slabs": [{"max_distance_km": "3", "fee": "30"}, {"max_distance_km": "6.5", "fee": "45"}],
}


@pytest.mark.parametrize(
    ("slabs", "fragment"),
    [
        ([], "between 1 and 20"),
        ([{"max_distance_km": str(k), "fee": "30"} for k in range(1, 22)], "between 1 and 20"),
        ([{"max_distance_km": "0.4", "fee": "30"}], "between 0.5 and 50"),
        ([{"max_distance_km": "51", "fee": "30"}], "between 0.5 and 50"),
        ([{"max_distance_km": "3", "fee": "-1"}], "negative"),
        ([{"max_distance_km": "3", "fee": "30", "rider_pay": "-1"}], "Pilot pay"),
        ([{"max_distance_km": "3", "fee": "30"}, {"max_distance_km": "3", "fee": "40"}], "longer"),
        ([{"max_distance_km": "3", "fee": "30"}, {"max_distance_km": "2", "fee": "40"}], "longer"),
        ([{"max_distance_km": "3", "fee": "30"}, {"max_distance_km": "5", "fee": "20"}], "cost less"),
    ],
)
def test_slab_rules(slabs, fragment):
    errors = _slab_errors(BillingSettingsIn(**{**_RATES, "slabs": slabs}))
    assert any(fragment in e for e in errors), errors


def test_valid_slabs_pass():
    assert _slab_errors(BillingSettingsIn(**_RATES)) == []


@pytest.mark.parametrize(
    "bad", [{"food_gst_percent": "29"}, {"minimum_order": "5001"}, {"rider_per_km": "-1"}, {"slabs": "x"}]
)
def test_rates_schema_rejects(bad):
    with pytest.raises(ValidationError):
        BillingSettingsIn(**{**_RATES, **bad})


async def test_billing_endpoints_need_a_token(client):
    assert (await client.post("/api/v1/orders/quote/", json={})).status_code == 401
    assert (await client.get("/api/v1/billing/admin/settings/")).status_code == 401
    assert (await client.put("/api/v1/billing/admin/settings/", json=_RATES)).status_code == 401


# ---------- integration ----------
async def _customer_with_address(client, sent_otps, address: dict | None = None) -> tuple[dict, str]:
    from tests.test_auth import _customer_login

    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    r = await client.post("/api/v1/auth/addresses/", json=address or dict(ADDRESS), headers=customer)
    return customer, r.json()["data"]["id"]


@pytest.mark.usefixtures("db_clean")
async def test_quote_and_order_freeze_the_bill(client, sent_otps):
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    rid, ids, owner = await _open_restaurant_with_menu(client)
    admin = await _admin_headers(client)
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE billing_settings SET minimum_order = 149"))

    # #63: the admin adds a ₹10 packing charge (audited, shown on #45).
    patch = await client.patch(
        f"/api/v1/restaurants/{rid}/commission/",
        json={"commission_rate_percent": 15, "packing_charge": "10"},
        headers=admin,
    )
    assert patch.status_code == 200, patch.text
    assert patch.json()["data"]["packing_charge"] == "10.00"
    too_much = await client.patch(
        f"/api/v1/restaurants/{rid}/commission/",
        json={"commission_rate_percent": 15, "packing_charge": "501"},
        headers=admin,
    )
    assert too_much.status_code == 400 and "packing_charge" in too_much.json()["error"]["details"]
    rows = (await client.get("/api/v1/restaurants/admin/all/", headers=admin)).json()["data"]
    assert rows[0]["packing_charge"] == "10.00"
    async with engine.connect() as conn:
        audit = (
            await conn.execute(
                text("SELECT new_values FROM admin_audit_logs WHERE action = 'restaurant.commission'")
            )
        ).scalar()
    assert audit == {"commission_rate_percent": "15", "packing_charge": "10"}

    # The restaurant's own ₹10 offer.
    offer = {"code": "spice10", "discount_type": "flat", "discount_value": 10}
    made = await client.post(f"/api/v1/restaurants/{rid}/coupons/", json=offer, headers=owner)
    assert made.status_code == 201, made.text

    customer, aid = await _customer_with_address(client, sent_otps)
    cart = {"restaurant_id": rid, "address_id": aid, "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}
    quote = "/api/v1/orders/quote/"

    # Minimum order: one dosa is ₹100.
    small = await client.post(quote, json=cart, headers=customer)
    assert small.status_code == 400
    assert small.json()["error"]["details"]["items"] == ["Minimum order is ₹149. Add ₹49 more."]

    cart["items"][0]["quantity"] = 2
    cart["coupon_code"] = "SPICE10"
    q = await client.post(quote, json=cart, headers=customer)
    assert q.status_code == 200, q.text
    bill = q.json()["data"]
    distance = billing.estimate_distance_m(
        BODY["latitude"], BODY["longitude"], ADDRESS["latitude"], ADDRESS["longitude"]
    )
    # 200 food + 10 packing - 10 offer = 200 taxable, 10 GST; 25 slab = 21.19 + 3.81. Pays 235.
    assert bill == {
        "distance_km": str(billing.distance_km(distance)),
        "item_total": "200.00",
        "packing_charge": "10.00",
        "restaurant_discount": "10.00",
        "food_taxable": "200.00",
        "food_gst": "10.00",
        "food_cgst": "5.00",
        "food_sgst": "5.00",
        "food_gst_percent": "5.00",
        "delivery_fee_total": "25.00",
        "delivery_fee": "21.19",
        "delivery_gst": "3.81",
        "delivery_cgst": "1.90",
        "delivery_sgst": "1.91",
        "service_gst_percent": "18.00",
        "platform_fee": "0.00",
        "small_order_fee": "0.00",
        "small_order_below": "0.00",
        "fees_gst": "0.00",
        "platform_discount": "0.00",
        "coupon_code": "SPICE10",
        "total": "235.00",
        "round_off": "0.00",
        "payable": "235.00",
    }
    async with engine.connect() as conn:
        used = await conn.scalar(text("SELECT times_used FROM coupons WHERE code = 'SPICE10'"))
        orders = await conn.scalar(text("SELECT count(*) FROM orders"))
    assert used == 0 and orders == 0  # a quote writes nothing

    # #24 with a stale expected_payable: 409 price_changed, no order, the coupon isn't used.
    place = {**cart, "payment_method": "cod"}
    stale = await client.post(
        "/api/v1/orders/", json={**place, "expected_payable": "230.00"}, headers=customer
    )
    assert stale.status_code == 409 and stale.json()["error"]["code"] == "price_changed"
    async with engine.connect() as conn:
        used = await conn.scalar(text("SELECT times_used FROM coupons WHERE code = 'SPICE10'"))
        orders = await conn.scalar(text("SELECT count(*) FROM orders"))
    assert used == 0 and orders == 0

    r = await client.post("/api/v1/orders/", json={**place, "expected_payable": "235.00"}, headers=customer)
    assert r.status_code == 201, r.text
    o = r.json()["data"]
    assert o["bill"] == bill and o["total_amount"] == "235.00"
    assert (o["subtotal"], o["packing_charge"], o["delivery_fee"], o["tax_amount"], o["discount_amount"]) == (
        "200.00",
        "10.00",
        "21.19",
        "13.81",
        "10.00",
    )
    assert o["restaurant_payout"] is None and o["rider_pay"] is None  # customer's view
    async with engine.connect() as conn:
        row = (
            (
                await conn.execute(
                    text(
                        "SELECT distance_m, commission_amount, commission_gst, restaurant_payout, rider_pay,"
                        " rates_used FROM orders WHERE id = :o"
                    ),
                    {"o": o["id"]},
                )
            )
            .mappings()
            .one()
        )
    # Commission 15% of 200 = 30, GST 5.40; payout 200 - 35.40. Inside 2 km: rider base pay 20.
    assert row["distance_m"] == distance
    assert (str(row["commission_amount"]), str(row["commission_gst"]), str(row["restaurant_payout"])) == (
        "30.00",
        "5.40",
        "164.60",
    )
    assert str(row["rider_pay"]) == "20.00"
    assert row["rates_used"]["commission_rate_percent"] == "15.00" and len(row["rates_used"]["slabs"]) == 4

    # The owner sees the payout, not the rider's pay (#29).
    mine = (await client.get("/api/v1/orders/restaurant-orders/", headers=owner)).json()["data"][0]
    assert (mine["restaurant_payout"], mine["commission_amount"], mine["commission_gst"]) == (
        "164.60",
        "30.00",
        "5.40",
    )
    assert mine["rider_pay"] is None and mine["bill"]["payable"] == "235.00"


@pytest.mark.usefixtures("db_clean")
async def test_quote_refuses_unpinned_and_far_addresses(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}

    async def quote_for(address: dict):
        r = await client.post("/api/v1/auth/addresses/", json=address, headers=customer)
        cart = {
            "restaurant_id": rid,
            "address_id": r.json()["data"]["id"],
            "items": [{"food_id": str(ids["dosa"]), "quantity": 2}],
        }
        return await client.post("/api/v1/orders/quote/", json=cart, headers=customer)

    unpinned = {k: v for k, v in ADDRESS.items() if k not in ("latitude", "longitude")}
    r = await quote_for(unpinned)
    assert r.status_code == 400
    assert r.json()["error"]["details"]["address_id"] == ["Set this address's location on the map first."]

    far = await quote_for({**ADDRESS, "latitude": 11.2})  # ~30 km: past the 8 km slab
    assert far.status_code == 400
    assert far.json()["error"]["details"]["address_id"] == [
        "Sorry, this restaurant doesn't deliver to this address."
    ]

    # ~6.4 km: inside the slabs (6-8 km: 65.00), until the owner limits the radius to 5 km.
    mid = {**ADDRESS, "latitude": 10.97, "longitude": 79.838}
    ok_ = await quote_for(mid)
    assert ok_.status_code == 200 and ok_.json()["data"]["delivery_fee_total"] == "65.00"
    await client.patch(
        f"/api/v1/restaurants/{rid}/delivery-radius/", json={"delivery_radius_km": 5}, headers=owner
    )
    assert (await quote_for(mid)).status_code == 400

    # An unknown (or another customer's) address looks missing (404); owners can't quote (403).
    items = [{"food_id": str(ids["dosa"]), "quantity": 2}]
    stranger = {"restaurant_id": rid, "address_id": str(uuid4()), "items": items}
    other = await client.post("/api/v1/orders/quote/", json=stranger, headers=customer)
    assert other.status_code == 404
    assert (await client.post("/api/v1/orders/quote/", json={}, headers=owner)).status_code == 403


@pytest.mark.usefixtures("db_clean")
async def test_rider_sees_rider_pay_not_the_payout(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    oid, _customer, _owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    board = (await client.get("/api/v1/delivery/orders/available/", headers=r1)).json()["data"]
    job = next(o for o in board if o["id"] == oid)
    assert (
        job["rider_pay"] == "20.00" and job["restaurant_payout"] is None and job["commission_amount"] is None
    )
    notes = (await client.get("/api/v1/notifications/", headers=r1)).json()["data"]
    assert any(n["notification_type"] == "order_available" and n["body"].endswith("₹20.00") for n in notes)

    # An order from before 0011 shows its delivery fee as the rider's pay.
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET rider_pay = NULL WHERE id = :o"), {"o": oid})
        fee = await conn.scalar(text("SELECT delivery_fee FROM orders WHERE id = :o"), {"o": oid})
    board = (await client.get("/api/v1/delivery/orders/available/", headers=r1)).json()["data"]
    assert next(o for o in board if o["id"] == oid)["rider_pay"] == str(fee)


@pytest.mark.usefixtures("db_clean")
async def test_admin_rates_screen(client, sent_otps):
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    url = "/api/v1/billing/admin/settings/"
    admin = await _admin_headers(client)
    rid, ids, owner = await _open_restaurant_with_menu(client)
    assert (await client.get(url, headers=owner)).status_code == 403
    assert (await client.put(url, json=_RATES, headers=owner)).status_code == 403

    got = (await client.get(url, headers=admin)).json()["data"]
    assert got["slabs"] == [
        {"max_distance_km": "2.0", "fee": "25.00", "rider_pay": None},
        {"max_distance_km": "4.0", "fee": "35.00", "rider_pay": None},
        {"max_distance_km": "6.0", "fee": "49.00", "rider_pay": None},
        {"max_distance_km": "8.0", "fee": "65.00", "rider_pay": None},
    ]
    assert (got["food_gst_percent"], got["service_gst_percent"], got["rider_base_distance_km"]) == (
        "5.00",
        "18.00",
        "2.0",
    )

    bad = await client.put(url, json={**_RATES, "slabs": []}, headers=admin)
    assert bad.status_code == 400 and "slabs" in bad.json()["error"]["details"]
    bad = await client.put(url, json={**_RATES, "food_gst_percent": "30"}, headers=admin)
    assert bad.status_code == 400 and "food_gst_percent" in bad.json()["error"]["details"]

    r = await client.put(url, json=_RATES, headers=admin)
    assert r.status_code == 200, r.text
    new = r.json()["data"]
    assert (
        new["minimum_order"],
        new["rider_base_pay"],
        new["rider_base_distance_km"],
        new["rider_per_km"],
    ) == (
        "99.00",
        "25.00",
        "1.5",
        "8.00",
    )
    assert new["slabs"] == [
        {"max_distance_km": "3.0", "fee": "30.00", "rider_pay": None},
        {"max_distance_km": "6.5", "fee": "45.00", "rider_pay": None},
    ]
    assert (await client.get(url, headers=admin)).json()["data"]["slabs"] == new["slabs"]
    async with engine.connect() as conn:
        audit = (
            (
                await conn.execute(
                    text(
                        "SELECT old_values, new_values FROM admin_audit_logs"
                        " WHERE action = 'billing.settings'"
                    )
                )
            )
            .mappings()
            .all()
        )
    assert len(audit) == 1 and len(audit[0]["old_values"]["slabs"]) == 4
    assert audit[0]["new_values"]["slabs"][1] == {"max_distance_km": "6.5", "fee": "45.00", "rider_pay": None}

    # New bills use the new slab.
    customer, aid = await _customer_with_address(client, sent_otps)
    cart = {"restaurant_id": rid, "address_id": aid, "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}
    q = await client.post("/api/v1/orders/quote/", json=cart, headers=customer)
    assert q.status_code == 200, q.text
    assert q.json()["data"]["delivery_fee_total"] == "30.00"


@pytest.mark.usefixtures("db_clean")
async def test_rate_card_fees_are_saved_and_frozen(client, sent_otps):
    """0018: the admin saves the sheet (Pilot pay per slab, platform + small-order fee); a ₹100
    order pays both fees, passes orders_total_matches and freezes the Pilot's slab pay."""
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    admin = await _admin_headers(client)
    rid, ids, _owner = await _open_restaurant_with_menu(client)
    sheet = {
        **_RATES,
        "minimum_order": "0",
        "platform_fee": "5",
        "small_order_fee": "10",
        "small_order_below": "149",
        "slabs": [
            {"max_distance_km": str(k), "fee": str(f), "rider_pay": str(p)}
            for k, f, p in zip(_SHEET_KM, _SHEET_FEE, _SHEET_PAY, strict=True)
        ],
    }
    r = await client.put("/api/v1/billing/admin/settings/", json=sheet, headers=admin)
    assert r.status_code == 200, r.text
    saved = r.json()["data"]
    assert (saved["platform_fee"], saved["small_order_fee"], saved["small_order_below"]) == (
        "5.00",
        "10.00",
        "149.00",
    )
    assert saved["slabs"][0] == {"max_distance_km": "2.0", "fee": "20.00", "rider_pay": "22.00"}
    assert len(saved["slabs"]) == 11

    # An older admin app that doesn't send the fees keeps them.
    old_app = {
        k: v for k, v in sheet.items() if k not in ("platform_fee", "small_order_fee", "small_order_below")
    }
    r = await client.put("/api/v1/billing/admin/settings/", json=old_app, headers=admin)
    assert r.json()["data"]["platform_fee"] == "5.00"

    customer, aid = await _customer_with_address(client, sent_otps)
    distance = billing.estimate_distance_m(
        BODY["latitude"], BODY["longitude"], ADDRESS["latitude"], ADDRESS["longitude"]
    )
    rates = Rates(
        slabs=SHEET.slabs,
        rider_slabs=SHEET.rider_slabs,
        platform_fee=500,
        small_order_fee=1000,
        small_order_below=14900,
    )
    cart = {"restaurant_id": rid, "address_id": aid, "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}
    q = await client.post("/api/v1/orders/quote/", json=cart, headers=customer)
    assert q.status_code == 200, q.text  # ₹100 is under the old ₹149 minimum: now allowed
    bill = q.json()["data"]
    assert (bill["platform_fee"], bill["small_order_fee"], bill["fees_gst"]) == ("5.00", "10.00", "2.29")
    expected = billing.calculate_bill([(10000, 1)], rates, distance_m=distance, commission_bps=0)
    assert bill["payable"] == str(billing.rupees(expected.payable))

    o = await client.post("/api/v1/orders/", json={**cart, "payment_method": "cod"}, headers=customer)
    assert o.status_code == 201, o.text
    async with engine.connect() as conn:
        row = (
            (
                await conn.execute(
                    text("SELECT extra_fees, total_amount, rider_pay, rates_used FROM orders WHERE id = :o"),
                    {"o": o.json()["data"]["id"]},
                )
            )
            .mappings()
            .one()
        )
    assert str(row["extra_fees"]) == "12.71"  # 4.24 + 8.47 before GST
    assert str(row["total_amount"]) == bill["payable"]
    assert row["rider_pay"] == billing.rupees(rider_pay(distance, rates))
    assert row["rates_used"]["platform_fee"] == "5.00" and len(row["rates_used"]["rider_slabs"]) == 11
