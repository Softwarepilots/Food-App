"""Admin endpoints: users #48, #49; dashboard #44; all orders #52."""

from uuid import uuid4

import pytest
from sqlalchemy import text

from app.core.database import engine
from tests.test_orders import ADDRESS
from tests.test_restaurants import _admin_headers, _owner_headers

USERS = "/api/v1/auth/admin/users/"


async def test_admin_users_routes_need_a_token(client):
    assert (await client.get(USERS)).status_code == 401
    assert (await client.patch(f"{USERS}{uuid4()}/status/", json={"is_active": False})).status_code == 401


# ---------- integration: need TEST_DATABASE_URL ----------
@pytest.mark.usefixtures("db_clean")
async def test_list_search_and_toggle(client):
    owner = await _owner_headers(client)
    admin = await _admin_headers(client)

    assert (await client.get(USERS, headers=owner)).status_code == 403  # admins only

    owners = (await client.get(f"{USERS}?role=restaurant_owner", headers=admin)).json()
    assert owners["meta"]["count"] == 1
    owner_id = owners["data"][0]["id"]
    # Substring search over name / email / phone; a literal % is escaped, not a wildcard.
    assert [u["id"] for u in (await client.get(f"{USERS}?search=wner1@", headers=admin)).json()["data"]] == [
        owner_id
    ]
    assert (await client.get(f"{USERS}?search=%25", headers=admin)).json()["data"] == []

    r = await client.patch(f"{USERS}{owner_id}/status/", json={"is_active": False}, headers=admin)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["is_active"] is False

    async with engine.connect() as conn:
        live = await conn.scalar(
            text("SELECT count(*) FROM refresh_tokens WHERE user_id = :u AND revoked_at IS NULL"),
            {"u": owner_id},
        )
        audit_sql = text("SELECT action, old_values, new_values FROM admin_audit_logs")
        audit = (await conn.execute(audit_sql)).one()
    assert live == 0  # deactivation ends every session
    assert audit == ("user.status", {"is_active": True}, {"is_active": False})

    # The deactivated owner is cut off at once, even with an unexpired access token.
    assert (await client.get("/api/v1/auth/me/", headers=owner)).status_code == 403

    missing = f"{USERS}{uuid4()}/status/"
    assert (await client.patch(missing, json={"is_active": True}, headers=admin)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_admin_cannot_change_own_status(client):
    admin = await _admin_headers(client)
    me = (await client.get("/api/v1/auth/me/", headers=admin)).json()["data"]["id"]
    r = await client.patch(f"{USERS}{me}/status/", json={"is_active": False}, headers=admin)
    assert r.status_code == 409 and r.json()["error"]["code"] == "conflict"


# ---------- A4 dashboard (#44) and A8 all orders (#52) ----------
@pytest.mark.usefixtures("db_clean")
async def test_dashboard_stats_and_all_orders(client, sent_otps):
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu

    admin = await _admin_headers(client)
    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    addr = dict(ADDRESS)
    aid = (await client.post("/api/v1/auth/addresses/", json=addr, headers=customer)).json()["data"]["id"]
    order = {"restaurant_id": rid, "address_id": aid, "payment_method": "cod",
             "items": [{"food_id": str(ids["dosa"]), "quantity": 1}]}  # fmt: skip
    first = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    second = (await client.post("/api/v1/orders/", json=order, headers=customer)).json()["data"]["id"]
    await client.post(f"/api/v1/orders/{first}/cancel/", json={}, headers=customer)

    # #44: one admin, one owner, one customer; one approved restaurant; 2 orders, 1 still active.
    s = (await client.get("/api/v1/dashboard/stats/", headers=admin)).json()["data"]
    assert s["users"] == {"total": 3, "customer": 1, "restaurant_owner": 1, "delivery_partner": 0, "admin": 1}
    assert s["restaurants"] == {"total": 1, "pending": 0, "approved": 1, "rejected": 0}
    assert s["orders"] == {"active": 1, "today_count": 2, "today_revenue": "0.00", "total": 2}
    assert s["delivery"] == {"online": 0, "unverified": 0, "total": 0}
    assert (await client.get("/api/v1/dashboard/stats/", headers=owner)).status_code == 403

    # #52: newest first, table columns only, status filter, admins only.
    all_ = (await client.get("/api/v1/orders/admin/all/", headers=admin)).json()
    assert [o["id"] for o in all_["data"]] == [second, first] and all_["meta"]["count"] == 2
    row = all_["data"][0]
    assert set(row) == {
        "id",
        "order_number",
        "restaurant_name",
        "customer_name",
        "status",
        "total_amount",
        "created_at",
        # Billing (0011): admins see the bill, payout and rider pay.
        "bill",
        "packing_charge",
        "round_off",
        "restaurant_payout",
        "commission_amount",
        "commission_gst",
        "rider_pay",
    }
    assert row["bill"]["payable"] == row["total_amount"] and row["restaurant_payout"] is not None
    assert row["customer_name"] == "Asha" and row["status"] == "placed"
    cancelled = (await client.get("/api/v1/orders/admin/all/?status=cancelled", headers=admin)).json()["data"]
    assert [o["id"] for o in cancelled] == [first]
    assert (await client.get("/api/v1/orders/admin/all/?status=lost", headers=admin)).status_code == 400
    assert (await client.get("/api/v1/orders/admin/all/", headers=customer)).status_code == 403
