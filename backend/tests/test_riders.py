"""Riders: #37, #38 (profile) and #50, #51 (admin verification)."""

import re
from uuid import uuid4

import pytest
from sqlalchemy import text

from app.core.database import engine
from tests.test_orders import ADDRESS
from tests.test_restaurants import BODY, _owner_headers


async def test_partner_routes_need_a_token(client):
    assert (await client.get("/api/v1/delivery/partners/me/")).status_code == 401


async def _at(oid: str, place: str) -> dict:
    """The rider's GPS fix for #124 (place="restaurant") / #43 (place="customer"): exactly on that
    pin, so the geofence passes. Old rows without a pin aren't checked; any point does."""
    async with engine.connect() as conn:
        row = (
            await conn.execute(
                text(
                    "SELECT r.latitude, r.longitude, o.delivery_latitude, o.delivery_longitude"
                    " FROM orders o JOIN restaurants r ON r.id = o.restaurant_id WHERE o.id = :o"
                ),
                {"o": oid},
            )
        ).one()
    lat, lng = row[:2] if place == "restaurant" else row[2:]
    if lat is None:
        lat, lng = 10.92, 79.83
    return {"latitude": str(lat), "longitude": str(lng)}


async def _pick_up(client, oid: str, rider: dict) -> dict:
    """#124 Arrived + #125 Pickup with the code the restaurant's app shows (read from the DB here)."""
    async with engine.connect() as conn:
        code = await conn.scalar(text("SELECT pickup_code FROM orders WHERE id = :o"), {"o": oid})
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/arrived/", json=await _at(oid, "restaurant"), headers=rider
        )
    ).status_code == 200
    r = await client.post(f"/api/v1/delivery/orders/{oid}/pickup/", json={"code": code}, headers=rider)
    assert r.status_code == 200, r.text
    return r.json()["data"]


async def _rider_headers(client, n: int = 1, *, ready: bool = True) -> tuple[dict, str]:
    """`ready`: documents and bank account are in, so #38 (create profile) is accepted."""
    r = await client.post(
        "/api/v1/auth/register/",
        json={
            "email": f"rider{n}@x.in",
            "phone_number": f"+91970000000{n}",
            "full_name": "Karthik",
            "password": "longpassword",
            "role": "delivery_partner",
        },
    )
    assert r.status_code == 201, r.text
    data = r.json()["data"]
    uid = data["user"]["id"]
    if ready:
        async with engine.begin() as conn:
            for kind in ("aadhaar", "pan_card", "driving_licence", "selfie"):
                await conn.execute(
                    text(
                        "INSERT INTO rider_documents (user_id, document_type, storage_path, content_type,"
                        " file_size_bytes) VALUES (:u, CAST(:k AS rider_document_type), :p, 'image/jpeg', 10)"
                    ),
                    {"u": uid, "k": kind, "p": f"riders/{uid}/{kind}/a.jpg"},
                )
            await conn.execute(
                text(
                    "INSERT INTO rider_bank_accounts (user_id, account_number, ifsc_code)"
                    " VALUES (:u, '123456789012', 'SBIN0001234')"
                ),
                {"u": uid},
            )
    return {"Authorization": f"Bearer {data['access']}"}, uid


@pytest.mark.usefixtures("db_clean")
async def test_my_partner_profile(client):
    rider, uid = await _rider_headers(client)
    me = "/api/v1/delivery/partners/me/"

    # No profile yet: 404, which the app turns into the Setup screen.
    r = await client.get(me, headers=rider)
    assert r.status_code == 404 and r.json()["error"]["code"] == "not_found"

    async with engine.begin() as conn:
        await conn.execute(
            text(
                "INSERT INTO delivery_partners (user_id, vehicle_number, license_number, is_verified,"
                " rating_avg, total_deliveries)"
                " VALUES (:u, 'PY02 AB 1234', 'PY0220190012345', true, 4.7, 312)"
            ),
            {"u": uid},
        )
    p = (await client.get(me, headers=rider)).json()["data"]
    assert p == {
        "user_id": uid,
        "vehicle_type": "motorcycle",
        "vehicle_number": "PY02 AB 1234",
        "license_number": "PY0220190012345",
        "status": "offline",
        "is_verified": True,
        "rating_avg": "4.70",
        "total_deliveries": 312,
        "upi_id": None,
    }

    # Another rider sees only their own (none); other roles are refused.
    other, _ = await _rider_headers(client, 2)
    assert (await client.get(me, headers=other)).status_code == 404
    assert (await client.get(me, headers=await _owner_headers(client))).status_code == 403


