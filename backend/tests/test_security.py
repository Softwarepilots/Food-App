"""Unit tests: no database or Redis needed."""

from datetime import UTC, datetime, timedelta
from uuid import uuid4

import jwt
import pytest

from app.core.config import settings
from app.core.exceptions import NotAuthenticated, TokenExpired
from app.core.security import (
    create_access_token,
    decode_access_token,
    hash_otp,
    hash_password,
    otp_matches,
    verify_password,
)


def test_password_roundtrip():
    h = hash_password("s3cret-pass")
    assert h.startswith("$argon2id$")
    assert verify_password("s3cret-pass", h)
    assert not verify_password("wrong", h)
    assert not verify_password("dummy-password-for-timing", None)  # missing user never matches


def test_otp_hash_is_bound_to_phone():
    h = hash_otp("+919876543210", "123456")
    assert otp_matches("+919876543210", "123456", h)
    assert not otp_matches("+919876543210", "654321", h)
    assert not otp_matches("+919999999999", "123456", h)


def test_access_token_roundtrip_and_rejections():
    uid = uuid4()
    claims = decode_access_token(create_access_token(uid, "customer"))
    assert claims["sub"] == str(uid) and claims["role"] == "customer"

    secret = settings.jwt_secret.get_secret_value()
    expired = jwt.encode(
        {"sub": str(uid), "type": "access", "exp": datetime.now(UTC) - timedelta(seconds=1)}, secret, "HS256"
    )
    with pytest.raises(TokenExpired):
        decode_access_token(expired)

    wrong_type = jwt.encode(
        {"sub": str(uid), "type": "refresh", "exp": datetime.now(UTC) + timedelta(minutes=5)}, secret, "HS256"
    )
    with pytest.raises(NotAuthenticated):
        decode_access_token(wrong_type)

    with pytest.raises(NotAuthenticated):
        decode_access_token(
            jwt.encode(
                {"sub": "x", "type": "access", "exp": 9999999999},
                "another-secret-that-is-long-enough-123",
                "HS256",
            )
        )


async def test_validation_error_envelope(client):
    r = await client.post("/api/v1/auth/otp/request/", json={"phone_number": "abc"})
    assert r.status_code == 400
    body = r.json()
    assert body["success"] is False
    assert body["error"]["code"] == "validation_error"
    assert "phone_number" in body["error"]["details"]


async def test_protected_route_needs_token(client):
    r = await client.get("/api/v1/auth/me/")
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "not_authenticated"
    assert r.headers["x-content-type-options"] == "nosniff"
    assert "x-request-id" in r.headers


def test_login_role_is_optional_and_never_customer():
    from pydantic import ValidationError

    from app.modules.auth.schemas import LoginIn

    assert LoginIn(email="a@x.in", password="p").role is None
    assert LoginIn(email="a@x.in", password="p", role="admin").role == "admin"
    with pytest.raises(ValidationError):
        LoginIn(email="a@x.in", password="p", role="customer")


def test_me_update_otp_must_be_six_digits():
    from pydantic import ValidationError

    from app.modules.auth.schemas import MeUpdateIn

    assert MeUpdateIn(phone_number="+919811111111", otp="123456").otp == "123456"
    assert MeUpdateIn(full_name="Priya").otp is None
    with pytest.raises(ValidationError):
        MeUpdateIn(phone_number="+919811111111", otp="12ab")


def test_address_zero_zero_is_stored_as_no_location():
    from app.modules.users.schemas import AddressIn

    base = {"address_line1": "12 Beach Rd", "city": "Karaikal", "state": "Puducherry", "pincode": "609602"}
    placeholder = AddressIn(**base, latitude=0, longitude=0)
    assert placeholder.latitude is None and placeholder.longitude is None
    # A real point (even on the equator or the prime meridian alone) is kept.
    real = AddressIn(**base, latitude="10.9254", longitude=0)
    assert str(real.latitude) == "10.9254" and real.longitude == 0
