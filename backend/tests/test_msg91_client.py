"""Unit tests: no database or Redis needed."""

import pytest

from app.core.config import settings
from app.core.exceptions import NotAuthenticated
from app.modules.auth.msg91_client import _verified_mobile, verify_msg91_access_token


@pytest.mark.parametrize(
    "body",
    [
        {"type": "success", "message": "919876543210"},
        {"type": "success", "mobile": "919876543210"},
        {"type": "success", "identifier": "919876543210"},
        {"type": "success", "data": {"identifier": "919876543210"}},
        {"type": "success", "data": {"mobile": "919876543210"}},
    ],
)
def test_verified_mobile_accepts_known_field_locations(body):
    assert _verified_mobile(body) == "919876543210"


@pytest.mark.parametrize(
    "body",
    [
        {"type": "success", "message": "OTP verified successfully"},  # prose, not a number
        {"type": "success", "message": "123456"},  # not a plausible Indian mobile
        {"type": "success"},  # nothing usable anywhere
        {"type": "success", "data": {}},
    ],
)
def test_verified_mobile_rejects_unrecognised_shapes(body):
    assert _verified_mobile(body) is None


class _FakeResponse:
    def __init__(self, status_code: int, payload: dict):
        self.status_code = status_code
        self._payload = payload

    def json(self):
        return self._payload


class _FakeAsyncClient:
    def __init__(self, response: _FakeResponse):
        self._response = response

    async def __aenter__(self):
        return self

    async def __aexit__(self, *exc):
        return False

    async def post(self, *args, **kwargs):
        return self._response


async def test_verify_msg91_access_token_success(monkeypatch):
    monkeypatch.setattr(settings, "msg91_auth_key", "test-authkey")
    monkeypatch.setattr(
        "app.modules.auth.msg91_client.httpx.AsyncClient",
        lambda **kw: _FakeAsyncClient(_FakeResponse(200, {"type": "success", "message": "919876543210"})),
    )
    assert await verify_msg91_access_token("some-jwt") == "+919876543210"


async def test_verify_msg91_access_token_rejects_non_success_type(monkeypatch):
    monkeypatch.setattr(settings, "msg91_auth_key", "test-authkey")
    error_body = {"type": "error", "message": "Invalid access token"}
    monkeypatch.setattr(
        "app.modules.auth.msg91_client.httpx.AsyncClient",
        lambda **kw: _FakeAsyncClient(_FakeResponse(200, error_body)),
    )
    with pytest.raises(NotAuthenticated):
        await verify_msg91_access_token("some-jwt")


async def test_verify_msg91_access_token_requires_configured_authkey(monkeypatch):
    monkeypatch.setattr(settings, "msg91_auth_key", None)
    with pytest.raises(RuntimeError):
        await verify_msg91_access_token("some-jwt")