def test_partner_create_schema():
    from pydantic import ValidationError

    from app.modules.riders.schemas import PartnerCreateIn

    b = PartnerCreateIn(vehicle_number=" py02 ab 1234 ", license_number="py0220190012345")
    assert (b.vehicle_type, b.vehicle_number, b.license_number) == (
        "motorcycle",
        "PY02 AB 1234",
        "PY0220190012345",
    )
    for bad in (
        {"vehicle_number": "   ", "license_number": "L1"},
        {"vehicle_number": "V1", "license_number": ""},
        {"vehicle_type": "truck", "vehicle_number": "V1", "license_number": "L1"},
    ):
        with pytest.raises(ValidationError):
            PartnerCreateIn(**bad)


@pytest.mark.usefixtures("db_clean")
async def test_create_partner_profile(client):
    rider, uid = await _rider_headers(client)
    me = "/api/v1/delivery/partners/me/"
    body = {"vehicle_type": "scooter", "vehicle_number": "py02 ab 1234", "license_number": "PY0220190012345"}

    r = await client.post(me, json=body, headers=rider)
    assert r.status_code == 201, r.text
    p = r.json()["data"]
    # A new rider is offline and unverified until an admin verifies.
    assert (p["user_id"], p["vehicle_type"], p["vehicle_number"]) == (uid, "scooter", "PY02 AB 1234")
    assert (p["status"], p["is_verified"], p["rating_avg"], p["total_deliveries"]) == (
        "offline",
        False,
        "0.00",
        0,
    )
    assert (await client.get(me, headers=rider)).json()["data"] == p

    # One profile per rider; blank numbers are field errors; other roles are refused.
    assert (await client.post(me, json=body, headers=rider)).status_code == 409
    other, _ = await _rider_headers(client, 2)
    bad = await client.post(me, json={**body, "license_number": "  "}, headers=other)
    assert bad.status_code == 400 and "license_number" in bad.json()["error"]["details"]
    assert (await client.post(me, json=body, headers=await _owner_headers(client))).status_code == 403


