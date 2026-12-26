"""Garuda Partner (restaurant owners): #66 phone login (migration 0009), #98 earnings and the
owner's notifications (new / cancelled / picked up / delivered orders, approvals, documents)."""

import json
from datetime import UTC, datetime, timedelta
from decimal import Decimal
from types import SimpleNamespace
from uuid import uuid4

import pytest
from sqlalchemy import text
from sqlalchemy.exc import NoReferencedTableError

from app.core.database import engine
from app.core.exceptions import NotFound, PermissionDenied
from app.core.periods import IST
from app.modules.auth import service as auth_service
from app.modules.auth.schemas import FirebaseAuthIn
from app.modules.notifications import service as notifications
from app.modules.notifications.models import Notification
from app.modules.payments import service as payments_service
from app.modules.restaurants.service import payout
from tests.test_pilot_auth import _FakeDb
from tests.test_restaurant_documents import PNG, _upload, fake_storage  # noqa: F401  (fixture)

PARTNER_PHONE = "+919822223333"


# ---------- #66 unit ----------
@pytest.fixture
def sign_in(monkeypatch):
    async def run(existing, **kwargs):
        async def by_phone(_db, _phone):
            return existing

        async def auth_response(_db, user):
            return user

        monkeypatch.setattr(auth_service.repo, "user_by_phone", by_phone)
        monkeypatch.setattr(auth_service, "_auth_response", auth_response)
        db = _FakeDb()
        return await auth_service._phone_sign_in(db, PARTNER_PHONE, **kwargs), db

    return run


def test_firebase_schema_accepts_restaurant_owner():
    b = FirebaseAuthIn(id_token="t", role="restaurant_owner", full_name="Meena", gender="female")
    assert (b.role, b.full_name, b.gender) == ("restaurant_owner", "Meena", "female")


async def test_unknown_number_without_name_is_404_for_partner(sign_in):
    with pytest.raises(NotFound, match="No Garuda Partner account") as e:
        await sign_in(None, full_name=None, role="restaurant_owner")
    assert e.value.code == "not_found"


async def test_unknown_number_with_name_creates_partner_and_welcome(sign_in, monkeypatch):
    async def verified(_db, _redis, _body):
        return "emailcode:meena@x.in"

    class Redis:
        async def delete(self, _key):
            pass

    monkeypatch.setattr(auth_service, "_verified_credentials", verified)
    body = FirebaseAuthIn(id_token="t", email="meena@x.in", password="longpassword", email_code="123456")
    user, db = await sign_in(
        None, full_name="Meena", role="restaurant_owner", gender="female", redis=Redis(), body=body
    )
    assert (user.role, user.full_name, user.gender, user.email, user.is_email_verified) == (
        "restaurant_owner",
        "Meena",
        "female",
        "meena@x.in",
        True,
    )
    (welcome,) = [n for n in db.added if isinstance(n, Notification)]
    assert (welcome.user_id, welcome.notification_type, welcome.title, welcome.body) == (
        user.id,
        "welcome",
        "Welcome to Garuda Partner",
        "Set up your restaurant to start receiving orders.",
    )


async def test_partner_role_mismatch_deactivated_and_gender(sign_in):
    rider = SimpleNamespace(role="delivery_partner", is_active=True, gender=None)
    with pytest.raises(PermissionDenied, match="different Garuda account"):
        await sign_in(rider, full_name="X", role="restaurant_owner")
    owner = SimpleNamespace(role="restaurant_owner", is_active=True, gender=None)
    with pytest.raises(PermissionDenied, match="belongs to a partner account"):
        await sign_in(owner, full_name=None, role="customer")
    with pytest.raises(PermissionDenied, match="different Garuda account"):
        await sign_in(owner, full_name=None, role="delivery_partner")

    user, db = await sign_in(owner, full_name=None, role="restaurant_owner", gender="male")
    assert user is owner and owner.gender == "male" and not db.added
    await sign_in(owner, full_name=None, role="restaurant_owner", gender="female")
    assert owner.gender == "male"  # set once, never overwritten

    gone = SimpleNamespace(role="restaurant_owner", is_active=False, gender=None)
    with pytest.raises(PermissionDenied, match="deactivated"):
        await sign_in(gone, full_name=None, role="restaurant_owner")


