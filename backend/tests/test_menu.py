"""Owner menu endpoints: #21, #22, #23."""

from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.menu.schemas import FoodCreateIn
from tests.test_restaurants import BODY, _owner_headers

DOSA = {"name": "Masala Dosa", "base_price": 120, "food_type": "veg"}


# ---------- unit: validation mirrors the foods CHECKs ----------
def test_create_food_schema():
    body = FoodCreateIn(**{**DOSA, "name": "  Masala Dosa ", "base_price": 99.5})
    assert body.name == "Masala Dosa" and str(body.base_price) == "99.5"
    assert FoodCreateIn(name="Idli", base_price="40").food_type == "veg"


@pytest.mark.parametrize(
    "field,value",
    [
        ("base_price", 0),
        ("base_price", -5),
        ("base_price", 12.345),
        ("base_price", 123456789),
        ("name", "   "),
        ("food_type", "chicken"),
    ],
)
def test_create_food_schema_rejects(field, value):
    with pytest.raises(ValidationError) as e:
        FoodCreateIn(**{**DOSA, field: value})
    assert e.value.errors()[0]["loc"][0] == field


async def test_menu_owner_routes_need_a_token(client):
    rid, fid = uuid4(), uuid4()
    assert (await client.get(f"/api/v1/menu/restaurants/{rid}/foods/")).status_code == 401
    url = f"/api/v1/menu/restaurants/{rid}/foods/{fid}/availability/"
    assert (await client.patch(url, json={"is_available": False})).status_code == 401
    assert (await client.post(f"/api/v1/menu/restaurants/{rid}/foods/", json=DOSA)).status_code == 401


# ---------- integration: need TEST_DATABASE_URL ----------
async def _restaurant_with_foods(client) -> tuple[dict, str, list[str]]:
    h = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]["id"]
    # Seeded directly to control sort_order (#22 always inserts sort_order 0).
    async with engine.begin() as conn:
        rows = await conn.execute(
            text(
                "INSERT INTO foods (restaurant_id, name, base_price, food_type, sort_order) VALUES"
                " (:r, 'Masala Dosa', 120, 'veg', 2), (:r, 'Chicken 65', 180, 'non_veg', 1)"
                " RETURNING id"
            ),
            {"r": rid},
        )
        fids = [str(x) for x in rows.scalars()]
    return h, rid, fids


@pytest.mark.usefixtures("db_clean")
async def test_owner_food_list_in_sort_order(client):
    h, rid, _ = await _restaurant_with_foods(client)
    r = await client.get(f"/api/v1/menu/restaurants/{rid}/foods/", headers=h)
    assert r.status_code == 200, r.text
    foods = r.json()["data"]
    assert [f["name"] for f in foods] == ["Chicken 65", "Masala Dosa"]
    assert foods[1]["base_price"] == "120.00" and foods[1]["is_available"] is True

    other = await _owner_headers(client, 2)
    assert (await client.get(f"/api/v1/menu/restaurants/{rid}/foods/", headers=other)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_toggle_availability(client):
    h, rid, (dosa, _) = await _restaurant_with_foods(client)
    url = f"/api/v1/menu/restaurants/{rid}/foods/{dosa}/availability/"

    r = await client.patch(url, json={"is_available": False}, headers=h)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["id"] == dosa and r.json()["data"]["is_available"] is False
    listed = (await client.get(f"/api/v1/menu/restaurants/{rid}/foods/", headers=h)).json()["data"]
    assert next(f for f in listed if f["id"] == dosa)["is_available"] is False  # still listed

    # A dish id that isn't in this restaurant, and another owner: both 404.
    missing = f"/api/v1/menu/restaurants/{rid}/foods/{uuid4()}/availability/"
    assert (await client.patch(missing, json={"is_available": True}, headers=h)).status_code == 404
    other = await _owner_headers(client, 2)
    assert (await client.patch(url, json={"is_available": True}, headers=other)).status_code == 404

    assert (await client.patch(url, json={}, headers=h)).status_code == 400


@pytest.mark.usefixtures("db_clean")
async def test_add_dish(client):
    h = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]["id"]
    url = f"/api/v1/menu/restaurants/{rid}/foods/"

    r = await client.post(url, json=DOSA, headers=h)
    assert r.status_code == 201, r.text
    d = r.json()["data"]
    assert d["name"] == "Masala Dosa" and d["base_price"] == "120.00" and d["food_type"] == "veg"
    assert d["is_available"] is True and d["gst_rate"] == "5.00"  # DB defaults
    assert [f["id"] for f in (await client.get(url, headers=h)).json()["data"]] == [d["id"]]

    bad = await client.post(url, json={**DOSA, "base_price": 0}, headers=h)
    assert bad.status_code == 400 and "base_price" in bad.json()["error"]["details"]

    other = await _owner_headers(client, 2)
    assert (await client.post(url, json=DOSA, headers=other)).status_code == 404
