"""#67-69: online payments (Razorpay)."""

import json

import pytest
from sqlalchemy import text

from app.core.database import engine
from tests.test_orders import _open_restaurant_with_menu


async def _place_online_order(client, customer, rid, ids) -> dict:
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602"}
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {
        "restaurant_id": rid,
        "address_id": aid,
        "payment_method": "online",
        "items": [{"food_id": str(ids["dosa"]), "quantity": 1}],
    }
    r = await client.post("/api/v1/orders/", json=body, headers=customer)
    assert r.status_code == 201, r.text
    return r.json()["data"]


def _fake_create_order(monkeypatch, order_id: str = "order_fake123"):
    calls = []

    async def fake(*, amount, receipt):
        calls.append((amount, receipt))
        return {"id": order_id, "amount": int(amount * 100), "currency": "INR"}

    monkeypatch.setattr("app.modules.payments.service.razorpay_client.create_order", fake)
    return calls


@pytest.mark.usefixtures("db_clean")
async def test_create_payment_starts_a_razorpay_order_and_reuses_it_on_retry(client, sent_otps, monkeypatch):
    from tests.test_auth import _customer_login

    rid, ids, _ = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    order = await _place_online_order(client, customer, rid, ids)
    calls = _fake_create_order(monkeypatch)

    r1 = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    assert r1.status_code == 200, r1.text
    data = r1.json()["data"]
    assert data["razorpay_order_id"] == "order_fake123"
    assert data["amount"] == int(round(float(order["total_amount"]) * 100))
    assert data["order_id"] == order["id"]

    # A second call (app resumed/retried) resumes the same pending attempt, not a new one.
    r2 = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    assert r2.json()["data"]["razorpay_order_id"] == "order_fake123"
    assert len(calls) == 1


@pytest.mark.usefixtures("db_clean")
async def test_create_payment_refuses_a_cod_or_already_paid_order(client, sent_otps, monkeypatch):
    from tests.test_auth import _customer_login

    rid, ids, _ = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602"}
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    cod = await client.post(
        "/api/v1/orders/",
        json={
            "restaurant_id": rid,
            "address_id": aid,
            "payment_method": "cod",
            "items": [{"food_id": str(ids["dosa"]), "quantity": 1}],
        },  # fmt: skip
        headers=customer,
    )
    cod_id = cod.json()["data"]["id"]
    assert (await client.post(f"/api/v1/payments/{cod_id}/create/", headers=customer)).status_code == 409

    # Another customer's order id looks like it doesn't exist.
    order = await _place_online_order(client, customer, rid, ids)
    stranger = await _customer_login(client, sent_otps, phone="+919876500001")
    stranger_headers = {"Authorization": f"Bearer {stranger['access']}"}
    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=stranger_headers)
    assert r.status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_confirm_payment_marks_the_order_paid_and_unlocks_it_for_the_restaurant(
    client, sent_otps, monkeypatch
):
    from tests.test_auth import _customer_login

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    order = await _place_online_order(client, customer, rid, ids)
    _fake_create_order(monkeypatch)
    await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)

    monkeypatch.setattr(
        "app.modules.payments.service.razorpay_client.verify_payment_signature", lambda **kw: True
    )
    confirm = await client.post(
        f"/api/v1/payments/{order['id']}/confirm/",
        json={
            "razorpay_order_id": "order_fake123",
            "razorpay_payment_id": "pay_fake456",
            "razorpay_signature": "whatever-the-fake-verifier-accepts",
        },
        headers=customer,
    )
    assert confirm.status_code == 200, confirm.text

    detail = await client.get(f"/api/v1/orders/{order['id']}/", headers=customer)
    assert detail.json()["data"]["payment_status"] == "paid"
    queue = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    assert [o["id"] for o in queue.json()["data"]] == [order["id"]]


@pytest.mark.usefixtures("db_clean")
async def test_confirm_payment_rejects_a_bad_signature(client, sent_otps, monkeypatch):
    from tests.test_auth import _customer_login

    rid, ids, _ = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    order = await _place_online_order(client, customer, rid, ids)
    _fake_create_order(monkeypatch)
    await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)

    monkeypatch.setattr(
        "app.modules.payments.service.razorpay_client.verify_payment_signature", lambda **kw: False
    )
    r = await client.post(
        f"/api/v1/payments/{order['id']}/confirm/",
        json={
            "razorpay_order_id": "order_fake123",
            "razorpay_payment_id": "pay_fake456",
            "razorpay_signature": "forged",
        },
        headers=customer,
    )
    assert r.status_code == 400


@pytest.mark.usefixtures("db_clean")
async def test_webhook_marks_paid_and_a_replayed_delivery_is_a_no_op(client, sent_otps, monkeypatch):
    from tests.test_auth import _customer_login

    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    order = await _place_online_order(client, customer, rid, ids)
    _fake_create_order(monkeypatch)
    await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)

    monkeypatch.setattr(
        "app.modules.payments.service.razorpay_client.verify_webhook_signature", lambda **kw: True
    )
    raw = json.dumps(
        {
            "event": "payment.captured",
            "created_at": 1700000000,
            "payload": {"payment": {"entity": {"id": "pay_webhook789", "order_id": "order_fake123"}}},
        }
    ).encode()
    headers = {"x-razorpay-signature": "irrelevant-since-verify-is-mocked"}

    r1 = await client.post("/api/v1/payments/webhook/", content=raw, headers=headers)
    assert r1.status_code == 200
    detail = await client.get(f"/api/v1/orders/{order['id']}/", headers=customer)
    assert detail.json()["data"]["payment_status"] == "paid"
    queue = await client.get("/api/v1/orders/restaurant-orders/", headers=owner)
    assert [o["id"] for o in queue.json()["data"]] == [order["id"]]

    # Razorpay retries a delivery on anything but a clean 2xx; replaying the same event must
    # not double-process (payment_webhook_events' unique index is what catches this).
    r2 = await client.post("/api/v1/payments/webhook/", content=raw, headers=headers)
    assert r2.status_code == 200
    async with engine.connect() as conn:
        n = (await conn.execute(text("SELECT count(*) FROM payment_webhook_events"))).scalar()
    assert n == 1


@pytest.mark.usefixtures("db_clean")
async def test_webhook_rejects_a_bad_signature(client, monkeypatch):
    monkeypatch.setattr(
        "app.modules.payments.service.razorpay_client.verify_webhook_signature", lambda **kw: False
    )
    r = await client.post("/api/v1/payments/webhook/", content=b'{"event": "payment.captured"}', headers={})
    assert r.status_code == 400