# ---------- #98 unit ----------
def test_payout_rounds_each_part():
    assert payout(Decimal("200"), Decimal("30.005"), Decimal("169.995")) == (
        Decimal("200.00"),
        Decimal("30.00"),
        Decimal("170.00"),
    )
    assert payout(None, None, None) == (Decimal("0.00"), Decimal("0.00"), Decimal("0.00"))


# ---------- notification hooks: unit ----------
@pytest.fixture
def order_ctx(monkeypatch):
    ctx = {
        "owner_id": uuid4(),
        "order_number": "GRD-1001",
        "total_amount": Decimal("350.00"),
        "visible_to_restaurant": True,
    }

    async def fake(_db, _order_id):
        return ctx

    monkeypatch.setattr(notifications.repo, "order_for_owner", fake)
    return ctx


async def test_owner_order_hook_texts(order_ctx):
    db, oid = _FakeDb(), uuid4()
    await notifications.notify_order_received(db, oid)
    await notifications.notify_order_cancelled(db, oid)
    await notifications.notify_rider_picked_up(db, oid, "Ravi")
    await notifications.notify_order_delivered(db, oid)
    assert [(n.title, n.body, n.notification_type) for n in db.added] == [
        ("New order received", "Order #GRD-1001 · ₹350.00", "order_received"),
        ("Order cancelled", "Order #GRD-1001 was cancelled by the customer.", "order_cancelled"),
        ("Rider on the way", "Ravi picked up order #GRD-1001.", "rider_picked_up"),
        ("Order delivered", "Order #GRD-1001 was delivered.", "order_delivered"),
    ]
    assert all(n.user_id == order_ctx["owner_id"] and n.data == {"order_id": str(oid)} for n in db.added)


async def test_cancel_of_an_order_the_restaurant_never_saw_is_silent(order_ctx):
    order_ctx["visible_to_restaurant"] = False
    db = _FakeDb()
    await notifications.notify_order_cancelled(db, uuid4())
    assert db.added == []


def test_order_label_falls_back_to_the_id():
    oid = uuid4()
    assert notifications.order_label("GRD-7", oid) == "GRD-7"
    assert notifications.order_label(None, oid) == str(oid)[:8].upper()


def test_approval_and_document_hook_texts():
    db, owner, rid, did = _FakeDb(), uuid4(), uuid4(), uuid4()
    notifications.notify_restaurant_reviewed(db, owner, rid, "approved", None)
    notifications.notify_restaurant_reviewed(db, owner, rid, "rejected", "FSSAI mismatch")
    notifications.notify_document_reviewed(db, owner, rid, did, "fssai_license", "approved", None)
    notifications.notify_document_reviewed(db, owner, rid, did, "pan_card", "rejected", "Blurry")
    assert [(n.title, n.body, n.notification_type) for n in db.added] == [
        ("Restaurant approved", "You can now start accepting orders.", "restaurant_approved"),
        ("Restaurant not approved", "Reason: FSSAI mismatch", "restaurant_rejected"),
        ("Document approved", "Your FSSAI licence was approved.", "document_approved"),
        ("Document rejected", "Your PAN card was rejected. Reason: Blurry", "document_rejected"),
    ]
    assert db.added[0].data == {"restaurant_id": str(rid)}
    assert db.added[2].data == {"restaurant_id": str(rid), "document_id": str(did)}


