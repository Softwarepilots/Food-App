"""FCM push: what is queued, when it is sent (after commit only), the customer texts, the
message FCM gets, dead tokens, and #123 (register a phone's token)."""

import asyncio
from types import SimpleNamespace
from uuid import uuid4

import pytest
from firebase_admin import messaging
from sqlalchemy import text

from app.core.database import engine
from app.modules.notifications import push
from app.modules.notifications import service as notifications

TOKEN = "fcm-token-" + "x" * 40


class _FakeDb:
    def __init__(self):
        self.added: list = []
        self.info: dict = {}

    def add_all(self, objs):
        self.added.extend(objs)


def test_each_notification_row_is_queued_as_a_push():
    db = _FakeDb()
    owner, order = uuid4(), uuid4()
    notifications.add_notifications(db, [owner], "New order received", "Order #GRD-1", "order_received",
                                    {"order_id": order})  # fmt: skip
    [p] = db.info["garuda_push"]
    assert p.user_ids == (owner,) and p.title == "New order received"
    assert p.data == {"order_id": str(order)}  # FCM data values must be strings
    notifications.add_notifications(db, [], "T", "B", "x")  # nobody: nothing queued
    assert len(db.info["garuda_push"]) == 1


def test_channels_pick_the_sound():
    assert push.channel_for("order_received") == push.ORDER_RING  # Partner: 3 min ringtone
    assert push.channel_for("order_available") == push.JOB_RING  # Pilot: 40 s ringtone
    assert push.channel_for("order_accepted") == push.ALERT  # customer: accepted, eagle
    assert push.channel_for("order_cancelled") == push.CANCEL
    assert push.channel_for("order_delivered") == push.GENERAL


def test_customer_texts():
    oid, cid = uuid4(), uuid4()
    order = {"customer_id": cid, "order_number": "GRD-1001", "restaurant_name": "Hotel Saravana"}
    p = push.customer_push(order, oid, "accepted")
    assert p.user_ids == (cid,) and p.notification_type == "order_accepted"
    assert p.body == "Hotel Saravana accepted order #GRD-1001 and is preparing it."
    assert p.data == {"order_id": str(oid), "status": "accepted"}
    assert push.customer_push(order, oid, "cancelled").notification_type == "order_cancelled"
    assert push.customer_push(order, oid, "preparing") is None  # not worth a buzz
    unnumbered = push.customer_push({**order, "order_number": None}, oid, "delivered")
    assert f"#{str(oid)[:8].upper()}" in unnumbered.body


def test_message_uses_the_channel_and_strings():
    p = push.Push(
        (uuid4(),), "Order cancelled", "Order #1 was cancelled.", "order_cancelled", {"order_id": "o"}
    )
    m = push._message(p, [TOKEN])
    assert m.tokens == [TOKEN]
    assert m.data == {"order_id": "o", "type": "order_cancelled"}
    assert m.android.priority == "high"
    assert m.android.notification.channel_id == push.CANCEL
    assert m.android.notification.sound == "garuda_cancel"


async def test_send_marks_dead_tokens_inactive(monkeypatch):
    marked: list = []

    class _Db:
        async def __aenter__(self):
            return self

        async def __aexit__(self, *a):
            return False

        async def commit(self):
            pass

    async def tokens(_db, _ids):
        return ["good", "dead"]

    async def deactivate(_db, toks):
        marked.extend(toks)

    def fake_send(msg, app=None):
        dead = messaging.UnregisteredError("gone")
        return SimpleNamespace(responses=[SimpleNamespace(exception=None), SimpleNamespace(exception=dead)])

    monkeypatch.setattr(push, "SessionLocal", _Db)
    monkeypatch.setattr(push.repo, "active_tokens", tokens)
    monkeypatch.setattr(push.repo, "deactivate_tokens", deactivate)
    monkeypatch.setattr(push, "firebase_app", lambda: None)
    monkeypatch.setattr(push.messaging, "send_each_for_multicast", fake_send)
    await push.send(push.Push((uuid4(),), "T", "B", "welcome", {}))
    assert marked == ["dead"]


async def test_send_never_raises(monkeypatch):
    async def boom(_db, _ids):
        raise RuntimeError("db down")

    monkeypatch.setattr(push.repo, "active_tokens", boom)
    await push.send(push.Push((uuid4(),), "T", "B", "welcome", {}))  # logged, not raised


async def test_device_route_needs_a_token(client):
    r = await client.post("/api/v1/notifications/devices/", json={"token": TOKEN, "platform": "android"})
    assert r.status_code == 401


