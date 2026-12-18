"""Coupons: customer list/validate, admin CRUD, and the discount rule used at checkout (#24)."""

from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.coupons.schemas import CouponCreateIn
from tests.test_restaurants import _admin_headers, _owner_headers


def _body(**over) -> dict:
    base = {"code": "SAVE10", "discount_type": "percentage", "discount_value": 10}
    return {**base, **over}


# ---------- unit: validation mirrors the coupons CHECK constraints ----------
def test_create_schema_accepts():
    b = CouponCreateIn(**_body())
    assert b.code == "SAVE10" and b.min_order_value == 0


@pytest.mark.parametrize(
    "over",
    [
        {"discount_type": "percentage", "discount_value": 101},  # coupons_percentage_in_range
        {"discount_value": 0},
        {"code": "AB"},  # too short
        {"valid_from": "2026-01-02T00:00:00Z", "valid_until": "2026-01-01T00:00:00Z"},  # coupons_valid_window
    ],
)
def test_create_schema_rejects(over):
    with pytest.raises(ValidationError):
        CouponCreateIn(**_body(**over))


async def test_coupon_routes_need_a_token(client):
    assert (await client.get("/api/v1/coupons/")).status_code == 401
    assert (
        await client.post("/api/v1/coupons/validate/", json={"code": "X", "subtotal": 1})
    ).status_code == 401
    assert (await client.get("/api/v1/coupons/admin/all/")).status_code == 401
    assert (await client.post("/api/v1/coupons/admin/", json=_body())).status_code == 401


# ---------- integration: need TEST_DATABASE_URL ----------
@pytest.mark.usefixtures("db_clean")
async def test_admin_crud_is_admin_only(client):
    owner = await _owner_headers(client)
    admin = await _admin_headers(client)

    assert (await client.post("/api/v1/coupons/admin/", json=_body(), headers=owner)).status_code == 403
    created = await client.post("/api/v1/coupons/admin/", json=_body(), headers=admin)
    assert created.status_code == 201, created.text
    cid = created.json()["data"]["id"]
    assert created.json()["data"]["code"] == "SAVE10"

    assert (await client.get("/api/v1/coupons/admin/all/", headers=owner)).status_code == 403
    listed = await client.get("/api/v1/coupons/admin/all/", headers=admin)
    assert listed.json()["meta"]["count"] == 1

    patch = await client.patch(f"/api/v1/coupons/admin/{cid}/", json={"is_active": False}, headers=admin)
    assert patch.status_code == 200 and patch.json()["data"]["is_active"] is False
    assert (
        await client.patch(f"/api/v1/coupons/admin/{cid}/", json={"is_active": True}, headers=owner)
    ).status_code == 403
    missing = await client.patch(f"/api/v1/coupons/admin/{uuid4()}/", json={"is_active": True}, headers=admin)
    assert missing.status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_validate_discount_rules(client, sent_otps):
    from tests.test_auth import _customer_login

    admin = await _admin_headers(client)
    flat = await client.post(
        "/api/v1/coupons/admin/",
        json={"code": "FLAT50", "discount_type": "flat", "discount_value": 50, "min_order_value": 200},
        headers=admin,
    )
    assert flat.status_code == 201, flat.text
    pct = await client.post(
        "/api/v1/coupons/admin/",
        json={
            "code": "PCT20",
            "discount_type": "percentage",
            "discount_value": 20,
            "max_discount_amount": 30,
            "usage_limit": 1,
        },
        headers=admin,
    )
    assert pct.status_code == 201, pct.text

    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}

    # Below min_order_value: refused with a field error on "code".
    below = await client.post(
        "/api/v1/coupons/validate/", json={"code": "FLAT50", "subtotal": 100}, headers=customer
    )
    assert below.status_code == 400 and "code" in below.json()["error"]["details"]

    ok = await client.post(
        "/api/v1/coupons/validate/", json={"code": "flat50", "subtotal": 300}, headers=customer
    )
    assert (
        ok.status_code == 200 and ok.json()["data"]["discount_amount"] == "50.00"
    )  # citext: case-insensitive

    # Percentage discount capped by max_discount_amount, not the raw 20%.
    capped = await client.post(
        "/api/v1/coupons/validate/", json={"code": "PCT20", "subtotal": 1000}, headers=customer
    )
    assert capped.json()["data"]["discount_amount"] == "30.00"

    # Preview never consumes usage.
    async with engine.connect() as conn:
        used = (await conn.execute(text("SELECT times_used FROM coupons WHERE code = 'PCT20'"))).scalar()
    assert used == 0

    unknown = await client.post(
        "/api/v1/coupons/validate/", json={"code": "NOPE", "subtotal": 10}, headers=customer
    )
    assert unknown.status_code == 400