async def test_mark_paid_notifies_only_when_it_flipped_the_order(monkeypatch):
    calls = []

    class _Db:
        async def commit(self):
            pass

    async def notify(_db, order_id):
        calls.append(order_id)

    async def publish(*_a):
        pass

    monkeypatch.setattr(payments_service.notifications, "notify_order_received", notify)
    monkeypatch.setattr(payments_service, "_publish", publish)
    oid = uuid4()
    for flipped in (True, False):

        async def mark(_db, _oid, flipped=flipped):
            return flipped

        monkeypatch.setattr(payments_service.repo, "mark_order_paid", mark)
        payment = SimpleNamespace(status="pending")
        await payments_service._mark_paid(_Db(), payment, oid, "pay_1")
        assert payment.status == "paid"
    assert calls == [oid]  # the second order was already paid: no second "New order received"


# ---------- integration (needs TEST_DATABASE_URL with migration 0009) ----------
@pytest.fixture
def firebase_phone(monkeypatch):
    phone = {"value": PARTNER_PHONE}
    monkeypatch.setattr(
        "app.modules.auth.service.verify_firebase_id_token", lambda _t: {"phone_number": phone["value"]}
    )
    return phone


async def _kinds(user_id) -> list[str]:
    async with engine.connect() as conn:
        rows = await conn.execute(
            text("SELECT notification_type FROM notifications WHERE user_id = :u ORDER BY created_at, id"),
            {"u": user_id},
        )
        return list(rows.scalars())


async def _owner_id(rid: str):
    async with engine.connect() as conn:
        return await conn.scalar(text("SELECT owner_id FROM restaurants WHERE id = :r"), {"r": rid})


@pytest.mark.usefixtures("db_clean")
async def test_partner_register_and_login_over_http(client, firebase_phone, email_codes):
    from tests.test_restaurants import _owner_headers

    url = "/api/v1/auth/firebase/"
    r = await client.post(url, json={"id_token": "t", "role": "restaurant_owner"})
    assert r.status_code == 404 and r.json()["error"]["code"] == "not_found"
    assert "Garuda Partner" in r.json()["error"]["message"]

    signup = {"id_token": "t", "role": "restaurant_owner", "full_name": "Meena", "gender": "female"}
    assert (await client.post(url, json=signup)).status_code == 400  # no verified email
    await client.post("/api/v1/auth/email/code/", json={"email": "meena@x.in"})
    signup |= {"email": "meena@x.in", "password": "longpassword", "email_code": email_codes["meena@x.in"]}
    r = await client.post(url, json=signup)
    assert r.status_code == 200, r.text
    data = r.json()["data"]
    assert (data["user"]["role"], data["user"]["email"], data["user"]["gender"]) == (
        "restaurant_owner",
        "meena@x.in",
        "female",
    )
    headers = {"Authorization": f"Bearer {data['access']}"}
    items = (await client.get("/api/v1/notifications/", headers=headers)).json()["data"]
    assert [(n["notification_type"], n["title"]) for n in items] == [("welcome", "Welcome to Garuda Partner")]
    # An owner who signed up by phone can set up a restaurant like any other.
    from tests.test_restaurants import BODY

    assert (await client.post("/api/v1/restaurants/", json=BODY, headers=headers)).status_code == 201

    again = await client.post(url, json={"id_token": "t", "role": "restaurant_owner"})
    assert again.status_code == 200 and again.json()["data"]["user"]["id"] == data["user"]["id"]
    assert (await client.post(url, json={"id_token": "t"})).status_code == 403  # customer app
    r = await client.post(url, json={"id_token": "t", "role": "delivery_partner"})
    assert r.status_code == 403 and "different Garuda account" in r.json()["error"]["message"]

    # An email + password owner (#3) can also use OTP with the same stored number.
    await _owner_headers(client, 5)
    firebase_phone["value"] = "+919800000005"
    r = await client.post(url, json={"id_token": "t", "role": "restaurant_owner"})
    assert r.status_code == 200 and r.json()["data"]["user"]["email"] == "owner5@x.in"
    login = {"email": "owner5@x.in", "password": "longpassword", "role": "restaurant_owner"}
    r = await client.post("/api/v1/auth/login/", json=login)
    assert r.status_code == 403 and r.json()["error"]["code"] == "email_not_verified"
    r = await client.post("/api/v1/auth/login/", json={**login, "email_code": email_codes["owner5@x.in"]})
    assert r.status_code == 200 and r.json()["data"]["user"]["is_email_verified"]


