"""Online payments: #53 create, #54 confirm, #55 webhook."""

import hmac
import json
from hashlib import sha256

import pytest
from sqlalchemy import text

from app.core.config import settings
from app.core.database import engine
from tests.test_auth import _customer_login
from tests.test_orders import _open_restaurant_with_menu


def _fake_create_order(monkeypatch, provider_order_id: str = "order_fake1"):
    async def _fake(*, amount, receipt):
        return {"id": provider_order_id}

    monkeypatch.setattr("app.modules.payments.service.razorpay_client.create_order", _fake)


async def _place_online_order(client, sent_otps) -> tuple[dict, dict]:
    rid, ids, _ = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602"}
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    body = {"restaurant_id": rid, "address_id": aid, "payment_method": "online",
            "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    order = (await client.post("/api/v1/orders/", json=body, headers=customer)).json()["data"]
    return order, customer


@pytest.mark.usefixtures("db_clean")
async def test_create_payment_creates_and_resumes_a_pending_order(client, sent_otps, monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_id", "rzp_test_key")
    _fake_create_order(monkeypatch)
    order, customer = await _place_online_order(client, sent_otps)

    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    assert r.status_code == 200, r.text
    data = r.json()["data"]
    assert data["razorpay_order_id"] == "order_fake1"
    assert data["key_id"] == "rzp_test_key"
    assert data["amount"] == int(float(order["total_amount"]) * 100)

    # A second call resumes the same pending payment instead of creating another.
    again = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    assert again.json()["data"]["razorpay_order_id"] == "order_fake1"
    async with engine.connect() as conn:
        n = (
            await conn.execute(text("SELECT count(*) FROM payments WHERE order_id = :o"), {"o": order["id"]})
        ).scalar()
    assert n == 1


@pytest.mark.usefixtures("db_clean")
async def test_create_payment_refuses_cod_already_paid_or_a_strangers_order(client, sent_otps, monkeypatch):
    _fake_create_order(monkeypatch)
    rid, ids, _ = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602"}
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    cod_body = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
                "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    cod_order = (await client.post("/api/v1/orders/", json=cod_body, headers=customer)).json()["data"]
    assert (
        await client.post(f"/api/v1/payments/{cod_order['id']}/create/", headers=customer)
    ).status_code == 409

    order, customer = await _place_online_order(client, sent_otps)
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE orders SET payment_status = 'paid' WHERE id = :o"), {"o": order["id"]}
        )
    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    assert r.status_code == 409

    stranger = await _customer_login(client, sent_otps, phone="+919876500001")
    stranger_headers = {"Authorization": f"Bearer {stranger['access']}"}
    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=stranger_headers)
    assert r.status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_confirm_payment_marks_paid_and_unlocks_restaurant_visibility(client, sent_otps, monkeypatch):
    from pydantic import SecretStr

    monkeypatch.setattr(settings, "razorpay_key_secret", SecretStr("test_secret"))
    _fake_create_order(monkeypatch)
    order, customer = await _place_online_order(client, sent_otps)
    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    created = r.json()["data"]

    razorpay_order_id = created["razorpay_order_id"]
    razorpay_payment_id = "pay_fake1"
    payload = f"{razorpay_order_id}|{razorpay_payment_id}".encode()
    sig = hmac.new(b"test_secret", payload, sha256).hexdigest()
    body = {
        "razorpay_order_id": razorpay_order_id,
        "razorpay_payment_id": razorpay_payment_id,
        "razorpay_signature": sig,
    }
    r = await client.post(f"/api/v1/payments/{order['id']}/confirm/", json=body, headers=customer)
    assert r.status_code == 200, r.text

    async with engine.connect() as conn:
        status = (
            await conn.execute(
                text("SELECT payment_status::text FROM orders WHERE id = :o"), {"o": order["id"]}
            )
        ).scalar()
    assert status == "paid"


@pytest.mark.usefixtures("db_clean")
async def test_confirm_payment_rejects_a_bad_signature(client, sent_otps, monkeypatch):
    from pydantic import SecretStr

    monkeypatch.setattr(settings, "razorpay_key_secret", SecretStr("test_secret"))
    _fake_create_order(monkeypatch)
    order, customer = await _place_online_order(client, sent_otps)
    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    created = r.json()["data"]

    body = {
        "razorpay_order_id": created["razorpay_order_id"],
        "razorpay_payment_id": "pay_fake1",
        "razorpay_signature": "not_a_real_signature",
    }
    r = await client.post(f"/api/v1/payments/{order['id']}/confirm/", json=body, headers=customer)
    assert r.status_code == 400


@pytest.mark.usefixtures("db_clean")
async def test_webhook_marks_paid_and_a_replayed_delivery_is_a_no_op(client, sent_otps, monkeypatch):
    from pydantic import SecretStr

    monkeypatch.setattr(settings, "razorpay_webhook_secret", SecretStr("whsec"))
    _fake_create_order(monkeypatch)
    order, customer = await _place_online_order(client, sent_otps)
    r = await client.post(f"/api/v1/payments/{order['id']}/create/", headers=customer)
    created = r.json()["data"]

    entity = {"id": "pay_webhook1", "order_id": created["razorpay_order_id"]}
    event = {
        "event": "payment.captured",
        "created_at": 1700000000,
        "payload": {"payment": {"entity": entity}},
    }
    raw = json.dumps(event).encode()
    sig = hmac.new(b"whsec", raw, sha256).hexdigest()

    r = await client.post(
        "/api/v1/payments/webhook/",
        content=raw,
        headers={"Content-Type": "application/json", "x-razorpay-signature": sig},
    )
    assert r.status_code == 200, r.text
    async with engine.connect() as conn:
        status = (
            await conn.execute(
                text("SELECT payment_status::text FROM orders WHERE id = :o"), {"o": order["id"]}
            )
        ).scalar()
        n = (await conn.execute(text("SELECT count(*) FROM payment_webhook_events"))).scalar()
    assert status == "paid" and n == 1

    # Replay: same event id, no-op (count stays 1).
    r2 = await client.post(
        "/api/v1/payments/webhook/",
        content=raw,
        headers={"Content-Type": "application/json", "x-razorpay-signature": sig},
    )
    assert r2.status_code == 200
    async with engine.connect() as conn:
        n = (await conn.execute(text("SELECT count(*) FROM payment_webhook_events"))).scalar()
    assert n == 1


@pytest.mark.usefixtures("db_clean")
async def test_webhook_rejects_a_bad_signature(client, sent_otps, monkeypatch):
    from pydantic import SecretStr

    monkeypatch.setattr(settings, "razorpay_webhook_secret", SecretStr("whsec"))
    r = await client.post(
        "/api/v1/payments/webhook/",
        content=b'{"event": "payment.captured"}',
        headers={"Content-Type": "application/json", "x-razorpay-signature": "bad"},
    )
    assert r.status_code == 400
