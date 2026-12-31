"""Live tracking: #70 (rider shares a GPS point) and #71 (the order's tracking map)."""

from decimal import Decimal
from uuid import uuid4

import pytest
from pydantic import ValidationError

from app.modules.riders.schemas import LocationIn

DROP = {"latitude": "10.925400", "longitude": "79.838000"}  # Karaikal beach road


async def test_tracking_routes_need_a_token(client):
    assert (await client.put("/api/v1/delivery/partners/me/location/", json=DROP)).status_code == 401
    assert (await client.get(f"/api/v1/orders/{uuid4()}/tracking/")).status_code == 401


def test_location_schema_matches_the_db_checks():
    ok = LocationIn(latitude=Decimal("10.9"), longitude=Decimal("79.8"), heading=Decimal("359.99"))
    assert ok.heading == Decimal("359.99")
    assert LocationIn(latitude=Decimal("-90"), longitude=Decimal("180")).heading is None
    for bad in (
        {"latitude": 90.1, "longitude": 0},
        {"latitude": 0, "longitude": -180.1},
        {"latitude": 0, "longitude": 0, "heading": 360},
        {"latitude": 0, "longitude": 0, "heading": -1},
    ):
        with pytest.raises(ValidationError):
            LocationIn(**bad)


async def _out_for_delivery(client, sent_otps) -> tuple[str, dict, dict, dict, dict]:
    """An order a verified rider has picked up. Returns (order id, customer, owner, rider, other rider)."""
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers
    from tests.test_riders import _rider_headers

    admin = await _admin_headers(client)
    body = {"vehicle_number": "PY02 AB 1234", "license_number": "PY0220190012345"}
    riders = []
    for n in (1, 2):
        headers, uid = await _rider_headers(client, n)
        await client.post("/api/v1/delivery/partners/me/", json=body, headers=headers)
        await client.post(
            f"/api/v1/delivery/admin/partners/{uid}/verify/", json={"is_verified": True}, headers=admin
        )
        await client.patch("/api/v1/delivery/partners/me/status/", json={"status": "online"}, headers=headers)
        riders.append(headers)

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602",
            **DROP}  # fmt: skip
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    oid = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    for step in (
        {"status": "accepted", "prep_time_minutes": 10},
        {"status": "preparing"},
        {"status": "ready_for_pickup"},
    ):
        await client.patch(f"/api/v1/orders/{oid}/status/", json=step, headers=owner)
    return oid, customer, owner, riders[0], riders[1]


@pytest.mark.usefixtures("db_clean")
async def test_rider_location_reaches_the_customers_map(client, sent_otps):
    oid, customer, owner, r1, r2 = await _out_for_delivery(client, sent_otps)
    loc = "/api/v1/delivery/partners/me/location/"
    track = f"/api/v1/orders/{oid}/tracking/"
    point = {"latitude": 10.9201, "longitude": 79.8312, "heading": 45}

    # Before pickup: nothing to share, and the map has no rider yet.
    assert (await client.put(loc, json=point, headers=r1)).status_code == 409
    before = (await client.get(track, headers=customer)).json()["data"]
    assert before["status"] == "ready_for_pickup" and before["rider"] is None
    assert before["delivery"] == {"latitude": "10.925400", "longitude": "79.838000"}
    assert before["restaurant"]["latitude"] is not None

    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 200
    # Riding to the restaurant: shared too since 0017, so an idle Pilot can be noticed.
    assert (await client.put(loc, json=point, headers=r1)).status_code == 200
    from tests.test_riders import _at, _pick_up

    await _pick_up(client, oid, r1)
    r = await client.put(loc, json=point, headers=r1)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["order_id"] == oid
    assert (await client.put(loc, json={"latitude": 91, "longitude": 0}, headers=r1)).status_code == 400

    # The customer and the assigned rider see the point; nobody else sees the order at all.
    seen = (await client.get(track, headers=customer)).json()["data"]
    assert seen["status"] == "out_for_delivery"
    assert (Decimal(seen["rider"]["latitude"]), Decimal(seen["rider"]["heading"])) == (
        Decimal("10.9201"),
        Decimal("45"),
    )
    assert (await client.get(track, headers=r1)).json()["data"]["rider"] == seen["rider"]
    assert (await client.get(track, headers=r2)).status_code == 404  # not their delivery
    assert (await client.put(loc, json=point, headers=r2)).status_code == 409  # r2 carries nothing
    assert (await client.get(track, headers=owner)).status_code == 403
    assert (await client.get(f"/api/v1/orders/{uuid4()}/tracking/", headers=customer)).status_code == 404

    # Delivered: the rider's pin is gone and sharing stops.
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=r1
        )
    ).status_code == 200
    done = (await client.get(track, headers=customer)).json()["data"]
    assert (done["status"], done["rider"]) == ("delivered", None)
    assert (await client.put(loc, json=point, headers=r1)).status_code == 409


@pytest.mark.usefixtures("db_clean")
async def test_another_customer_cannot_track_the_order(client, sent_otps):
    from tests.test_auth import _customer_login

    oid, *_ = await _out_for_delivery(client, sent_otps)
    other = await _customer_login(client, sent_otps, phone="+919811122233")
    r = await client.get(
        f"/api/v1/orders/{oid}/tracking/", headers={"Authorization": f"Bearer {other['access']}"}
    )
    assert r.status_code == 404