@pytest.mark.usefixtures("db_clean")
async def test_earnings_endpoint(client, sent_otps):
    from tests.test_restaurants import _owner_headers
    from tests.test_tracking import _out_for_delivery

    oid, _customer, owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    async with engine.connect() as conn:
        rid = str(await conn.scalar(text("SELECT restaurant_id FROM orders WHERE id = :o"), {"o": oid}))
    url = f"/api/v1/restaurants/{rid}/earnings/"

    assert (await client.get(url)).status_code == 401
    assert (await client.get(url, headers=r1)).status_code == 403
    other = await _owner_headers(client, 6)
    assert (await client.get(url, headers=other)).status_code == 404  # not their restaurant
    missing = f"/api/v1/restaurants/{uuid4()}/earnings/"
    assert (await client.get(missing, headers=owner)).status_code == 404
    bad = await client.get(url, params={"period": "year"}, headers=owner)
    assert bad.status_code == 400 and "period" in bad.json()["error"]["details"]

    empty = (await client.get(url, headers=owner)).json()["data"]
    assert (empty["total"], empty["sales"], empty["commission"], empty["completed_orders"]) == (
        "0.00",
        "0.00",
        "0.00",
        0,
    )
    assert empty["change_percent"] is None and len(empty["daily"]) == 7

    await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    assert (await client.post(f"/api/v1/delivery/orders/{oid}/deliver/", headers=r1)).status_code == 200
    # Dosa 120 - 20 discount = 100 subtotal; default 15% commission = 15 + 18% GST on it 2.70
    # -> 82.30 payout (frozen by #24, migration 0011).
    for period in ("today", "week", "month"):
        e = (await client.get(url, params={"period": period}, headers=owner)).json()["data"]
        assert e["period"] == period
        assert (e["sales"], e["commission"], e["total"], e["completed_orders"]) == (
            "100.00",
            "17.70",
            "82.30",
            1,
        )
        assert (e["previous_total"], e["change_percent"]) == ("0.00", None)
    today = datetime.now(UTC).astimezone(IST).date()
    assert e["daily"][-1] == {"date": today.isoformat(), "amount": "82.30", "orders": 1}
    assert e["daily"][0] == {"date": (today - timedelta(days=6)).isoformat(), "amount": "0.00", "orders": 0}

    # A1's commission card counts Garuda's commission without its GST: 15.00 of the 17.70.
    # _out_for_delivery already made the admin; log in as them.
    login = {"email": "admin@x.in", "password": "longpassword", "role": "admin"}
    token = (await client.post("/api/v1/auth/login/", json=login)).json()["data"]["access"]
    admin = {"Authorization": f"Bearer {token}"}
    stats = (await client.get("/api/v1/dashboard/stats/", headers=admin)).json()
    assert Decimal(stats["data"]["revenue"]["total_commission"]) == Decimal("15.00")

    # Yesterday's delivery moves into previous_total for "today".
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE orders SET delivered_at = delivered_at - interval '1 day' WHERE id = :o"), {"o": oid}
        )
    e = (await client.get(url, headers=owner)).json()["data"]
    assert (e["total"], e["previous_total"], e["completed_orders"]) == ("0.00", "82.30", 0)
    assert e["change_percent"] == -100.0

    # An order placed before migration 0011 has no frozen payout: subtotal x the current rate.
    async with engine.begin() as conn:
        await conn.execute(
            text(
                "UPDATE orders SET commission_amount = NULL, commission_gst = NULL, restaurant_payout = NULL,"
                " rider_pay = NULL, bill = NULL WHERE id = :o"
            ),
            {"o": oid},
        )
    row = (await client.get(url.replace("earnings", "payouts"), headers=owner)).json()["data"][0]
    assert (row["sales"], row["commission"], row["payout"]) == ("100.00", "15.00", "85.00")
    assert (row["commission_gst"], row["restaurant_discount"]) == (None, "0.00")


