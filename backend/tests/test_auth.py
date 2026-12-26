"""Integration tests: need TEST_DATABASE_URL (migrated) + Redis. Skipped otherwise."""

import pytest

pytestmark = pytest.mark.usefixtures("db_clean")

PHONE = "+919876543210"


async def _customer_login(client, sent_otps, phone=PHONE):
    r = await client.post("/api/v1/auth/otp/request/", json={"phone_number": phone})
    assert r.status_code == 200, r.text
    r = await client.post(
        "/api/v1/auth/otp/verify/", json={"phone_number": phone, "otp": sent_otps[phone], "full_name": "Asha"}
    )
    assert r.status_code == 200, r.text
    return r.json()["data"]


async def test_otp_login_creates_customer(client, sent_otps):
    r = await client.post("/api/v1/auth/otp/request/", json={"phone_number": PHONE})
    assert r.json()["data"] == {"is_new_user": True}

    bad = await client.post("/api/v1/auth/otp/verify/", json={"phone_number": PHONE, "otp": "000000"})
    if sent_otps[PHONE] != "000000":
        assert bad.status_code == 400 and "otp" in bad.json()["error"]["details"]

    data = (
        await client.post(
            "/api/v1/auth/otp/verify/",
            json={"phone_number": PHONE, "otp": sent_otps[PHONE], "full_name": "Asha"},
        )
    ).json()["data"]
    assert data["user"]["role"] == "customer" and data["user"]["is_phone_verified"]

    me = await client.get("/api/v1/auth/me/", headers={"Authorization": f"Bearer {data['access']}"})
    assert me.json()["data"]["full_name"] == "Asha"

    # OTP is single-use.
    again = await client.post(
        "/api/v1/auth/otp/verify/", json={"phone_number": PHONE, "otp": sent_otps[PHONE]}
    )
    assert again.status_code == 400


async def test_otp_request_is_rate_limited(client, sent_otps):
    for _ in range(3):
        assert (
            await client.post("/api/v1/auth/otp/request/", json={"phone_number": PHONE})
        ).status_code == 200
    r = await client.post("/api/v1/auth/otp/request/", json={"phone_number": PHONE})
    assert r.status_code == 429 and r.json()["error"]["code"] == "throttled"
    assert "retry-after" in r.headers


async def test_register_login_and_duplicate(client, email_codes):
    body = {
        "email": "owner@x.in",
        "phone_number": "+919800000001",
        "full_name": "Ravi",
        "password": "longpassword",
        "role": "restaurant_owner",
    }
    r = await client.post("/api/v1/auth/register/", json=body)
    assert r.status_code == 201 and r.json()["data"]["user"]["role"] == "restaurant_owner"

    dup = await client.post("/api/v1/auth/register/", json=body)
    assert dup.status_code == 400
    assert set(dup.json()["error"]["details"]) == {"email", "phone_number"}

    # citext: email is case-insensitive. An owner's first sign-in verifies the address.
    creds = {"email": "OWNER@x.in", "password": "longpassword"}
    r = await client.post("/api/v1/auth/login/", json=creds)
    assert r.status_code == 403 and r.json()["error"]["code"] == "email_not_verified"
    creds["email_code"] = email_codes["owner@x.in"]
    assert (await client.post("/api/v1/auth/login/", json=creds)).status_code == 200
    wrong = await client.post("/api/v1/auth/login/", json={"email": "owner@x.in", "password": "nope"})
    assert wrong.status_code == 401

    # An app that names its role: the right role signs in, another role gets 403 and no tokens.
    login = {"email": "owner@x.in", "password": "longpassword"}
    ok_role = await client.post("/api/v1/auth/login/", json={**login, "role": "restaurant_owner"})
    assert ok_role.status_code == 200
    refused = await client.post("/api/v1/auth/login/", json={**login, "role": "admin"})
    assert refused.status_code == 403 and refused.json()["error"]["code"] == "permission_denied"
    assert "access" not in refused.text
    # Wrong password is still 401 even with a role, so the role check leaks nothing.
    bad = await client.post("/api/v1/auth/login/", json={**login, "password": "nope", "role": "admin"})
    assert bad.status_code == 401

    admin = await client.post("/api/v1/auth/register/", json={**body, "role": "admin"})
    assert admin.status_code == 400  # admins can't self-register


