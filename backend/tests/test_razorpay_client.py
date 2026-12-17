"""Pure-unit tests: signatures and create_order, no DB/network."""

from decimal import Decimal

import httpx
import pytest

from app.core.config import settings
from app.modules.payments import razorpay_client
from app.modules.payments.razorpay_client import UpstreamError


@pytest.fixture
def keys(monkeypatch):
    from pydantic import SecretStr

    monkeypatch.setattr(settings, "razorpay_key_id", "rzp_test_key")
    monkeypatch.setattr(settings, "razorpay_key_secret", SecretStr("test_secret"))
    monkeypatch.setattr(settings, "razorpay_webhook_secret", SecretStr("webhook_secret"))


def test_verify_payment_signature_accepts_a_correct_one(keys):
    import hmac
    from hashlib import sha256

    payload = b"order_123|pay_456"
    sig = hmac.new(b"test_secret", payload, sha256).hexdigest()
    assert razorpay_client.verify_payment_signature(
        razorpay_order_id="order_123", razorpay_payment_id="pay_456", razorpay_signature=sig
    )


def test_verify_payment_signature_rejects_a_wrong_one(keys):
    assert not razorpay_client.verify_payment_signature(
        razorpay_order_id="order_123", razorpay_payment_id="pay_456", razorpay_signature="bad"
    )


def test_verify_payment_signature_fails_closed_without_keys(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_secret", None)
    assert not razorpay_client.verify_payment_signature(
        razorpay_order_id="o", razorpay_payment_id="p", razorpay_signature="whatever"
    )


def test_verify_webhook_signature_accepts_a_correct_one(keys):
    import hmac
    from hashlib import sha256

    raw = b'{"event": "payment.captured"}'
    sig = hmac.new(b"webhook_secret", raw, sha256).hexdigest()
    assert razorpay_client.verify_webhook_signature(raw_body=raw, signature=sig)


def test_verify_webhook_signature_rejects_a_wrong_one(keys):
    assert not razorpay_client.verify_webhook_signature(raw_body=b"{}", signature="bad")


def test_verify_webhook_signature_fails_closed_without_keys(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_webhook_secret", None)
    assert not razorpay_client.verify_webhook_signature(raw_body=b"{}", signature="whatever")


class _FakeResponse:
    def __init__(self, status_code: int, payload: dict):
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self) -> dict:
        return self._payload


class _FakeAsyncClient:
    def __init__(self, status_code: int = 200, payload: dict | None = None, raise_error: bool = False):
        self._status_code = status_code
        self._payload = payload or {"id": "order_fake123"}
        self._raise_error = raise_error

    async def __aenter__(self):
        return self

    async def __aexit__(self, *exc):
        return False

    async def post(self, *args, **kwargs):
        if self._raise_error:
            raise httpx.ConnectError("boom")
        return _FakeResponse(self._status_code, self._payload)


async def test_create_order_converts_rupees_to_paise(keys, monkeypatch):
    captured = {}

    class _CapturingClient(_FakeAsyncClient):
        async def post(self, url, json, auth):
            captured["json"] = json
            captured["auth"] = auth
            return _FakeResponse(200, {"id": "order_abc"})

    monkeypatch.setattr(httpx, "AsyncClient", lambda timeout: _CapturingClient())
    result = await razorpay_client.create_order(amount=Decimal("123.45"), receipt="GRD-1")
    assert result == {"id": "order_abc"}
    assert captured["json"] == {"amount": 12345, "currency": "INR", "receipt": "GRD-1"}
    assert captured["auth"] == ("rzp_test_key", "test_secret")


async def test_create_order_raises_upstream_error_on_bad_status(keys, monkeypatch):
    monkeypatch.setattr(httpx, "AsyncClient", lambda timeout: _FakeAsyncClient(status_code=400))
    with pytest.raises(UpstreamError):
        await razorpay_client.create_order(amount=Decimal("10.00"), receipt="GRD-1")


async def test_create_order_raises_upstream_error_on_network_failure(keys, monkeypatch):
    monkeypatch.setattr(httpx, "AsyncClient", lambda timeout: _FakeAsyncClient(raise_error=True))
    with pytest.raises(UpstreamError):
        await razorpay_client.create_order(amount=Decimal("10.00"), receipt="GRD-1")


async def test_create_order_requires_configured_keys(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_id", None)
    with pytest.raises(UpstreamError):
        await razorpay_client.create_order(amount=Decimal("10.00"), receipt="GRD-1")
