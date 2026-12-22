"""Forgot password for partner/admin accounts: #77 (email a code) and #78 (reset with it)."""

import pytest
from pydantic import ValidationError

from app.modules.auth.schemas import ResetPasswordIn

OWNER = {
    "email": "owner@x.in",
    "phone_number": "+919800000001",
    "full_name": "Ravi",
    "password": "oldpassword",
    "role": "restaurant_owner",
}
FORGOT = "/api/v1/auth/password/forgot/"
RESET = "/api/v1/auth/password/reset/"


@pytest.fixture
def sent_codes(monkeypatch):
    codes: dict[str, str] = {}

    async def fake_send(to: str, code: str) -> bool:
        codes[to] = code
        return True

    monkeypatch.setattr("app.modules.auth.service.send_password_reset_email", fake_send)
    return codes


def test_reset_schema_rules():
    ok = ResetPasswordIn(email="a@b.in", code=" 123456 ", new_password="x" * 8)
    assert ok.code == "123456"
    for bad in (
        {"code": "12345"},
        {"code": "12345a"},
        {"new_password": "short"},
        {"new_password": "x" * 129},
        {"email": "not-an-email"},
    ):
        with pytest.raises(ValidationError):
            ResetPasswordIn(**{"email": "a@b.in", "code": "123456", "new_password": "x" * 8, **bad})


@pytest.mark.usefixtures("db_clean")
async def test_forgot_and_reset_password(client, sent_codes):
    reg = (await client.post("/api/v1/auth/register/", json=OWNER)).json()["data"]
    old_refresh = reg["refresh"]

    # Unknown email and the wrong app's role answer exactly like a real request, and send nothing.
    for body in ({"email": "nobody@x.in"}, {"email": OWNER["email"], "role": "admin"}):
        r = await client.post(FORGOT, json=body)
        assert (r.status_code, r.json()["data"]) == (200, None)
    assert sent_codes == {}

    asked = await client.post(FORGOT, json={"email": "Owner@X.in", "role": "restaurant_owner"})
    assert asked.status_code == 200
    code = sent_codes["owner@x.in"]
    assert len(code) == 6 and code.isdigit()

    reset = {"email": OWNER["email"], "new_password": "newpassword1", "role": "restaurant_owner"}
    wrong = "000000" if code != "000000" else "111111"
    bad = await client.post(RESET, json={**reset, "code": wrong})
    assert bad.status_code == 400 and "code" in bad.json()["error"]["details"]
    short = await client.post(RESET, json={**reset, "code": code, "new_password": "short"})
    assert short.status_code == 400 and "new_password" in short.json()["error"]["details"]

    assert (await client.post(RESET, json={**reset, "code": code})).status_code == 200

    # New password works, the old one doesn't, old sessions are signed out, and the code is single-use.
    login = {"email": OWNER["email"], "role": "restaurant_owner"}
    url = "/api/v1/auth/login/"
    assert (await client.post(url, json={**login, "password": "newpassword1"})).status_code == 200
    assert (await client.post(url, json={**login, "password": "oldpassword"})).status_code == 401
    refresh = await client.post("/api/v1/auth/token/refresh/", json={"refresh": old_refresh})
    assert refresh.status_code == 401
    again = await client.post(RESET, json={**reset, "code": code, "new_password": "another-pass"})
    assert again.status_code == 400


@pytest.mark.usefixtures("db_clean")
async def test_reset_locks_after_too_many_wrong_codes(client, sent_codes):
    await client.post("/api/v1/auth/register/", json=OWNER)
    await client.post(FORGOT, json={"email": OWNER["email"]})
    code = sent_codes["owner@x.in"]
    wrong = "000000" if code != "000000" else "111111"
    reset = {"email": OWNER["email"], "new_password": "newpassword1"}
    for _ in range(5):
        assert (await client.post(RESET, json={**reset, "code": wrong})).status_code == 400
    # Even the right code is refused now; a new code must be requested.
    locked = await client.post(RESET, json={**reset, "code": code})
    assert locked.status_code == 400
    assert locked.json()["error"]["details"]["code"] == ["Too many attempts."]


@pytest.mark.usefixtures("db_clean")
async def test_customers_cannot_use_password_reset(client, sent_otps, sent_codes):
    from tests.test_auth import _customer_login

    await _customer_login(client, sent_otps)
    # Customers have no email/password; the endpoint just answers 200 and sends nothing.
    assert (await client.post(FORGOT, json={"email": "c@x.in"})).status_code == 200
    assert sent_codes == {}