# ---------- A7: #50 list, #51 verify ----------
@pytest.mark.usefixtures("db_clean")
async def test_admin_verifies_riders(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    rider, uid = await _rider_headers(client)
    body = {"vehicle_number": "PY02 AB 1234", "license_number": "PY0220190012345"}
    assert (await client.post("/api/v1/delivery/partners/me/", json=body, headers=rider)).status_code == 201
    admin = await _admin_headers(client)
    partners = "/api/v1/delivery/admin/partners/"
    verify = f"{partners}{uid}/verify/"

    # #50: filters by verification; no licence number in the row (N5); admins only.
    r = (await client.get(f"{partners}?is_verified=false", headers=admin)).json()
    assert [p["user_id"] for p in r["data"]] == [uid] and r["meta"]["count"] == 1
    assert r["data"][0]["full_name"] == "Karthik" and "license_number" not in r["data"][0]
    assert (await client.get(f"{partners}?is_verified=true", headers=admin)).json()["data"] == []
    assert (await client.get(partners, headers=rider)).status_code == 403

    # #51 verify, then the same again (no second audit row).
    v = await client.post(verify, json={"is_verified": True}, headers=admin)
    assert v.status_code == 200 and v.json()["data"]["is_verified"] is True
    assert (await client.post(verify, json={"is_verified": True}, headers=admin)).status_code == 200
    assert (
        await client.post(f"{partners}{uuid4()}/verify/", json={"is_verified": True}, headers=admin)
    ).status_code == 404
    assert (await client.post(verify, json={"is_verified": False}, headers=rider)).status_code == 403

    # A rider out on a delivery can't be unverified (409).
    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    oid = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE delivery_partners SET status = 'on_delivery' WHERE user_id = :u"), {"u": uid}
        )
        for step in ("accepted", "preparing", "ready_for_pickup"):
            await conn.execute(
                text(
                    "UPDATE orders SET status = CAST(:s AS order_status), estimated_prep_minutes = 20"
                    " WHERE id = :o"
                ),
                {"s": step, "o": oid},
            )
        await conn.execute(
            text("UPDATE orders SET delivery_partner_id = :u, status = 'out_for_delivery' WHERE id = :o"),
            {"u": uid, "o": oid},
        )
    assert (await client.post(verify, json={"is_verified": False}, headers=admin)).status_code == 409

    # Delivered -> unverify works and forces the rider offline.
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET status = 'delivered' WHERE id = :o"), {"o": oid})
    u = (await client.post(verify, json={"is_verified": False}, headers=admin)).json()["data"]
    assert (u["is_verified"], u["status"]) == (False, "offline")
    async with engine.connect() as conn:
        actions = (
            (
                await conn.execute(
                    text("SELECT action FROM admin_audit_logs WHERE entity_id = :u ORDER BY created_at, id"),
                    {"u": uid},
                )
            )
            .scalars()
            .all()
        )
    assert actions == ["delivery_partner.verify", "delivery_partner.unverify"]


# ---------- D9: #39 online/offline ----------
@pytest.mark.usefixtures("db_clean")
async def test_rider_goes_online_and_offline(client):
    from tests.test_restaurants import _admin_headers

    rider, uid = await _rider_headers(client)
    status = "/api/v1/delivery/partners/me/status/"

    def put(s, headers=rider):
        return client.patch(status, json={"status": s}, headers=headers)

    assert (await put("online")).status_code == 404  # no profile yet
    body = {"vehicle_number": "PY02 AB 1234", "license_number": "PY0220190012345"}
    await client.post("/api/v1/delivery/partners/me/", json=body, headers=rider)

    # Unverified: offline is fine, online is refused; on_delivery is never the rider's choice.
    assert (await put("online")).status_code == 403
    assert (await put("offline")).json()["data"]["status"] == "offline"
    assert (await put("on_delivery")).status_code == 400

    admin = await _admin_headers(client)
    await client.post(
        f"/api/v1/delivery/admin/partners/{uid}/verify/", json={"is_verified": True}, headers=admin
    )
    assert (await put("online")).json()["data"]["status"] == "online"
    assert (await client.get("/api/v1/delivery/partners/me/", headers=rider)).json()["data"][
        "status"
    ] == "online"
    assert (await put("offline")).json()["data"]["status"] == "offline"

    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE delivery_partners SET status = 'on_delivery' WHERE user_id = :u"), {"u": uid}
        )
    assert (await put("offline")).status_code == 409  # N12: finish the delivery first
    assert (await put("online", headers=admin)).status_code == 403  # riders only


