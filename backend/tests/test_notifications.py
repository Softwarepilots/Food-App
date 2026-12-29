"""Notifications: #94-97 and the rows other actions write (ready_for_pickup, delivered, verified)."""

from uuid import uuid4

import pytest
from sqlalchemy import text

from app.core.database import engine
from app.modules.notifications import service as notifications
from app.modules.notifications.models import Notification


class _FakeDb:
    def __init__(self):
        self.added: list = []
        self.info: dict = {}

    def add_all(self, objs):
        self.added.extend(objs)


def test_add_notifications_only_adds_rows():
    db = _FakeDb()
    a, b = uuid4(), uuid4()
    notifications.add_notifications(db, [a, b], "T", "B", "order_available", {"order_id": "x"})
    assert [(n.user_id, n.notification_type, n.data) for n in db.added] == [
        (a, "order_available", {"order_id": "x"}),
        (b, "order_available", {"order_id": "x"}),
    ]
    assert all(isinstance(n, Notification) for n in db.added)
    notifications.add_notifications(db, [], "T", "B", "x")  # no recipients: nothing, no error
    assert len(db.added) == 2


def test_hook_texts():
    from decimal import Decimal

    db = _FakeDb()
    rider, order = uuid4(), uuid4()
    notifications.notify_delivery_completed(db, rider, order, Decimal("40.00"))
    notifications.notify_rider_verified(db, rider)
    notifications.notify_pilot_welcome(db, rider)
    assert [(n.title, n.body, n.notification_type) for n in db.added] == [
        ("Delivery completed", "₹40.00 credited", "delivery_completed"),
        ("You're verified", "You can now go online and accept orders.", "account_verified"),
        ("Welcome to Garuda Pilot", "Together We Deliver...", "welcome"),
    ]
    assert db.added[0].data == {"order_id": str(order)}


async def test_notification_routes_need_a_token(client):
    assert (await client.get("/api/v1/notifications/")).status_code == 401
    assert (await client.get("/api/v1/notifications/unread-count/")).status_code == 401
    assert (await client.post(f"/api/v1/notifications/{uuid4()}/read/")).status_code == 401
    assert (await client.post("/api/v1/notifications/read-all/")).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_rider_notifications_flow(client, sent_otps):
    """Verify -> online -> order ready (both online riders told) -> deliver; then read them."""
    from tests.test_auth import _customer_login
    from tests.test_tracking import _out_for_delivery

    oid, _customer, _owner, r1, r2 = await _out_for_delivery(client, sent_otps)
    lst = "/api/v1/notifications/"

    items = (await client.get(lst, headers=r1)).json()["data"]
    # Newest first: the order became ready after the rider was verified.
    assert [n["notification_type"] for n in items] == ["order_available", "account_verified"]
    avail = items[0]
    assert avail["title"] == "New order available" and avail["data"] == {"order_id": oid}
    assert " · ₹" in avail["body"]
    assert avail["is_read"] is False and avail["read_at"] is None
    assert [n["notification_type"] for n in (await client.get(lst, headers=r2)).json()["data"]][0] == (
        "order_available"
    )

    await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    from tests.test_riders import _at, _pick_up

    await _pick_up(client, oid, r1)
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=r1
        )
    ).status_code == 200
    items = (await client.get(lst, headers=r1)).json()["data"]
    assert items[0]["notification_type"] == "delivery_completed" and items[0]["body"].endswith(" credited")
    assert (await client.get(f"{lst}unread-count/", headers=r1)).json()["data"] == {"count": 3}

    # Read one; someone else's is 404 (never 403), and an unknown id too.
    nid = items[0]["id"]
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    assert (await client.post(f"{lst}{nid}/read/", headers=r2)).status_code == 404
    assert (await client.post(f"{lst}{nid}/read/", headers=customer)).status_code == 404
    assert (await client.post(f"{lst}{uuid4()}/read/", headers=r1)).status_code == 404
    r = await client.post(f"{lst}{nid}/read/", headers=r1)
    assert r.status_code == 200 and r.json()["data"]["is_read"] is True and r.json()["data"]["read_at"]

    assert (await client.post(f"{lst}read-all/", headers=r1)).json()["data"] == {"updated": 2}
    assert (await client.get(f"{lst}unread-count/", headers=r1)).json()["data"] == {"count": 0}
    assert (await client.post(f"{lst}read-all/", headers=r1)).json()["data"] == {"updated": 0}


@pytest.mark.usefixtures("db_clean")
async def test_ready_for_pickup_with_no_rider_online_still_works(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_tracking import DROP

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602",
            **DROP}  # fmt: skip
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    oid = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    for step in ({"status": "accepted", "prep_time_minutes": 10}, {"status": "preparing"}):
        await client.patch(f"/api/v1/orders/{oid}/status/", json=step, headers=owner)
    r = await client.patch(
        f"/api/v1/orders/{oid}/status/", json={"status": "ready_for_pickup"}, headers=owner
    )
    assert r.status_code == 200, r.text
    async with engine.begin() as conn:
        # No rider rows; the owner's own "New order received" (COD, #24) is the only one.
        kinds = (await conn.execute(text("SELECT notification_type FROM notifications"))).scalars().all()
        assert kinds == ["order_received"]
