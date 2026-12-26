import os

# Point the app at the test DB/Redis BEFORE app modules read settings.
os.environ["ENVIRONMENT"] = "test"
if url := os.environ.get("TEST_DATABASE_URL"):
    os.environ["DATABASE_URL"] = url
os.environ["REDIS_URL"] = os.environ.get("TEST_REDIS_URL", "redis://localhost:6379/15")

import pytest  # noqa: E402
from httpx import ASGITransport, AsyncClient  # noqa: E402
from sqlalchemy import text  # noqa: E402

from app.core.database import engine  # noqa: E402
from app.core.redis import redis_client  # noqa: E402
from app.main import app  # noqa: E402


@pytest.fixture
async def client():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
        yield c


@pytest.fixture(scope="session")
async def services_up():
    """Integration tests need TEST_DATABASE_URL (schema migrated) + Redis; skip otherwise."""
    if "TEST_DATABASE_URL" not in os.environ:
        pytest.skip("TEST_DATABASE_URL not set")
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1 FROM users LIMIT 1"))
        await redis_client.ping()
    except Exception as e:  # noqa: BLE001
        pytest.skip(f"Postgres/Redis not reachable: {e}")


@pytest.fixture
async def db_clean(services_up):
    async with engine.begin() as conn:
        await conn.execute(text("TRUNCATE users, otp_requests RESTART IDENTITY CASCADE"))
        # Billing rates aren't tied to users: put 0011's seeded defaults back for every test.
        await conn.execute(
            text(
                "INSERT INTO billing_settings (id) VALUES (1) ON CONFLICT (id) DO UPDATE SET"
                " minimum_order = 149, food_gst_percent = 5, service_gst_percent = 18,"
                " rider_base_pay = 20, rider_base_distance_m = 2000, rider_per_km = 6,"
                " rider_cash_limit = 2000"
            )
        )
        await conn.execute(text("DELETE FROM delivery_slabs"))
        await conn.execute(
            text(
                "INSERT INTO delivery_slabs (max_distance_m, fee)"
                " VALUES (2000, 25), (4000, 35), (6000, 49), (8000, 65)"
            )
        )
    await redis_client.flushdb()
    yield


@pytest.fixture
def sent_otps(monkeypatch):
    codes: dict[str, str] = {}

    async def fake_send(phone: str, code: str) -> None:
        codes[phone] = code

    monkeypatch.setattr("app.modules.auth.service.send_otp_sms", fake_send)
    return codes


@pytest.fixture
def email_codes(monkeypatch):
    codes: dict[str, str] = {}

    async def fake_send(to: str, code: str) -> bool:
        codes[to] = code
        return True

    monkeypatch.setattr("app.modules.auth.service.send_verification_email", fake_send)
    return codes