# ---------- D6: #40 job board, #41 accept ----------
@pytest.mark.usefixtures("db_clean")
async def test_job_board_and_accept(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    admin = await _admin_headers(client)
    body = {"vehicle_number": "PY02 AB 1234", "license_number": "PY0220190012345"}
    riders = []
    for n in (1, 2):
        headers, uid = await _rider_headers(client, n)
        await client.post("/api/v1/delivery/partners/me/", json=body, headers=headers)
        riders.append((headers, uid))
    (r1, uid1), (r2, _) = riders
    board = "/api/v1/delivery/orders/available/"

    # Unverified and offline riders can't see the board.
    assert (await client.get(board, headers=r1)).status_code == 403
    for _, uid in riders:
        await client.post(
            f"/api/v1/delivery/admin/partners/{uid}/verify/", json={"is_verified": True}, headers=admin
        )
    assert (await client.get(board, headers=r1)).status_code == 403  # verified but offline
    for headers, _ in riders:
        await client.patch("/api/v1/delivery/partners/me/status/", json={"status": "online"}, headers=headers)

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    oid = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]

    # Only ready_for_pickup orders reach the board.
    assert (await client.get(board, headers=r1)).json()["data"] == []
    for step in (
        {"status": "accepted", "prep_time_minutes": 10},
        {"status": "preparing"},
        {"status": "ready_for_pickup"},
    ):
        await client.patch(f"/api/v1/orders/{oid}/status/", json=step, headers=owner)
    listed = (await client.get(board, headers=r1)).json()["data"]
    assert [o["id"] for o in listed] == [oid]
    assert listed[0]["customer_name"] is None and listed[0]["customer_phone"] is None  # section 7

    # #41: rider 1 claims it; rider 2 is too late; rider 1 is now on a delivery.
    got = await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    assert got.status_code == 200, got.text
    o = got.json()["data"]
    # Assigned, still at the restaurant (0015): the rider never sees the pickup code.
    assert (
        o["status"] == "ready_for_pickup" and o["delivery_partner_name"] == "Karthik" and o["customer_name"]
    )
    assert o["pickup_code"] is None and o["rider_arrived_at"] is None
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r2)).status_code == 409
    assert (await client.post(f"/api/v1/delivery/orders/{uuid4()}/accept/", headers=r2)).status_code == 404
    # Holding one order not yet picked up: the board shows only that restaurant's other orders.
    assert (await client.get(board, headers=r1)).json()["data"] == []
    assert (await client.get(board, headers=r2)).json()["data"] == []
    me = (await client.get("/api/v1/delivery/partners/me/", headers=r1)).json()["data"]
    assert me["status"] == "on_delivery"
    async with engine.connect() as conn:
        last = (
            await conn.execute(
                text(
                    "SELECT to_status::text, changed_by FROM order_status_history WHERE order_id = :o"
                    " ORDER BY id DESC LIMIT 1"
                ),
                {"o": oid},
            )
        ).one()
    assert last[0] == "ready_for_pickup"  # accepting no longer changes the status
    assert (await client.get(board, headers=owner)).status_code == 403  # riders only


# ---------- D8: #42 my deliveries, #43 deliver ----------
@pytest.mark.usefixtures("db_clean")
async def test_my_deliveries_and_deliver(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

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
    r1, r2 = riders

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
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
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)).status_code == 200
    await _pick_up(client, oid, r1)

    # #42: only the rider's own orders; the phone is there while delivering.
    mine = "/api/v1/delivery/orders/mine/"
    active = (await client.get(mine, headers=r1)).json()
    assert [o["id"] for o in active["data"]] == [oid] and active["meta"]["count"] == 1
    assert active["data"][0]["customer_name"] == "Asha" and active["data"][0]["customer_phone"]
    assert (await client.get(mine, headers=r2)).json()["data"] == []
    assert (await client.get(mine, headers=customer)).status_code == 403

    # #43: only the assigned rider; then delivered + COD paid; rider back online with +1.
    deliver = f"/api/v1/delivery/orders/{oid}/deliver/"
    assert (await client.post(deliver, json=await _at(oid, "customer"), headers=r2)).status_code == 404
    d = await client.post(deliver, json=await _at(oid, "customer"), headers=r1)
    assert d.status_code == 200, d.text
    o = d.json()["data"]
    assert (o["status"], o["payment_status"], o["customer_phone"]) == ("delivered", "paid", None)
    assert (
        await client.post(deliver, json=await _at(oid, "customer"), headers=r1)
    ).status_code == 409  # delivered is final
    me = (await client.get("/api/v1/delivery/partners/me/", headers=r1)).json()["data"]
    assert (me["status"], me["total_deliveries"]) == ("online", 1)
    history = (await client.get(mine, headers=r1)).json()["data"][0]
    assert history["status"] == "delivered" and history["customer_phone"] is None  # hidden once done
    assert (await client.get("/api/v1/delivery/orders/available/", headers=r1)).status_code == 200
    async with engine.connect() as conn:
        delivered_at = (
            await conn.execute(text("SELECT delivered_at FROM orders WHERE id = :o"), {"o": oid})
        ).scalar()
    assert delivered_at is not None

    # Finished: customer and restaurant see only masked numbers (they contact Garuda support);
    # the admin still sees them in full.
    seen = (await client.get(f"/api/v1/orders/{oid}/", headers=customer)).json()["data"]
    assert re.fullmatch(r"\+\d\d \*+\d{4}", seen["delivery_partner_phone"])
    by_owner = (await client.get("/api/v1/orders/restaurant-orders/", headers=owner)).json()["data"]
    assert re.fullmatch(r"\+\d\d \*+\d{4}", by_owner[0]["customer_phone"])
    by_admin = (await client.get("/api/v1/orders/admin/all/", headers=admin)).json()["data"]
    assert "*" not in (by_admin[0].get("customer_phone") or "")


