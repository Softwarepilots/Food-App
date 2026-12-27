"""#66 `terms_version`: the agreement-card acceptance recorded in terms_acceptances (migration 0013)."""

from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.auth import service
from app.modules.auth.models import User
from app.modules.auth.schemas import FirebaseAuthIn

PHONE = "+919822223333"


def test_terms_version_matches_the_db_check():
    assert FirebaseAuthIn(id_token="t").terms_version is None
    assert FirebaseAuthIn(id_token="t", terms_version=" 1.0 ").terms_version == "1.0"
    for bad in ("", "1 0", "x" * 21, "1.0;drop"):
        with pytest.raises(ValidationError):
            FirebaseAuthIn(id_token="t", terms_version=bad)


class _FakeDb:
    def __init__(self):
        self.added: list = []

    def add(self, obj):
        self.added.append(obj)

    async def flush(self):
        for obj in self.added:
            if isinstance(obj, User) and obj.id is None:
                obj.id = uuid4()


@pytest.fixture
def sign_in(monkeypatch):
    """Runs _phone_sign_in for a new user; returns (user, recorded acceptances)."""

    async def run(**kwargs):
        recorded: list[tuple] = []

        async def by_phone(_db, _phone):
            return None

        async def auth_response(_db, user):
            return user

        async def add_terms(_db, user_id, document, version, ip):
            recorded.append((user_id, document, version, ip))

        monkeypatch.setattr(service.repo, "user_by_phone", by_phone)
        monkeypatch.setattr(service.repo, "add_terms_acceptance", add_terms)
        monkeypatch.setattr(service, "_auth_response", auth_response)
        monkeypatch.setattr(service.notifications, "notify_pilot_welcome", lambda *_: None)
        monkeypatch.setattr(service.notifications, "notify_partner_welcome", lambda *_: None)
        user = await service._phone_sign_in(_FakeDb(), PHONE, **kwargs)
        return user, recorded

    return run


@pytest.mark.parametrize(
    ("role", "document"),
    [
        ("customer", "customer_terms"),
        ("delivery_partner", "pilot_terms"),
        ("restaurant_owner", "partner_terms"),
    ],
)
async def test_each_app_records_its_own_terms(sign_in, role, document):
    user, recorded = await sign_in(
        full_name="Asha", role=role, gender="female", terms_version="1.0", ip_address="10.0.0.9"
    )
    assert recorded == [(user.id, document, "1.0", "10.0.0.9")]


async def test_nothing_recorded_without_terms_version(sign_in):
    _user, recorded = await sign_in(full_name="Asha")
    assert recorded == []


# ---------- integration (needs TEST_DATABASE_URL with migration 0013) ----------
async def _rows(user_id) -> list[tuple]:
    async with engine.connect() as conn:
        rows = await conn.execute(
            text("SELECT document, version FROM terms_acceptances WHERE user_id = :u ORDER BY id"),
            {"u": user_id},
        )
        return [tuple(r) for r in rows]


@pytest.mark.usefixtures("db_clean")
async def test_acceptance_is_recorded_once_per_version_over_http(client, monkeypatch):
    monkeypatch.setattr(
        "app.modules.auth.service.verify_firebase_id_token", lambda _t: {"phone_number": PHONE}
    )
    url = "/api/v1/auth/firebase/"
    r = await client.post(url, json={"id_token": "t", "terms_version": "1.0"})
    assert r.status_code == 200, r.text
    uid = r.json()["data"]["user"]["id"]
    assert await _rows(uid) == [("customer_terms", "1.0")]

    # Logging in again with the same version adds nothing; a new version adds a row.
    assert (await client.post(url, json={"id_token": "t", "terms_version": "1.0"})).status_code == 200
    assert (await client.post(url, json={"id_token": "t"})).status_code == 200
    assert (await client.post(url, json={"id_token": "t", "terms_version": "1.1"})).status_code == 200
    assert await _rows(uid) == [("customer_terms", "1.0"), ("customer_terms", "1.1")]

    r = await client.post(url, json={"id_token": "t", "terms_version": "bad version"})
    assert r.status_code == 400 and "terms_version" in r.json()["error"]["details"]

    # Append-only: a consent record can't be edited.
    async with engine.begin() as conn:
        with pytest.raises(Exception, match="can't be changed"):
            await conn.execute(
                text("UPDATE terms_acceptances SET version = '9' WHERE user_id = :u"), {"u": uid}
            )
