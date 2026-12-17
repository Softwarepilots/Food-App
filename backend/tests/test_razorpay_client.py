"""Unit tests: no database or Redis needed."""

import hashlib
import hmac
from decimal import Decimal

import httpx
import pytest
from pydantic import SecretStr

from app.core.config import settings
from app.core.exceptions import UpstreamError
from app.modules.payments.razorpay_client import (
    create_order,
    verify_payment_signature,
    verify_webhook_signature,
)


def test_verify_payment_signature_accepts_a_correctly_signed_callback(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_secret", SecretStr("test-secret"))
    body = b"order_abc|pay_xyz"
    signature = hmac.new(b"test-secret", body, hashlib.sha256).hexdigest()
    assert verify_payment_signature(
        razorpay_order_id="order_abc", razorpay_payment_id="pay_xyz", razorpay_signature=signature
    )


def test_verify_payment_signature_rejects_a_tampered_signature(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_secret", SecretStr("test-secret"))
    assert not verify_payment_signature(
        razorpay_order_id="order_abc", razorpay_payment_id="pay_xyz", razorpay_signature="not-the-real-one"
    )


def test_verify_payment_signature_fails_closed_without_a_configured_secret(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_secret", None)
    assert not verify_payment_signature(
        razorpay_order_id="order_abc", razorpay_payment_id="pay_xyz", razorpay_signature="anything"
    )


def test_verify_webhook_signature_accepts_a_correctly_signed_body(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_webhook_secret", SecretStr("whsec"))
    raw_body = b'{"event": "payment.captured"}'
    signature = hmac.new(b"whsec", raw_body, hashlib.sha256).hexdigest()
    assert verify_webhook_signature(raw_body=raw_body, signature=signature)


def test_verify_webhook_signature_rejects_a_tampered_body(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_webhook_secret", SecretStr("whsec"))
    raw_body = b'{"event": "payment.captured"}'
    signature = hmac.new(b"whsec", raw_body, hashlib.sha256).hexdigest()
    assert not verify_webhook_signature(raw_body=b'{"event": "payment.failed"}', signature=signature)


class _FakeResponse:
    def __init__(self, status_code: int, payload: dict):
        self.status_code = status_code
        self._payload = payload

    def json(self):
        return self._payload


class _FakeAsyncClient:
    def __init__(self, response: _FakeResponse | None = None, error: Exception | None = None):
        self._response = response
        self._error = error

    async def __aenter__(self):
        return self

    async def __aexit__(self, *exc):
        return False

    async def post(self, *args, **kwargs):
        if self._error:
            raise self._error
        return self._response


def _configure_keys(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_id", "rzp_test_key")
    monkeypatch.setattr(settings, "razorpay_key_secret", SecretStr("test-secret"))


async def test_create_order_converts_rupees_to_paise(monkeypatch):
    _configure_keys(monkeypatch)
    captured = {}

    class _CapturingClient(_FakeAsyncClient):
        async def post(self, *args, **kwargs):
            captured.update(kwargs)
            return _FakeResponse(200, {"id": "order_abc", "amount": 19999, "currency": "INR"})

    monkeypatch.setattr(
        "app.modules.payments.razorpay_client.httpx.AsyncClient", lambda **kw: _CapturingClient()
    )
    result = await create_order(amount=Decimal("199.99"), receipt="GRD-1001")
    assert result["id"] == "order_abc"
    assert captured["json"]["amount"] == 19999
    assert captured["json"]["currency"] == "INR"


async def test_create_order_raises_upstream_error_on_a_bad_status(monkeypatch):
    _configure_keys(monkeypatch)
    monkeypatch.setattr(
        "app.modules.payments.razorpay_client.httpx.AsyncClient",
        lambda **kw: _FakeAsyncClient(_FakeResponse(401, {"error": {"description": "bad key"}})),
    )
    with pytest.raises(UpstreamError):
        await create_order(amount=Decimal("100.00"), receipt="GRD-1002")


async def test_create_order_raises_upstream_error_on_a_network_failure(monkeypatch):
    _configure_keys(monkeypatch)
    monkeypatch.setattr(
        "app.modules.payments.razorpay_client.httpx.AsyncClient",
        lambda **kw: _FakeAsyncClient(error=httpx.ConnectTimeout("timed out")),
    )
    with pytest.raises(UpstreamError):
        await create_order(amount=Decimal("100.00"), receipt="GRD-1003")


async def test_create_order_requires_configured_keys(monkeypatch):
    monkeypatch.setattr(settings, "razorpay_key_id", None)
    monkeypatch.setattr(settings, "razorpay_key_secret", None)
    with pytest.raises(RuntimeError):
        await create_order(amount=Decimal("100.00"), receipt="GRD-1004")
