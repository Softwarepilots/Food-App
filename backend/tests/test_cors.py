"""CORS: local dev allows any localhost port (Flutter web picks a random one); other origins are refused."""

from httpx import ASGITransport, AsyncClient

from app.core.config import settings
from app.main import create_app


def _preflight(origin: str) -> dict:
    return {
        "Origin": origin,
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "content-type",
    }


async def test_local_allows_any_localhost_port(monkeypatch):
    monkeypatch.setattr(settings, "environment", "local")
    async with AsyncClient(transport=ASGITransport(app=create_app()), base_url="http://test") as c:
        ok = await c.options("/api/v1/auth/register/", headers=_preflight("http://localhost:64988"))
        assert ok.status_code == 200
        assert ok.headers["access-control-allow-origin"] == "http://localhost:64988"

        bad = await c.options("/api/v1/auth/register/", headers=_preflight("https://evil.example"))
        assert bad.status_code == 400


async def test_non_local_only_allows_listed_origins(monkeypatch):
    monkeypatch.setattr(settings, "environment", "production")
    monkeypatch.setattr(settings, "cors_origins", ["https://partner.garuda.in"])
    async with AsyncClient(transport=ASGITransport(app=create_app()), base_url="http://test") as c:
        r = await c.options("/api/v1/auth/register/", headers=_preflight("http://localhost:64988"))
        assert r.status_code == 400
        r = await c.options("/api/v1/auth/register/", headers=_preflight("https://partner.garuda.in"))
        assert r.status_code == 200