@pytest.mark.usefixtures("db_clean")
async def test_owner_order_notifications(client, sent_otps):
    from tests.test_tracking import _out_for_delivery

    oid, customer, owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    async with engine.connect() as conn:
        rid = str(await conn.scalar(text("SELECT restaurant_id FROM orders WHERE id = :o"), {"o": oid}))
        number = await conn.scalar(text("SELECT order_number FROM orders WHERE id = :o"), {"o": oid})
    await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    await client.post(f"/api/v1/delivery/orders/{oid}/deliver/", headers=r1)

    items = (await client.get("/api/v1/notifications/", headers=owner)).json()["data"]
    assert [(n["notification_type"], n["title"]) for n in reversed(items)] == [
        ("order_received", "New order received"),
        ("rider_picked_up", "Rider on the way"),
        ("order_delivered", "Order delivered"),
    ]
    assert all(n["data"] == {"order_id": oid} for n in items)
    assert items[-1]["body"].startswith(f"Order #{number} · ₹")
    assert items[1]["body"].endswith(f"picked up order #{number}.")
    # The rider keeps their own delivery_completed.
    rider_items = (await client.get("/api/v1/notifications/", headers=r1)).json()["data"]
    assert rider_items[0]["notification_type"] == "delivery_completed"

    # Customer cancels a second COD order: placed, then cancelled.
    addr_id = (await client.get("/api/v1/auth/addresses/", headers=customer)).json()["data"][0]["id"]
    async with engine.connect() as conn:
        food = await conn.scalar(text("SELECT id FROM foods WHERE name = 'Masala Dosa'"))
    order = {"restaurant_id": rid, "address_id": addr_id, "payment_method": "cod",
             "items": [{"food_id": str(food), "quantity": 1}]}  # fmt: skip
    oid2 = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    r = await client.post(f"/api/v1/orders/{oid2}/cancel/", json={"reason": "Changed mind"}, headers=customer)
    assert r.status_code == 200, r.text
    latest = (await client.get("/api/v1/notifications/", headers=owner)).json()["data"][:2]
    assert [(n["notification_type"], n["data"]["order_id"]) for n in latest] == [
        ("order_cancelled", oid2),
        ("order_received", oid2),
    ]
    assert latest[0]["body"].endswith("was cancelled by the customer.")


@pytest.fixture
async def clean_webhook_events():
    # db_clean's TRUNCATE users ... CASCADE doesn't reach this table; test_payments counts its rows.
    yield
    async with engine.begin() as conn:
        await conn.execute(text("DELETE FROM payment_webhook_events"))