def test_mask_phone():
    from app.modules.orders.service import _for_viewer, mask_phone

    assert mask_phone("+916380144457") == "+91 ******4457"
    assert mask_phone(None) is None
    row = {
        "status": "delivered",
        "customer_phone": "+916380144457",
        "delivery_partner_phone": "+919876543210",
    }
    assert _for_viewer(row, "restaurant_owner")["customer_phone"] == "+91 ******4457"
    assert _for_viewer(row, "customer")["delivery_partner_phone"] == "+91 ******3210"
    assert _for_viewer(row, "delivery_partner")["customer_phone"] is None
    assert _for_viewer(row, "admin")["customer_phone"] == "+916380144457"
    live = {**row, "status": "out_for_delivery"}
    assert _for_viewer(live, "restaurant_owner")["customer_phone"] == "+916380144457"


# ---------- pickup handover: #124 arrived, #125 pickup code (migration 0015) ----------
@pytest.mark.usefixtures("db_clean")
async def test_pickup_needs_the_restaurants_code(client, sent_otps):
    from app.modules.riders.schemas import PickupIn
    from tests.test_tracking import _out_for_delivery  # leaves the order ready, riders online

    oid, customer, owner, r1, r2 = await _out_for_delivery(client, sent_otps)
    base = f"/api/v1/delivery/orders/{oid}"
    # Not assigned yet: neither step is open to anyone.
    assert (
        await client.post(f"{base}/arrived/", json=await _at(oid, "restaurant"), headers=r1)
    ).status_code == 404
    assert (await client.post(f"{base}/accept/", headers=r1)).status_code == 200

    # The restaurant sees the code; the customer and the rider never do.
    async def seen_by_owner():
        rows = (await client.get("/api/v1/orders/restaurant-orders/", headers=owner)).json()["data"]
        return next(o for o in rows if o["id"] == oid)

    owner_view = await seen_by_owner()
    code = owner_view["pickup_code"]
    assert code and len(code) == 4 and code.isdigit()
    assert owner_view["delivery_partner_name"] and owner_view["rider_arrived_at"] is None
    assert (await client.get(f"/api/v1/orders/{oid}/", headers=customer)).json()["data"][
        "pickup_code"
    ] is None
    mine = (await client.get("/api/v1/delivery/orders/mine/", headers=r1)).json()["data"][0]
    assert mine["status"] == "ready_for_pickup" and mine["pickup_code"] is None

    # Another rider: 404. Arrived twice: one notification, same time.
    assert (
        await client.post(f"{base}/arrived/", json=await _at(oid, "restaurant"), headers=r2)
    ).status_code == 404
    first = (await client.post(f"{base}/arrived/", json=await _at(oid, "restaurant"), headers=r1)).json()[
        "data"
    ]["rider_arrived_at"]
    again = (await client.post(f"{base}/arrived/", json=await _at(oid, "restaurant"), headers=r1)).json()[
        "data"
    ]["rider_arrived_at"]
    assert first and first == again
    assert (await seen_by_owner())["rider_arrived_at"] == first
    kinds = [
        n["notification_type"]
        for n in (await client.get("/api/v1/notifications/", headers=owner)).json()["data"]
    ]
    assert kinds.count("rider_arrived") == 1

    # Can't deliver before pickup; bad format is a field error; a wrong code too.
    assert (
        await client.post(f"{base}/deliver/", json=await _at(oid, "customer"), headers=r1)
    ).status_code == 409
    bad = await client.post(f"{base}/pickup/", json={"code": "12a4"}, headers=r1)
    assert bad.status_code == 400 and "code" in bad.json()["error"]["details"]
    wrong = "0000" if code != "0000" else "1111"
    w = await client.post(f"{base}/pickup/", json={"code": wrong}, headers=r1)
    assert w.status_code == 400 and "code" in w.json()["error"]["details"]

    ok = await client.post(f"{base}/pickup/", json={"code": f" {code} "}, headers=r1)
    assert ok.status_code == 200, ok.text
    assert ok.json()["data"]["status"] == "out_for_delivery" and ok.json()["data"]["picked_up_at"]
    assert (await seen_by_owner())["pickup_code"] is None  # done: the code is no longer shown
    assert (await client.post(f"{base}/pickup/", json={"code": code}, headers=r1)).status_code == 409
    assert (
        await client.post(f"{base}/arrived/", json=await _at(oid, "restaurant"), headers=r1)
    ).status_code == 409
    assert (
        await client.post(f"{base}/deliver/", json=await _at(oid, "customer"), headers=r1)
    ).status_code == 200
    assert PickupIn(code=" 0420 ").code == "0420"


