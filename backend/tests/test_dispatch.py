"""Migration 0017: nearby job board (#40), the customer's 20 km (#13), late Pilot release."""

import pytest
from sqlalchemy import text

from app.core.config import settings
from app.core.database import SessionLocal, engine
from app.modules.riders.service import release_idle_riders
from tests.test_tracking import _out_for_delivery

BOARD = "/api/v1/delivery/orders/available/"
LOC = "/api/v1/delivery/partners/me/location/"
# The restaurant pin from tests.test_restaurants.BODY.
R_LAT, R_LNG = 10.9254, 79.838


async def _sql(sql: str, **p):
    async with engine.begin() as conn:
        r = await conn.execute(text(sql), p)
        return r.first() if r.returns_rows else None


async def _release() -> int:
    async with SessionLocal() as db:
        return await release_idle_riders(db)


async def _idle_for(oid: str, minutes: int = 11) -> None:
    """Pretend the Pilot accepted `minutes` ago."""
    await _sql(
        "UPDATE orders SET rider_assigned_at = now() - make_interval(mins => :m) WHERE id = :o",
        m=minutes,
        o=oid,
    )
    await _sql(
        "UPDATE delivery_partner_locations SET moved_at = now() - make_interval(mins => :m)", m=minutes
    )


@pytest.mark.usefixtures("db_clean")
async def test_board_lists_only_nearby_orders(client, sent_otps):
    oid, _customer, _owner, r1, _r2 = await _out_for_delivery(client, sent_otps)

    near = await client.get(BOARD, params={"lat": 10.93, "lng": 79.84}, headers=r1)  # ~0.6 km away
    assert near.status_code == 200, near.text
    assert [o["id"] for o in near.json()["data"]] == [oid]
    far = (await client.get(BOARD, params={"lat": 11.0, "lng": 79.84}, headers=r1)).json()  # ~8 km
    assert far["data"] == [] and far["meta"]["count"] == 0
    # An older Pilot app sends no point: every ready order, as before.
    assert [o["id"] for o in (await client.get(BOARD, headers=r1)).json()["data"]] == [oid]
    # The point is kept, so new-order alerts can go to nearby Pilots.
    assert (await _sql("SELECT count(*) FROM delivery_partner_locations"))[0] == 1
    assert (await client.get(BOARD, params={"lat": 91, "lng": 0}, headers=r1)).status_code == 400


@pytest.mark.usefixtures("db_clean")
async def test_customer_sees_restaurants_within_the_explore_radius(client, sent_otps, monkeypatch):
    _oid, customer, *_ = await _out_for_delivery(client, sent_otps)
    url = "/api/v1/restaurants/"
    point = {"lat": R_LAT + 0.009, "lng": R_LNG}  # ~1 km from the restaurant

    assert len((await client.get(url, params=point, headers=customer)).json()["data"]) == 1
    monkeypatch.setattr(settings, "customer_explore_km", 0.5)
    assert (await client.get(url, params=point, headers=customer)).json()["data"] == []
    # No point (no address chosen yet): not limited.
    assert len((await client.get(url, headers=customer)).json()["data"]) == 1