async def test_refresh_rotation_and_reuse_detection(client, sent_otps):
    first = (await _customer_login(client, sent_otps))["refresh"]

    r = await client.post("/api/v1/auth/token/refresh/", json={"refresh": first})
    assert r.status_code == 200
    second = r.json()["data"]["refresh"]

    # Replaying the old token revokes the whole session family, including `second`.
    assert (await client.post("/api/v1/auth/token/refresh/", json={"refresh": first})).status_code == 401
    assert (await client.post("/api/v1/auth/token/refresh/", json={"refresh": second})).status_code == 401


async def test_logout_revokes_refresh(client, sent_otps):
    data = await _customer_login(client, sent_otps)
    auth = {"Authorization": f"Bearer {data['access']}"}
    assert (
        await client.post("/api/v1/auth/logout/", json={"refresh": data["refresh"]}, headers=auth)
    ).status_code == 200
    assert (
        await client.post("/api/v1/auth/token/refresh/", json={"refresh": data["refresh"]})
    ).status_code == 401


async def test_addresses_default_and_ownership(client, sent_otps):
    a = await _customer_login(client, sent_otps)
    b = await _customer_login(client, sent_otps, phone="+919811111111")
    ha = {"Authorization": f"Bearer {a['access']}"}
    hb = {"Authorization": f"Bearer {b['access']}"}
    # latitude/longitude 0,0 is what the app sends today (no map picker).
    addr = {"address_line1": "1 MG Road", "city": "Bengaluru", "state": "KA", "pincode": "560001"}
    addr |= {"latitude": 0, "longitude": 0}

    first = (await client.post("/api/v1/auth/addresses/", json=addr, headers=ha)).json()["data"]
    assert first["is_default"]  # first address becomes default
    assert first["latitude"] is None and first["longitude"] is None  # 0,0 stored as "no location" (N19)
    second = (await client.post("/api/v1/auth/addresses/", json=addr, headers=ha)).json()["data"]
    r = await client.patch(f"/api/v1/auth/addresses/{second['id']}/", json={"is_default": True}, headers=ha)
    assert r.json()["data"]["is_default"]
    rows = (await client.get("/api/v1/auth/addresses/", headers=ha)).json()["data"]
    assert [x["is_default"] for x in rows].count(True) == 1

    # Another customer can't see or delete it.
    assert (await client.delete(f"/api/v1/auth/addresses/{first['id']}/", headers=hb)).status_code == 404


async def test_change_phone_needs_otp_to_the_new_number(client, sent_otps):
    data = await _customer_login(client, sent_otps)
    h = {"Authorization": f"Bearer {data['access']}"}
    new = "+919811111111"

    # Name alone still changes without an OTP.
    r = await client.patch("/api/v1/auth/me/", json={"full_name": "Priya R"}, headers=h)
    assert r.status_code == 200 and r.json()["data"]["full_name"] == "Priya R"

    no_otp = await client.patch("/api/v1/auth/me/", json={"phone_number": new}, headers=h)
    assert no_otp.status_code == 400 and "otp" in no_otp.json()["error"]["details"]

    await client.post("/api/v1/auth/otp/request/", json={"phone_number": new})
    wrong = await client.patch("/api/v1/auth/me/", json={"phone_number": new, "otp": "000000"}, headers=h)
    assert wrong.status_code == 400 and wrong.json()["error"]["message"] == "Invalid OTP."

    r = await client.patch("/api/v1/auth/me/", json={"phone_number": new, "otp": sent_otps[new]}, headers=h)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["phone_number"] == new
    # The code is used up: replaying it fails.
    replay = await client.patch(
        "/api/v1/auth/me/", json={"phone_number": PHONE, "otp": sent_otps[new]}, headers=h
    )
    assert replay.status_code == 400


async def test_change_phone_to_a_number_in_use(client, sent_otps):
    a = await _customer_login(client, sent_otps)
    await _customer_login(client, sent_otps, phone="+919811111111")
    h = {"Authorization": f"Bearer {a['access']}"}
    await client.post("/api/v1/auth/otp/request/", json={"phone_number": "+919811111111"})
    r = await client.patch(
        "/api/v1/auth/me/",
        json={"phone_number": "+919811111111", "otp": "123456"},
        headers=h,
    )
    assert r.status_code == 400 and "phone_number" in r.json()["error"]["details"]
