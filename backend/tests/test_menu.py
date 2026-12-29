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


async def test_edit_dish_needs_a_token(client):
    url = f"/api/v1/menu/restaurants/{uuid4()}/foods/{uuid4()}/"
    assert (await client.patch(url, json={"name": "Idli"})).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_edit_dish(client):
    h, rid, (dosa, _) = await _restaurant_with_foods(client)
    url = f"/api/v1/menu/restaurants/{rid}/foods/{dosa}/"

    r = await client.patch(
        url, json={"name": " Ghee Dosa ", "base_price": 140, "food_type": "vegan"}, headers=h
    )
    assert r.status_code == 200, r.text
    d = r.json()["data"]
    assert (d["name"], d["base_price"], d["food_type"]) == ("Ghee Dosa", "140.00", "vegan")
    assert d["is_available"] is True  # untouched

    # Only the sent fields change; null leaves a field alone (except description).
    r = await client.patch(url, json={"description": "Crispy", "name": None}, headers=h)
    assert r.json()["data"]["description"] == "Crispy" and r.json()["data"]["name"] == "Ghee Dosa"
    r = await client.patch(url, json={"description": ""}, headers=h)
    assert r.json()["data"]["description"] is None

    bad = await client.patch(url, json={"base_price": 0}, headers=h)
    assert bad.status_code == 400 and "base_price" in bad.json()["error"]["details"]

    # An admin discount must stay below the new price.
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE foods SET discount_amount = 50 WHERE id = :f"), {"f": dosa})
    bad = await client.patch(url, json={"base_price": 50}, headers=h)
    assert bad.status_code == 400 and "base_price" in bad.json()["error"]["details"]

    # Unknown dish and another owner's restaurant: both 404.
    missing = f"/api/v1/menu/restaurants/{rid}/foods/{uuid4()}/"
    assert (await client.patch(missing, json={"name": "X"}, headers=h)).status_code == 404
    other = await _owner_headers(client, 2)
    assert (await client.patch(url, json={"name": "X"}, headers=other)).status_code == 404


# ---------- admin menu management (A12): #79-#85 ----------
from app.modules.menu import service as menu_service  # noqa: E402
from app.modules.menu.schemas import AdminFoodIn  # noqa: E402
from tests.test_restaurants import _admin_headers  # noqa: E402

PNG = b"\x89PNG\r\n\x1a\nfake"


def test_admin_food_schema_discount_below_price():
    assert AdminFoodIn(name="Idli", base_price=40, discount_amount=5).discount_amount == 5
    with pytest.raises(ValidationError):
        AdminFoodIn(name="Idli", base_price=40, discount_amount=40)
    with pytest.raises(ValidationError):
        AdminFoodIn(name="Idli", base_price=40, gst_rate=30)


async def test_admin_menu_routes_need_a_token(client):
    rid, fid = uuid4(), uuid4()
    assert (await client.get(f"/api/v1/menu/admin/restaurants/{rid}/foods/")).status_code == 401
    assert (await client.patch(f"/api/v1/menu/admin/foods/{fid}/", json={})).status_code == 401
    assert (await client.delete(f"/api/v1/menu/admin/foods/{fid}/")).status_code == 401


@pytest.fixture
def fake_upload(monkeypatch):
    calls = []

    async def _upload(bucket, path, content, content_type):
        calls.append((bucket, path, content_type))
        return f"https://cdn.test/{bucket}/{path}"

    monkeypatch.setattr(menu_service, "upload_image", _upload)
    return calls


@pytest.mark.usefixtures("db_clean")
async def test_admin_manages_any_menu_with_audit(client, fake_upload):
    owner, rid, fids = await _restaurant_with_foods(client)
    admin = await _admin_headers(client)
    base = "/api/v1/menu/admin"

    # Owners can't use the admin routes.
    assert (await client.get(f"{base}/restaurants/{rid}/foods/", headers=owner)).status_code == 403

    cat = await client.post(f"{base}/restaurants/{rid}/categories/", json={"name": "Starters"}, headers=admin)
    assert cat.status_code == 201, cat.text
    cid = cat.json()["data"]["id"]
    dup = await client.post(f"{base}/restaurants/{rid}/categories/", json={"name": "starters"}, headers=admin)
    assert dup.status_code == 409

    body = {"name": "Paneer Tikka", "base_price": 220, "discount_amount": 20, "category_id": cid}
    created = await client.post(f"{base}/restaurants/{rid}/foods/", json=body, headers=admin)
    assert created.status_code == 201, created.text
    new_id = created.json()["data"]["id"]
    assert created.json()["data"]["discount_amount"] == "20.00"

    # Discount can't reach the saved price.
    bad = await client.patch(f"{base}/foods/{new_id}/", json={"base_price": 20}, headers=admin)
    assert bad.status_code == 400 and "discount_amount" in bad.json()["error"]["details"]

    patched = await client.patch(
        f"{base}/foods/{fids[0]}/", json={"name": "Ghee Dosa", "category_id": cid}, headers=admin
    )
    assert patched.status_code == 200, patched.text
    assert patched.json()["data"]["name"] == "Ghee Dosa" and patched.json()["data"]["category_id"] == cid

    files = {"file": ("dosa.png", PNG, "image/png")}
    img = await client.post(f"{base}/foods/{fids[0]}/image/", files=files, headers=admin)
    assert img.status_code == 200, img.text
    assert img.json()["data"]["image_url"].startswith("https://cdn.test/foods/")
    assert fake_upload[0][0] == "foods" and fake_upload[0][1].startswith(f"{rid}/{fids[0]}-")

    assert (await client.delete(f"{base}/foods/{fids[1]}/", headers=admin)).status_code == 200
    assert (await client.delete(f"{base}/foods/{fids[1]}/", headers=admin)).status_code == 404

    menu = (await client.get(f"{base}/restaurants/{rid}/foods/", headers=admin)).json()["data"]
    assert [c["name"] for c in menu["categories"]] == ["Starters"]
    assert {f["name"] for f in menu["foods"]} == {"Ghee Dosa", "Paneer Tikka"}

    async with engine.connect() as conn:
        actions = (
            (
                await conn.execute(
                    text("SELECT action FROM admin_audit_logs WHERE entity_type IN ('food', 'menu_category')")
                )
            )
            .scalars()
            .all()
        )
    assert sorted(actions) == sorted(
        ["menu_category.create", "food.create", "food.update", "food.image", "food.delete"]
    )


@pytest.mark.usefixtures("db_clean")
async def test_owner_uploads_own_dish_photo_only(client, fake_upload):
    owner, rid, fids = await _restaurant_with_foods(client)
    files = {"file": ("dosa.png", PNG, "image/png")}
    url = f"/api/v1/menu/restaurants/{rid}/foods/{fids[0]}/image/"
    r = await client.post(url, files=files, headers=owner)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["image_url"].startswith("https://cdn.test/foods/")

    other = await _owner_headers(client, 2)
    assert (await client.post(url, files=files, headers=other)).status_code == 404
