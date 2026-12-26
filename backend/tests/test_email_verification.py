"""Restaurant owners must prove their email: #121/#122, the #4 gate and the #66 sign-up."""

from types import SimpleNamespace

import pytest

from app.core.exceptions import EmailNotVerified, ValidationFailed
from app.modules.auth import service
from app.modules.auth.schemas import FirebaseAuthIn, LoginIn


class _Redis:
    def __init__(self):
        self.data: dict[str, str] = {}

    async def set(self, key, value, ex=None, keepttl=False):
        self.data[key] = value

    async def get(self, key):
        return self.data.get(key)

    async def delete(self, key):
        self.data.pop(key, None)


@pytest.fixture
def mail(monkeypatch, email_codes):
    async def no_limit(*_a, **_k):
        pass

    monkeypatch.setattr(service, "hit", no_limit)
    return email_codes


@pytest.fixture
def owner(monkeypatch):
    user = SimpleNamespace(
        role="restaurant_owner",
        email="o@x.in",
        password_hash="h",
        is_active=True,
        is_email_verified=False,
        last_login_at=None,
    )

    async def by_email(_db, _email):
        return user

    async def auth_response(_db, u):
        return u

    monkeypatch.setattr(service.repo, "user_by_email", by_email)
    monkeypatch.setattr(service, "verify_password", lambda *_: True)
    monkeypatch.setattr(service, "_auth_response", auth_response)
    return user


async def test_unverified_owner_needs_the_emailed_code(mail, owner):
    redis = _Redis()
    login = {"email": "o@x.in", "password": "longpassword"}
    with pytest.raises(EmailNotVerified):
        await service.login(None, redis, LoginIn(**login))
    code = mail["o@x.in"]
    wrong = "000000" if code != "000000" else "111111"
    with pytest.raises(ValidationFailed, match="Invalid code"):
        await service.login(None, redis, LoginIn(**login, email_code=wrong))
    assert not owner.is_email_verified

    await service.login(None, redis, LoginIn(**login, email_code=code))
    assert owner.is_email_verified and not redis.data  # one use only


async def test_code_stops_working_after_too_many_wrong_tries(mail):
    redis = _Redis()
    await service._send_email_code(redis, "New@x.in")
    code = mail["new@x.in"]
    wrong = "000000" if code != "000000" else "111111"
    for _ in range(5):
        with pytest.raises(ValidationFailed):
            await service._check_email_code(redis, "new@x.in", wrong)
    with pytest.raises(ValidationFailed, match="Too many"):
        await service._check_email_code(redis, "new@x.in", code)


async def test_owner_signup_requires_email_password_and_code():
    with pytest.raises(ValidationFailed) as e:
        await service._verified_credentials(None, None, FirebaseAuthIn(id_token="t"))
    assert set(e.value.details) == {"email", "password", "email_code"}