# ---------- integration ----------
@pytest.fixture
def sent_pushes(monkeypatch):
    """Firebase 'on', but every push is captured instead of reaching FCM."""
    sent: list[push.Push] = []

    async def capture(p):
        sent.append(p)

    monkeypatch.setattr(push, "enabled", lambda: True)
    monkeypatch.setattr(push, "send", capture)
    return sent


async def _settle():
    for _ in range(20):  # let the background sends run
        await asyncio.sleep(0)


@pytest.mark.usefixtures("db_clean")
async def test_register_device_moves_a_phone_between_users(client, sent_otps):
    from tests.test_auth import _customer_login

    a = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    b = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps, '+919876500000'))['access']}"}
    url = "/api/v1/notifications/devices/"
    bad = await client.post(url, json={"token": TOKEN, "platform": "blackberry"}, headers=a)
    assert bad.status_code == 400 and "platform" in bad.json()["error"]["details"]

    assert (
        await client.post(url, json={"token": TOKEN, "platform": "android"}, headers=a)
    ).status_code == 200
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE user_device_tokens SET is_active = false"))
    # The same phone signs in as someone else: one row, now theirs and active again.
    assert (
        await client.post(url, json={"token": TOKEN, "platform": "android"}, headers=b)
    ).status_code == 200
    async with engine.connect() as conn:
        rows = (await conn.execute(text("SELECT u.phone_number, d.is_active FROM user_device_tokens d"
                                         " JOIN users u ON u.id = d.user_id"))).all()  # fmt: skip
    assert rows == [("+919876500000", True)]


@pytest.mark.usefixtures("db_clean")
async def test_order_flow_pushes_after_commit(client, sent_otps, sent_pushes):
    from tests.test_tracking import _out_for_delivery

    oid, customer, owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    await _settle()
    kinds = [p.notification_type for p in sent_pushes]
    # Partner: new order (eagle). Customer: accepted (eagle), packed. Riders: new job, both online.
    assert "order_received" in kinds and "order_accepted" in kinds and "order_ready_for_pickup" in kinds
    [job] = [p for p in sent_pushes if p.notification_type == "order_available"]
    assert len(job.user_ids) == 2 and job.data == {"order_id": oid} and " · ₹" in job.body
    assert "order_preparing" not in kinds

    sent_pushes.clear()
    await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    await _settle()
    assert {p.notification_type for p in sent_pushes} == {"rider_assigned", "order_rider_assigned"}

    from tests.test_riders import _pick_up

    sent_pushes.clear()
    await _pick_up(client, oid, r1)
    await _settle()
    kinds = {p.notification_type for p in sent_pushes}
    assert kinds == {"rider_arrived", "rider_picked_up", "order_out_for_delivery"}
    assert push.channel_for("rider_arrived") == push.ALERT


@pytest.mark.usefixtures("db_clean")
async def test_customers_own_cancel_is_not_pushed_back_to_them(client, sent_otps, sent_pushes):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_tracking import DROP

    rid, ids, _owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602",
            **DROP}  # fmt: skip
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    oid = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    sent_pushes.clear()
    r = await client.post(
        f"/api/v1/orders/{oid}/cancel/", json={"reason": "changed my mind"}, headers=customer
    )
    assert r.status_code == 200, r.text
    await _settle()
    # Only the restaurant hears about it (cancel sound); the customer did it themselves.
    assert [p.notification_type for p in sent_pushes] == ["order_cancelled"]
    assert push.channel_for("order_cancelled") == push.CANCEL


async def test_rollback_drops_queued_pushes(services_up, sent_pushes):
    from app.core.database import SessionLocal

    async with SessionLocal() as db:
        await db.execute(text("SELECT 1"))  # a transaction, as in a real request
        push.queue(db, push.Push((uuid4(),), "T", "B", "welcome", {}))
        await db.rollback()
        await db.commit()  # nothing left to send
    await _settle()
    assert sent_pushes == []


async def test_commit_sends_queued_pushes(services_up, sent_pushes):
    from app.core.database import SessionLocal

    async with SessionLocal() as db:
        await db.execute(text("SELECT 1"))
        push.queue(db, push.Push((uuid4(),), "T", "B", "welcome", {}))
        assert sent_pushes == []  # nothing before the commit
        await db.commit()
    await _settle()
    assert [p.notification_type for p in sent_pushes] == ["welcome"]
