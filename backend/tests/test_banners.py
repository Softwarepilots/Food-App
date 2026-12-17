"""Banners: customer home-screen carousel + admin CRUD."""

from uuid import uuid4

import pytest
from pydantic import ValidationError

from app.modules.banners.schemas import BannerCreateIn
from tests.test_restaurants import _admin_headers, _owner_headers


def test_create_schema_defaults():
    b = BannerCreateIn(title=" Diwali Dhamaka ")
    assert b.title == "Diwali Dhamaka" and b.icon_name == "local_offer"
    assert b.background_color == "#800020" and b.sort_order == 0


@pytest.mark.parametrize(
    "over",
    [
        {"title": "   "},  # blank after strip
        {"icon_name": "not_a_real_icon"},
        {"background_color": "maroon"},
        {"sort_order": -1},
    ],
)
def test_create_schema_rejects(over):
    with pytest.raises(ValidationError):
        BannerCreateIn(**{"title": "Promo", **over})


async def test_banner_routes_need_a_token(client):
    assert (await client.get("/api/v1/banners/")).status_code == 401
    assert (await client.get("/api/v1/banners/admin/all/")).status_code == 401
    assert (await client.post("/api/v1/banners/admin/", json={"title": "Promo"})).status_code == 401
    assert (await client.delete(f"/api/v1/banners/admin/{uuid4()}/")).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_admin_crud_and_customer_visibility(client, sent_otps):
    from tests.test_auth import _customer_login

    owner = await _owner_headers(client)
    admin = await _admin_headers(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}

    assert (
        await client.post("/api/v1/banners/admin/", json={"title": "Promo"}, headers=owner)
    ).status_code == 403
    created = await client.post(
        "/api/v1/banners/admin/", json={"title": "Diwali Dhamaka", "sort_order": 1}, headers=admin
    )
    assert created.status_code == 201, created.text
    bid = created.json()["data"]["id"]

    # Inactive banners don't show on the customer carousel, but do in the admin list.
    assert len((await client.get("/api/v1/banners/", headers=customer)).json()["data"]) == 1
    off = await client.patch(f"/api/v1/banners/admin/{bid}/", json={"is_active": False}, headers=admin)
    assert off.status_code == 200 and off.json()["data"]["is_active"] is False
    assert (await client.get("/api/v1/banners/", headers=customer)).json()["data"] == []
    assert len((await client.get("/api/v1/banners/admin/all/", headers=admin)).json()["data"]) == 1

    assert (await client.delete(f"/api/v1/banners/admin/{bid}/", headers=owner)).status_code == 403
    assert (await client.delete(f"/api/v1/banners/admin/{bid}/", headers=admin)).status_code == 200
    assert (await client.get("/api/v1/banners/admin/all/", headers=admin)).json()["meta"]["count"] == 0
    assert (await client.delete(f"/api/v1/banners/admin/{uuid4()}/", headers=admin)).status_code == 404