@pytest.mark.usefixtures("db_clean")
async def test_arrived_and_delivered_need_the_rider_on_the_spot(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    oid, _customer, _owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    base = f"/api/v1/delivery/orders/{oid}"
    assert (await client.post(f"{base}/accept/", headers=r1)).status_code == 200

    def moved(spot: dict, metres: float) -> dict:
        # ~111 km per degree of latitude: shift the point north by `metres`.
        return {**spot, "latitude": str(round(float(spot["latitude"]) + metres / 111_000, 6))}

    restaurant = await _at(oid, "restaurant")
    assert (await client.post(f"{base}/arrived/", headers=r1)).status_code == 400  # no GPS fix
    far = await client.post(f"{base}/arrived/", json=moved(restaurant, 2000), headers=r1)
    assert far.status_code == 409 and far.json()["error"]["code"] == "too_far", far.text
    assert "km from the restaurant" in far.json()["error"]["message"]
    near = await client.post(f"{base}/arrived/", json=moved(restaurant, 120), headers=r1)
    assert near.status_code == 200 and near.json()["data"]["rider_arrived_at"]

    await _pick_up(client, oid, r1)
    customer = await _at(oid, "customer")
    far = await client.post(f"{base}/deliver/", json=moved(customer, 600), headers=r1)
    assert far.status_code == 409 and far.json()["error"]["code"] == "too_far"
    assert "m from the customer" in far.json()["error"]["message"]
    async with engine.connect() as conn:
        status = await conn.scalar(text("SELECT status::text FROM orders WHERE id = :o"), {"o": oid})
    assert status == "out_for_delivery"  # nothing changed
    ok = await client.post(f"{base}/deliver/", json=moved(customer, 50), headers=r1)
    assert ok.status_code == 200 and ok.json()["data"]["status"] == "delivered"


@pytest.mark.usefixtures("db_clean")
async def test_five_wrong_pickup_codes_lock_pickup(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    oid, _customer, _owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    base = f"/api/v1/delivery/orders/{oid}"
    await client.post(f"{base}/accept/", headers=r1)
    async with engine.connect() as conn:
        code = await conn.scalar(text("SELECT pickup_code FROM orders WHERE id = :o"), {"o": oid})
    wrong = "0000" if code != "0000" else "1111"
    for _ in range(5):
        assert (await client.post(f"{base}/pickup/", json={"code": wrong}, headers=r1)).status_code == 400
    # Locked for 15 minutes, even with the right code.
    assert (await client.post(f"{base}/pickup/", json={"code": code}, headers=r1)).status_code == 429


# ---------- two orders at once (settings.rider_max_orders, same restaurant) ----------
@pytest.mark.usefixtures("db_clean")
async def test_rider_adds_a_second_order_from_the_same_restaurant(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    o1, customer, owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    first = (await client.get(f"/api/v1/orders/{o1}/", headers=customer)).json()["data"]

    async def ready_order() -> str:
        async with engine.connect() as conn:
            aid = await conn.scalar(text("SELECT id FROM addresses LIMIT 1"))
            fid = await conn.scalar(text("SELECT food_id FROM order_items WHERE order_id = :o"), {"o": o1})
        body = {"restaurant_id": first["restaurant_id"], "address_id": str(aid), "payment_method": "cod",
                "items": [{"food_id": str(fid), "quantity": 1}]}  # fmt: skip
        r = await client.post("/api/v1/orders/", json=body, headers=customer)
        assert r.status_code == 201, r.text
        oid = r.json()["data"]["id"]
        for step in ({"status": "accepted", "prep_time_minutes": 10}, {"status": "preparing"},
                     {"status": "ready_for_pickup"}):  # fmt: skip
            await client.patch(f"/api/v1/orders/{oid}/status/", json=step, headers=owner)
        return oid

    o2, o3 = await ready_order(), await ready_order()
    board = "/api/v1/delivery/orders/available/"
    me = "/api/v1/delivery/partners/me/"
    assert (await client.post(f"/api/v1/delivery/orders/{o1}/accept/", headers=r1)).status_code == 200
    assert (await client.get(me, headers=r1)).json()["data"]["status"] == "on_delivery"
    open_now = (await client.get(board, headers=r1)).json()["data"]
    assert {o["id"] for o in open_now} == {o2, o3}
    assert open_now[0]["restaurant_address"] and open_now[0]["restaurant_latitude"]

    # Another restaurant's order is neither listed nor accepted while holding o1.
    other_owner = await _owner_headers(client, 2)
    other = (await client.post("/api/v1/restaurants/", json=BODY, headers=other_owner)).json()["data"]["id"]
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET restaurant_id = :r WHERE id = :o"), {"r": other, "o": o3})
    assert [o["id"] for o in (await client.get(board, headers=r1)).json()["data"]] == [o2]
    far = await client.post(f"/api/v1/delivery/orders/{o3}/accept/", headers=r1)
    assert far.status_code == 409 and "same restaurant" in far.json()["error"]["message"]

    # The second one from the same restaurant: fine. Then full (2), so the board says finish first.
    assert (await client.post(f"/api/v1/delivery/orders/{o2}/accept/", headers=r1)).status_code == 200
    assert (await client.get(board, headers=r1)).status_code == 409

    # Deliver both: still on a delivery after the first, back online after the second.
    for oid in (o1, o2):
        await _pick_up(client, oid, r1)
    deliver = "/api/v1/delivery/orders/{}/deliver/"
    assert (
        await client.post(deliver.format(o1), json=await _at(o1, "customer"), headers=r1)
    ).status_code == 200
    assert (await client.get(me, headers=r1)).json()["data"]["status"] == "on_delivery"
    assert (
        await client.post(deliver.format(o2), json=await _at(o2, "customer"), headers=r1)
    ).status_code == 200
    assert (await client.get(me, headers=r1)).json()["data"]["status"] == "online"


@pytest.mark.usefixtures("db_clean")
async def test_no_second_order_once_the_first_is_picked_up(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    o1, _customer, _owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    assert (await client.post(f"/api/v1/delivery/orders/{o1}/accept/", headers=r1)).status_code == 200
    await _pick_up(client, o1, r1)
    assert (await client.get("/api/v1/delivery/orders/available/", headers=r1)).status_code == 409