@pytest.mark.usefixtures("db_clean")
async def test_idle_pilot_loses_the_order_to_a_nearby_one(client, sent_otps):
    oid, _customer, owner, r1, r2 = await _out_for_delivery(client, sent_otps)
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 200
    assert await _release() == 0  # just accepted

    # Standing still ~2 km from the restaurant for 11 minutes.
    assert (
        await client.put(LOC, json={"latitude": R_LAT + 0.018, "longitude": R_LNG}, headers=r1)
    ).status_code == 200
    await _idle_for(oid)
    assert await _release() == 1

    row = await _sql("SELECT delivery_partner_id, pickup_code, status::text FROM orders WHERE id = :o", o=oid)
    assert tuple(row) == (None, None, "ready_for_pickup")
    assert (await _sql("SELECT reason FROM order_rider_releases WHERE order_id = :o", o=oid))[0] == "idle"
    me = (await client.get("/api/v1/delivery/partners/me/", headers=r1)).json()["data"]
    assert me["status"] == "online"
    kinds = [
        n["notification_type"]
        for n in (await client.get("/api/v1/notifications/", headers=r1)).json()["data"]
    ]
    assert "order_released" in kinds
    owner_kinds = [
        n["notification_type"]
        for n in (await client.get("/api/v1/notifications/", headers=owner)).json()["data"]
    ]
    assert "rider_released" in owner_kinds

    # The idle Pilot isn't offered it again; a nearby Pilot is, and can take it.
    near = {"lat": 10.93, "lng": 79.84}
    assert (await client.get(BOARD, params=near, headers=r1)).json()["data"] == []
    assert [o["id"] for o in (await client.get(BOARD, params=near, headers=r2)).json()["data"]] == [oid]
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r2)).status_code == 200
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 409


@pytest.mark.usefixtures("db_clean")
async def test_late_pilot_loses_the_order_even_while_moving(client, sent_otps):
    oid, *_rest, r1, _r2 = await _out_for_delivery(client, sent_otps)
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 200
    await client.put(LOC, json={"latitude": R_LAT + 0.018, "longitude": R_LNG}, headers=r1)
    await _sql("UPDATE orders SET rider_assigned_at = now() - interval '9 minutes' WHERE id = :o", o=oid)
    assert await _release() == 0  # still has a minute

    # Riding (just moved ~110 m) but not there 11 minutes after accepting (Jan 2027 rule).
    await client.put(LOC, json={"latitude": R_LAT + 0.017, "longitude": R_LNG}, headers=r1)
    await _sql("UPDATE orders SET rider_assigned_at = now() - interval '11 minutes' WHERE id = :o", o=oid)
    assert await _release() == 1


@pytest.mark.usefixtures("db_clean")
async def test_waiting_at_the_restaurant_or_arrived_keeps_the_order(client, sent_otps):
    from tests.test_riders import _at

    oid, *_rest, r1, _r2 = await _out_for_delivery(client, sent_otps)
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 200

    # Waiting at the restaurant without tapping Arrived: not idle.
    await client.put(LOC, json={"latitude": R_LAT, "longitude": R_LNG}, headers=r1)
    await _idle_for(oid)
    assert await _release() == 0

    # Arrived: never released, and the database refuses it too.
    await client.post(
        f"/api/v1/delivery/orders/{oid}/arrived/", json=await _at(oid, "restaurant"), headers=r1
    )
    await _sql("UPDATE delivery_partner_locations SET latitude = latitude + 0.05")
    await _idle_for(oid)
    assert await _release() == 0
    with pytest.raises(Exception, match="already has a rider"):
        await _sql("UPDATE orders SET delivery_partner_id = NULL WHERE id = :o", o=oid)


@pytest.mark.usefixtures("db_clean")
async def test_declined_order_leaves_only_that_pilots_board(client, sent_otps):
    oid, _customer, _owner, r1, r2 = await _out_for_delivery(client, sent_otps)
    near = {"lat": 10.93, "lng": 79.84}
    url = f"/api/v1/delivery/orders/{oid}/decline/"

    res = await client.post(url, headers=r1)
    assert res.status_code == 200, res.text
    assert res.json()["data"] == {"declined": True}
    assert (await client.post(url, headers=r1)).status_code == 200  # twice is fine
    assert (await client.get(BOARD, params=near, headers=r1)).json()["data"] == []
    assert [o["id"] for o in (await client.get(BOARD, params=near, headers=r2)).json()["data"]] == [oid]

    # Taken by another Pilot: nothing left to decline.
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r2)).status_code == 200
    assert (await client.post(url, headers=r2)).status_code == 404
    assert (await client.post(url, headers=_customer)).status_code == 403