# ponytail: the Payment ORM mapping's ForeignKey("orders.id") can't resolve (orders has no ORM model),
# so flushing a Payment raises NoReferencedTableError; the same pre-existing bug fails 4 tests in
# test_payments.py. Strict: once that's fixed this must pass, or pytest reports XPASS as a failure.
@pytest.mark.xfail(raises=NoReferencedTableError, strict=True, reason="Payment model FK to unmapped orders")
@pytest.mark.usefixtures("db_clean", "clean_webhook_events")
async def test_online_order_notifies_the_owner_once_when_paid(client, sent_otps, monkeypatch):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_payments import _place_online_order

    rid, ids, _owner = await _open_restaurant_with_menu(client)
    owner_id = await _owner_id(rid)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    order = await _place_online_order(client, customer, rid, ids)
    assert await _kinds(owner_id) == []  # unpaid online: the restaurant can't see it yet

    # A customer cancelling an unpaid online order tells nobody either.
    other = await _place_online_order(client, customer, rid, ids)
    await client.post(f"/api/v1/orders/{other['id']}/cancel/", json={}, headers=customer)
    assert await _kinds(owner_id) == []

    async with engine.begin() as conn:
        for n in (1, 2):  # two attempts for one order: whichever is captured second is a no-op
            await conn.execute(
                text(
                    "INSERT INTO payments (order_id, provider, provider_order_id, amount, currency)"
                    " VALUES (:o, 'razorpay', :p, :a, 'INR')"
                ),
                {"o": order["id"], "p": f"order_fake{n}", "a": Decimal(order["total_amount"])},
            )
    monkeypatch.setattr(
        "app.modules.payments.service.razorpay_client.verify_webhook_signature", lambda **kw: True
    )
    monkeypatch.setattr(
        "app.modules.payments.service.razorpay_client.verify_payment_signature", lambda **kw: True
    )

    def captured(n: int) -> bytes:
        entity = {"id": f"pay_{n}", "order_id": f"order_fake{n}"}
        return json.dumps(
            {"event": "payment.captured", "created_at": n, "payload": {"payment": {"entity": entity}}}
        ).encode()

    sig = {"x-razorpay-signature": "mocked"}
    assert (
        await client.post("/api/v1/payments/webhook/", content=captured(1), headers=sig)
    ).status_code == 200
    assert await _kinds(owner_id) == ["order_received"]
    # The app's confirm (#68) after the webhook, a replay, and a second captured attempt: no more rows.
    confirm = {"razorpay_order_id": "order_fake1", "razorpay_payment_id": "pay_1", "razorpay_signature": "s"}
    r = await client.post(f"/api/v1/payments/{order['id']}/confirm/", json=confirm, headers=customer)
    assert r.status_code == 200, r.text
    await client.post("/api/v1/payments/webhook/", content=captured(1), headers=sig)
    await client.post("/api/v1/payments/webhook/", content=captured(2), headers=sig)
    assert await _kinds(owner_id) == ["order_received"]


@pytest.mark.usefixtures("db_clean")
async def test_owner_told_about_approval_and_documents(client, fake_storage):  # noqa: F811
    from tests.test_restaurants import BODY, _admin_headers, _owner_headers

    owner = await _owner_headers(client)
    admin = await _admin_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner)).json()["data"]["id"]
    owner2 = await _owner_headers(client, 2)
    rid2 = (await client.post("/api/v1/restaurants/", json=BODY, headers=owner2)).json()["data"]["id"]

    assert (await client.post(f"/api/v1/restaurants/{rid}/approve/", headers=admin)).status_code == 200
    r = await client.post(
        f"/api/v1/restaurants/{rid2}/reject/", json={"reason": "FSSAI mismatch"}, headers=admin
    )
    assert r.status_code == 200
    (n,) = (await client.get("/api/v1/notifications/", headers=owner)).json()["data"]
    assert (n["notification_type"], n["title"], n["data"]) == (
        "restaurant_approved",
        "Restaurant approved",
        {"restaurant_id": rid},
    )
    (n,) = (await client.get("/api/v1/notifications/", headers=owner2)).json()["data"]
    assert (n["notification_type"], n["title"], n["body"]) == (
        "restaurant_rejected",
        "Restaurant not approved",
        "Reason: FSSAI mismatch",
    )

    await _upload(client, owner, rid, PNG, document_type="pan_card", document_number="ABCDE1234F")
    base = f"/api/v1/restaurants/admin/{rid}/documents/"
    (doc,) = (await client.get(base, headers=admin)).json()["data"]
    url = f"{base}{doc['id']}/"
    d = (await client.post(f"{url}approve/", json={"updated_at": doc["updated_at"]}, headers=admin)).json()
    seen = {"updated_at": d["data"]["updated_at"], "reason": "Blurry"}
    assert (await client.post(f"{url}reject/", json=seen, headers=admin)).status_code == 200
    items = (await client.get("/api/v1/notifications/", headers=owner)).json()["data"]
    assert [(n["notification_type"], n["body"]) for n in items[:2]] == [
        ("document_rejected", "Your PAN card was rejected. Reason: Blurry"),
        ("document_approved", "Your PAN card was approved."),
    ]
    assert items[0]["data"] == {"restaurant_id": rid, "document_id": doc["id"]}
