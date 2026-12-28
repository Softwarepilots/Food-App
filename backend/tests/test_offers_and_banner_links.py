"""Customer Offers screen (#121 GET /coupons/offers/) and Home banner links (migration 0014)."""

from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.banners.schemas import BannerCreateIn, BannerPatchIn


# ---------- unit ----------
def test_banner_link_schema():
    assert BannerCreateIn(title="Promo").link_type is None
    b = BannerCreateIn(title="Promo", link_type="category", link_value=" biryani ")
    assert (b.link_type, b.link_value) == ("category", "biryani")
    assert BannerPatchIn(link_type=None).model_fields_set == {"link_type"}  # null clears the link
    for bad in ({"link_type": "url"}, {"link_type": "category", "link_value": "  "}):
        with pytest.raises(ValidationError):
            BannerCreateIn(title="Promo", **bad)


async def test_offers_need_a_customer_token(client):
    assert (await client.get("/api/v1/coupons/offers/")).status_code == 401


# ---------- integration ----------
@pytest.mark.usefixtures("db_clean")
async def test_offers_list_platform_then_live_restaurants(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import BODY, _admin_headers, _owner_headers

    rid, _, owner = await _open_restaurant_with_menu(client)
    pending_owner = await _owner_headers(client, 2)
    pending_rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=pending_owner)).json()[
        "data"
    ]["id"]
    admin = await _admin_headers(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    offer = {"discount_type": "flat", "discount_value": 10}

    await client.post(f"/api/v1/restaurants/{rid}/coupons/", json={**offer, "code": "SPICE10"}, headers=owner)
    await client.post(
        f"/api/v1/restaurants/{pending_rid}/coupons/",
        json={**offer, "code": "HIDDEN5"},
        headers=pending_owner,
    )
    await client.post("/api/v1/coupons/admin/", json={**offer, "code": "WELCOME"}, headers=admin)
    off = await client.post("/api/v1/coupons/admin/", json={**offer, "code": "OLDONE"}, headers=admin)
    await client.patch(
        f"/api/v1/coupons/admin/{off.json()['data']['id']}/", json={"is_active": False}, headers=admin
    )

    res = await client.get("/api/v1/coupons/offers/", headers=customer)
    assert res.status_code == 200, res.text
    rows = res.json()["data"]
    # Platform first; a pending restaurant's offer and an inactive coupon stay hidden.
    assert [r["code"] for r in rows] == ["WELCOME", "SPICE10"]
    assert rows[0]["restaurant"] is None
    assert rows[1]["restaurant"]["id"] == rid and rows[1]["restaurant"]["name"] == BODY["name"]
    # Customers only.
    assert (await client.get("/api/v1/coupons/offers/", headers=owner)).status_code == 403


@pytest.mark.usefixtures("db_clean")
async def test_banner_links_are_checked(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    async with engine.begin() as conn:
        await conn.execute(
            text(
                "INSERT INTO restaurant_categories (slug, name) VALUES ('biryani', 'Biryani')"
                " ON CONFLICT (slug) DO NOTHING"
            )
        )
    rid, _, _ = await _open_restaurant_with_menu(client)
    admin = await _admin_headers(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    url = "/api/v1/banners/admin/"

    to_cat = await client.post(
        url, json={"title": "Biryani week", "link_type": "category", "link_value": "biryani"}, headers=admin
    )
    assert to_cat.status_code == 201, to_cat.text
    to_offers = await client.post(
        url, json={"title": "Offers", "link_type": "offers", "link_value": "ignored"}, headers=admin
    )
    assert to_offers.json()["data"]["link_value"] is None  # Offers carries no value
    to_shop = await client.post(
        url, json={"title": "New here", "link_type": "restaurant", "link_value": rid}, headers=admin
    )
    assert to_shop.status_code == 201 and to_shop.json()["data"]["link_value"] == rid

    for bad in (
        {"link_type": "category", "link_value": "no-such-category"},
        {"link_type": "restaurant", "link_value": str(uuid4())},
        {"link_type": "restaurant", "link_value": "not-a-uuid"},
        {"link_type": "restaurant"},
    ):
        res = await client.post(url, json={"title": "Bad", **bad}, headers=admin)
        assert res.status_code == 400 and "link_value" in res.json()["error"]["details"], bad

    # A patch with link_type null takes the link off.
    bid = to_cat.json()["data"]["id"]
    cleared = await client.patch(f"{url}{bid}/", json={"link_type": None}, headers=admin)
    assert cleared.json()["data"]["link_type"] is None and cleared.json()["data"]["link_value"] is None

    shown = (await client.get("/api/v1/banners/", headers=customer)).json()["data"]
    assert {(b["title"], b["link_type"]) for b in shown} == {
        ("Biryani week", None),
        ("Offers", "offers"),
        ("New here", "restaurant"),
    }
