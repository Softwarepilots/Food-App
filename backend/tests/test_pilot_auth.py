"""#66 POST /auth/firebase/ for Garuda Pilot (role=delivery_partner) and users.gender (migration 0008)."""

from types import SimpleNamespace
from uuid import uuid4

import pytest
from pydantic import ValidationError

from app.core.exceptions import NotFound, PermissionDenied
from app.modules.auth import service
from app.modules.auth.models import User
from app.modules.auth.schemas import FirebaseAuthIn, MeUpdateIn
from app.modules.notifications.models import Notification

PILOT_PHONE = "+919811112222"


class _FakeDb:
    """Just enough AsyncSession for _phone_sign_in: records what was added."""

    def __init__(self):
        self.added: list = []
        self.info: dict = {}  # where push.queue parks pushes until commit

    def add(self, obj):
        self.added.append(obj)

    def add_all(self, objs):
        self.added.extend(objs)

    async def flush(self):
        for obj in self.added:
            if isinstance(obj, User) and obj.id is None:
                obj.id = uuid4()


@pytest.fixture
def sign_in(monkeypatch):
    """Runs _phone_sign_in against `existing` (or no user) and returns (result user, fake db)."""

    async def run(existing, **kwargs):
        async def by_phone(_db, _phone):
            return existing

        async def auth_response(_db, user):
            return user

        monkeypatch.setattr(service.repo, "user_by_phone", by_phone)
        monkeypatch.setattr(service, "_auth_response", auth_response)
        db = _FakeDb()
        return await service._phone_sign_in(db, PILOT_PHONE, **kwargs), db

    return run


def test_firebase_schema_role_and_gender():
    b = FirebaseAuthIn(id_token="t")
    assert (b.role, b.gender, b.full_name) == ("customer", None, None)
    b = FirebaseAuthIn(id_token="t", role="delivery_partner", full_name=" Ravi ", gender="male")
    assert (b.role, b.full_name, b.gender) == ("delivery_partner", "Ravi", "male")
    for bad in ({"role": "admin"}, {"gender": "x"}):
        with pytest.raises(ValidationError):
            FirebaseAuthIn(id_token="t", **bad)
    assert MeUpdateIn(gender="female").gender == "female"
    with pytest.raises(ValidationError):
        MeUpdateIn(gender="unknown")


async def test_unknown_number_without_name_is_404_for_pilot(sign_in):
    with pytest.raises(NotFound) as e:
        await sign_in(None, full_name=None, role="delivery_partner")
    assert e.value.code == "not_found"


async def test_unknown_number_with_name_creates_pilot_and_welcome(sign_in):
    user, db = await sign_in(None, full_name="Ravi", role="delivery_partner", gender="male")
    assert (user.role, user.full_name, user.gender, user.email, user.password_hash) == (
        "delivery_partner",
        "Ravi",
        "male",
        None,
        None,
    )
    assert user.is_phone_verified is True
    welcome = [n for n in db.added if isinstance(n, Notification)]
    assert len(welcome) == 1
    assert (welcome[0].user_id, welcome[0].notification_type, welcome[0].title) == (
        user.id,
        "welcome",
        "Welcome to Garuda Pilot",
    )


async def test_unknown_number_customer_unchanged(sign_in):
    user, db = await sign_in(None, full_name=None)
    assert (user.role, user.full_name) == ("customer", "")
    assert not [n for n in db.added if isinstance(n, Notification)]


async def test_role_mismatch_messages(sign_in):
    customer = SimpleNamespace(role="customer", is_active=True, gender=None)
    rider = SimpleNamespace(role="delivery_partner", is_active=True, gender=None)
    with pytest.raises(PermissionDenied, match="different Garuda account"):
        await sign_in(customer, full_name=None, role="delivery_partner")
    with pytest.raises(PermissionDenied, match="belongs to a partner account"):
        await sign_in(rider, full_name=None, role="customer")


async def test_deactivated_pilot_is_refused(sign_in):
    rider = SimpleNamespace(role="delivery_partner", is_active=False, gender=None)
    with pytest.raises(PermissionDenied, match="deactivated"):
        await sign_in(rider, full_name=None, role="delivery_partner")


async def test_existing_pilot_signs_in_and_gender_fills_once(sign_in):
    rider = SimpleNamespace(role="delivery_partner", is_active=True, gender=None)
    user, db = await sign_in(rider, full_name="Ignored", role="delivery_partner", gender="female")
    assert user is rider and rider.gender == "female" and rider.is_phone_verified is True
    assert not db.added  # no new user, no welcome
    # Already set: a later sign-in never overwrites it.
    await sign_in(rider, full_name=None, role="delivery_partner", gender="male")
    assert rider.gender == "female"


# ---------- integration (needs TEST_DATABASE_URL with migration 0008) ----------
@pytest.fixture
def firebase_phone(monkeypatch):
    phone = {"value": PILOT_PHONE}
    monkeypatch.setattr(
        "app.modules.auth.service.verify_firebase_id_token", lambda _t: {"phone_number": phone["value"]}
    )
    return phone


@pytest.mark.usefixtures("db_clean")
async def test_pilot_register_and_login_over_http(client, firebase_phone):
    url = "/api/v1/auth/firebase/"
    r = await client.post(url, json={"id_token": "t", "role": "delivery_partner"})
    assert r.status_code == 404 and r.json()["error"]["code"] == "not_found"

    r = await client.post(
        url, json={"id_token": "t", "role": "delivery_partner", "full_name": "Ravi", "gender": "male"}
    )
    assert r.status_code == 200, r.text
    data = r.json()["data"]
    assert (data["user"]["role"], data["user"]["gender"], data["user"]["email"]) == (
        "delivery_partner",
        "male",
        None,
    )
    headers = {"Authorization": f"Bearer {data['access']}"}
    me = (await client.get("/api/v1/auth/me/", headers=headers)).json()["data"]
    assert me["gender"] == "male"
    welcome = (await client.get("/api/v1/notifications/", headers=headers)).json()["data"]
    assert [n["notification_type"] for n in welcome] == ["welcome"]

    # Signing in again (no name needed); the customer app can't use this number.
    r = await client.post(url, json={"id_token": "t", "role": "delivery_partner"})
    assert r.status_code == 200 and r.json()["data"]["user"]["id"] == data["user"]["id"]
    r = await client.post(url, json={"id_token": "t"})
    assert r.status_code == 403

    # A customer's number can't become a Pilot.
    firebase_phone["value"] = "+919811113333"
    assert (await client.post(url, json={"id_token": "t"})).status_code == 200
    r = await client.post(url, json={"id_token": "t", "role": "delivery_partner", "full_name": "X"})
    assert r.status_code == 403 and "different Garuda account" in r.json()["error"]["message"]

    # #8 sets gender too.
    r = await client.patch("/api/v1/auth/me/", json={"gender": "other"}, headers=headers)
    assert r.status_code == 200 and r.json()["data"]["gender"] == "other"
