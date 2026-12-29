"""Wallets & weekly payout statements (#110-#120, migration 0012). Scenarios ported from
food_backend's orders/tests/test_wallet.py."""

from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import SessionLocal, engine
from app.modules.wallet import service as wallet
from app.modules.wallet.schemas import EntryIn, UpiIn
from tests.test_orders import ADDRESS
from tests.test_riders import _at, _rider_headers

NEXT_WEEK = datetime.now(UTC) + timedelta(days=7)


# ---------- unit ----------
def test_week_start_is_monday_midnight_in_india():
    # Sunday 20:00 UTC = Monday 01:30 IST: already the new week.
    assert wallet.week_start(datetime(2026, 12, 27, 20, 0, tzinfo=UTC)).isoformat() == (
        "2026-12-28T00:00:00+05:30"
    )
    # Sunday 18:00 UTC = Sunday 23:30 IST: still the old week.
    assert wallet.week_start(datetime(2026, 12, 27, 18, 0, tzinfo=UTC)).date() == date(2026, 12, 21)


@pytest.mark.parametrize(
    ("value", "out"),
    [
        ("=Kitchen", "'=Kitchen"),
        ("+91", "'+91"),
        ("-5", "'-5"),
        ("@SUM(A1)", "'@SUM(A1)"),
        ("Kitchen", "Kitchen"),
        (None, ""),
        (Decimal("282.24"), "282.24"),
    ],
)
def test_csv_cells_neutralise_formulas(value, out):
    assert wallet.csv_cell(value) == out


def test_upi_schema():
    assert UpiIn(upi_id=" kitchen@upi ").upi_id == "kitchen@upi"
    assert UpiIn(upi_id="").upi_id is None and UpiIn(upi_id=None).upi_id is None
    for bad in ("kitchen", "k@1upi", "a@b", "@upi", "x@upi"):
        with pytest.raises(ValidationError):
            UpiIn(upi_id=bad)


def test_entry_rules():
    rider, restaurant = str(uuid4()), str(uuid4())

    def errors(**kw):
        return wallet._entry_errors(EntryIn(**kw))

    assert set(errors(party="restaurant", party_id=restaurant, kind="cash_deposit", amount="5")) == {"kind"}
    assert set(errors(party="rider", party_id=rider, kind="cash_deposit", amount="-5")) == {"amount"}
    assert set(errors(party="rider", party_id=rider, kind="adjustment", amount="-5")) == {"note"}
    assert set(errors(party="rider", party_id=rider, kind="adjustment", amount="0", note="x")) == {"amount"}
    assert (
        errors(party="restaurant", party_id=restaurant, kind="adjustment", amount="-50.25", note="Refund")
        == {}
    )
    with pytest.raises(ValidationError):
        EntryIn(party="rider", party_id=rider, kind="payout", amount="5")


async def test_wallet_endpoints_need_a_token(client):
    sid = uuid4()
    for method, url in (
        ("get", "/api/v1/delivery/partners/me/wallet/"),
        ("put", "/api/v1/delivery/partners/me/upi/"),
        ("get", f"/api/v1/restaurants/{sid}/wallet/"),
        ("get", f"/api/v1/restaurants/{sid}/upi/"),
        ("put", f"/api/v1/restaurants/{sid}/upi/"),
        ("get", f"/api/v1/wallet/statements/{sid}/"),
        ("get", "/api/v1/wallet/admin/balances/"),
        ("post", "/api/v1/wallet/admin/entries/"),
        ("get", "/api/v1/wallet/admin/statements/"),
        ("post", "/api/v1/wallet/admin/statements/generate/"),
        ("post", f"/api/v1/wallet/admin/statements/{sid}/pay/"),
        ("get", "/api/v1/wallet/admin/statements/export/"),
    ):
        r = await client.request(method, url, json={})
        assert r.status_code == 401, (method, url)


# ---------- integration ----------
async def _setup(client, sent_otps) -> dict:
    """An open restaurant, a verified online rider, a customer with an address, an admin."""
    from tests.test_auth import _customer_login
    from tests.test_orders import _open_restaurant_with_menu
    from tests.test_restaurants import _admin_headers

    admin = await _admin_headers(client)
    rider, uid = await _rider_headers(client)
    body = {"vehicle_number": "PY02 AB 1234", "license_number": "PY0220190012345"}
    assert (await client.post("/api/v1/delivery/partners/me/", json=body, headers=rider)).status_code == 201
    await client.post(
        f"/api/v1/delivery/admin/partners/{uid}/verify/", json={"is_verified": True}, headers=admin
    )
    await client.patch("/api/v1/delivery/partners/me/status/", json={"status": "online"}, headers=rider)
    rid, ids, owner = await _open_restaurant_with_menu(client)
    customer = {"Authorization": f"Bearer {(await _customer_login(client, sent_otps))['access']}"}
    r = await client.post("/api/v1/auth/addresses/", json=dict(ADDRESS), headers=customer)
    return {
        "admin": admin,
        "rider": rider,
        "rider_id": uid,
        "owner": owner,
        "rid": rid,
        "ids": ids,
        "customer": customer,
        "aid": r.json()["data"]["id"],
    }


async def _ready_order(client, s: dict, payment_method: str = "cod") -> str:
    """Placed and walked to ready_for_pickup. Online orders are walked in SQL (the restaurant
    can't see them until paid)."""
    order = {
        "restaurant_id": s["rid"],
        "address_id": s["aid"],
        "payment_method": payment_method,
        "items": [{"food_id": str(s["ids"]["dosa"]), "quantity": 1}],
    }
    r = await client.post("/api/v1/orders/", json=order, headers=s["customer"])
    assert r.status_code == 201, r.text
    oid = r.json()["data"]["id"]
    if payment_method == "cod":
        for step in (
            {"status": "accepted", "prep_time_minutes": 10},
            {"status": "preparing"},
            {"status": "ready_for_pickup"},
        ):
            assert (
                await client.patch(f"/api/v1/orders/{oid}/status/", json=step, headers=s["owner"])
            ).status_code == 200
    else:
        async with engine.begin() as conn:
            for step in ("accepted", "preparing", "ready_for_pickup"):
                await conn.execute(
                    text(
                        "UPDATE orders SET status = CAST(:s AS order_status), estimated_prep_minutes = 20"
                        " WHERE id = :o"
                    ),
                    {"s": step, "o": oid},
                )
    return oid


async def _deliver(client, s: dict, payment_method: str = "cod") -> str:
    oid = await _ready_order(client, s, payment_method)
    if payment_method == "online":
        async with engine.begin() as conn:
            await conn.execute(text("UPDATE orders SET payment_status = 'paid' WHERE id = :o"), {"o": oid})
    got = await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=s["rider"])
    assert got.status_code == 200, got.text
    from tests.test_riders import _pick_up

    await _pick_up(client, oid, s["rider"])
    d = await client.post(
        f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=s["rider"]
    )
    assert d.status_code == 200, d.text
    return oid


async def _money(oid: str) -> dict:
    async with engine.connect() as conn:
        row = (
            await conn.execute(
                text("SELECT restaurant_payout, rider_pay, total_amount FROM orders WHERE id = :o"),
                {"o": oid},
            )
        ).one()
    return {"payout": row.restaurant_payout, "rider_pay": row.rider_pay, "total": row.total_amount}


async def _entries() -> list[tuple]:
    async with engine.connect() as conn:
        return (await conn.execute(text("SELECT kind::text, amount FROM wallet_entries ORDER BY id"))).all()


async def _statements(now: datetime) -> list:
    async with SessionLocal() as db:
        return await wallet.make_statements(db, now)


def _wallet_url(s: dict) -> str:
    return f"/api/v1/restaurants/{s['rid']}/wallet/"


@pytest.mark.usefixtures("db_clean")
async def test_cash_order_then_deposit(client, sent_otps):
    s = await _setup(client, sent_otps)
    oid = await _deliver(client, s)
    m = await _money(oid)
    assert m["payout"] > 0 and m["rider_pay"] > 0

    # Posted in #43: restaurant earning, rider trip pay, the cash the rider took at the door.
    rw = (await client.get(_wallet_url(s), headers=s["owner"])).json()["data"]
    assert Decimal(rw["balance"]) == m["payout"] and rw["cash_limit"] is None
    assert [(e["kind"], e["order_id"]) for e in rw["recent"]] == [("earning", oid)]
    assert rw["recent"][0]["order_number"]
    me = (await client.get("/api/v1/delivery/partners/me/wallet/", headers=s["rider"])).json()["data"]
    owed = m["total"] - m["rider_pay"]
    assert Decimal(me["balance"]) == -owed
    assert (Decimal(me["you_owe_app"]), Decimal(me["app_owes_you"])) == (owed, 0)
    assert me["cash_limit"] == "2000.00"
    assert {e["kind"] for e in me["recent"]} == {"rider_earning", "cash_collected"}

    # The admin records the cash the rider handed over: back to what Garuda owes them.
    dep = await client.post(
        "/api/v1/wallet/admin/entries/",
        json={"party": "rider", "party_id": s["rider_id"], "kind": "cash_deposit", "amount": str(m["total"])},
        headers=s["admin"],
    )
    assert dep.status_code == 201, dep.text
    assert dep.json()["data"]["kind"] == "cash_deposit"
    me = (await client.get("/api/v1/delivery/partners/me/wallet/", headers=s["rider"])).json()["data"]
    assert Decimal(me["balance"]) == m["rider_pay"]
    async with engine.connect() as conn:
        audit = (
            await conn.execute(
                text(
                    "SELECT entity_id::text, ip_address FROM admin_audit_logs"
                    " WHERE action = 'wallet.cash_deposit'"
                )
            )
        ).one()
    assert audit[0] == s["rider_id"] and audit[1] is not None

    # Entries are append-only.
    async with engine.connect() as conn:
        with pytest.raises(Exception, match="can't be changed"):
            await conn.execute(text("UPDATE wallet_entries SET amount = 1"))
    async with engine.connect() as conn:
        with pytest.raises(Exception, match="can't be changed"):
            await conn.execute(text("DELETE FROM wallet_entries"))

    # Other roles: 403.
    assert (
        await client.get("/api/v1/delivery/partners/me/wallet/", headers=s["customer"])
    ).status_code == 403
    assert (await client.get(_wallet_url(s), headers=s["rider"])).status_code == 403


@pytest.mark.usefixtures("db_clean")
async def test_online_order_unpaid_is_blocked(client, sent_otps):
    s = await _setup(client, sent_otps)
    oid = await _ready_order(client, s, "online")
    async with engine.begin() as conn:  # handed to the rider while still unpaid
        await conn.execute(
            text("UPDATE delivery_partners SET status = 'on_delivery' WHERE user_id = :u"),
            {"u": s["rider_id"]},
        )
        await conn.execute(
            text("UPDATE orders SET delivery_partner_id = :u, status = 'out_for_delivery' WHERE id = :o"),
            {"u": s["rider_id"], "o": oid},
        )
    deliver = f"/api/v1/delivery/orders/{oid}/deliver/"
    r = await client.post(deliver, json=await _at(oid, "customer"), headers=s["rider"])
    assert r.status_code == 409 and "online payment" in r.json()["error"]["message"]
    assert await _entries() == []

    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET payment_status = 'paid' WHERE id = :o"), {"o": oid})
    assert (
        await client.post(deliver, json=await _at(oid, "customer"), headers=s["rider"])
    ).status_code == 200
    m = await _money(oid)
    me = (await client.get("/api/v1/delivery/partners/me/wallet/", headers=s["rider"])).json()["data"]
    assert Decimal(me["balance"]) == m["rider_pay"]  # no cash collected on an online order


@pytest.mark.usefixtures("db_clean")
async def test_posted_once_and_cancelled_pays_nobody(client, sent_otps):
    s = await _setup(client, sent_otps)
    # Cancelled: nothing posted.
    cancelled = await _ready_order(client, s)
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET status = 'cancelled' WHERE id = :o"), {"o": cancelled})
    assert await _entries() == []

    oid = await _deliver(client, s)
    assert len(await _entries()) == 3
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=s["rider"]
        )
    ).status_code == 409
    # Posting again (a retried hook) is a no-op thanks to the unique (order, kind) index.
    async with SessionLocal() as db:
        await wallet.post_delivery(db, oid)
        await db.commit()
    assert len(await _entries()) == 3


@pytest.mark.usefixtures("db_clean")
async def test_cash_limit(client, sent_otps):
    s = await _setup(client, sent_otps)
    oid = await _deliver(client, s)
    m = await _money(oid)
    holding = m["total"] - m["rider_pay"]
    admin = s["admin"]
    url = "/api/v1/billing/admin/settings/"
    rates = (await client.get(url, headers=admin)).json()["data"]
    assert rates["rider_cash_limit"] == "2000.00"
    rates = {
        **{
            k: rates[k]
            for k in ("minimum_order", "food_gst_percent", "service_gst_percent", "rider_base_pay")
        },
        "rider_base_distance_km": rates["rider_base_distance_km"],
        "rider_per_km": rates["rider_per_km"],
        "slabs": rates["slabs"],
    }
    bad = await client.put(url, json={**rates, "rider_cash_limit": "50001"}, headers=admin)
    assert bad.status_code == 400 and "rider_cash_limit" in bad.json()["error"]["details"]
    put = await client.put(url, json={**rates, "rider_cash_limit": str(holding)}, headers=admin)
    assert put.status_code == 200 and Decimal(put.json()["data"]["rider_cash_limit"]) == holding
    # Leaving it out keeps the current limit (older admin apps).
    kept = await client.put(url, json=rates, headers=admin)
    assert Decimal(kept.json()["data"]["rider_cash_limit"]) == holding

    cod = await _ready_order(client, s)
    board = (await client.get("/api/v1/delivery/orders/available/", headers=s["rider"])).json()["data"]
    assert next(o for o in board if o["id"] == cod)["payment_method"] == "cod"
    r = await client.post(f"/api/v1/delivery/orders/{cod}/accept/", headers=s["rider"])
    assert r.status_code == 409, r.text
    err = r.json()["error"]
    assert err["code"] == "cash_limit" and f"₹{holding:.2f}" in err["message"]

    # Online orders are never blocked.
    online = await _ready_order(client, s, "online")
    async with engine.begin() as conn:
        await conn.execute(text("UPDATE orders SET payment_status = 'paid' WHERE id = :o"), {"o": online})
    assert (
        await client.post(f"/api/v1/delivery/orders/{online}/accept/", headers=s["rider"])
    ).status_code == 200


@pytest.mark.usefixtures("db_clean")
async def test_weekly_statement_and_mark_paid(client, sent_otps):
    s = await _setup(client, sent_otps)
    oid = await _deliver(client, s)
    m = await _money(oid)

    assert await _statements(datetime.now(UTC)) == []  # this week isn't over
    made = await _statements(NEXT_WEEK)  # the rider owes cash: only the restaurant gets one
    assert len(made) == 1
    assert await _statements(NEXT_WEEK) == []  # safe to run twice

    admin = s["admin"]
    rows = (await client.get("/api/v1/wallet/admin/statements/", headers=admin)).json()
    assert rows["meta"]["count"] == 1
    st = rows["data"][0]
    assert (st["party"], st["party_id"], Decimal(st["amount"]), st["paid_at"]) == (
        "restaurant",
        s["rid"],
        m["payout"],
        None,
    )
    assert st["payout_to"] is None  # no UPI or bank account yet
    sid = st["id"]

    # The owner adds a UPI ID and a bank account; the admin sees both (full number) before paying.
    assert (
        (await client.put(f"/api/v1/restaurants/{s['rid']}/upi/", json={"upi_id": "x"}, headers=s["owner"]))
        .json()["error"]["details"]
        .get("upi_id")
    )
    up = await client.put(
        f"/api/v1/restaurants/{s['rid']}/upi/", json={"upi_id": "kitchen@upi"}, headers=s["owner"]
    )
    assert up.json()["data"] == {"upi_id": "kitchen@upi"}
    assert (await client.get(f"/api/v1/restaurants/{s['rid']}/upi/", headers=s["owner"])).json()["data"] == {
        "upi_id": "kitchen@upi"
    }
    bank = {"account_holder_name": "Ravi", "account_number": "123456789012", "ifsc_code": "SBIN0001234"}
    await client.put(f"/api/v1/restaurants/{s['rid']}/bank-account/", json=bank, headers=s["owner"])
    st = (await client.get("/api/v1/wallet/admin/statements/", headers=admin)).json()["data"][0]
    assert st["payout_to"]["upi_id"] == "kitchen@upi" and st["payout_to"]["account_number"] == "123456789012"

    # #113 balances: the restaurant with its bank account (last 4 only there).
    bal = (await client.get("/api/v1/wallet/admin/balances/?party=restaurant", headers=admin)).json()["data"]
    assert bal[0]["bank"]["account_last4"] == "9012" and Decimal(bal[0]["balance"]) == m["payout"]
    riders = (
        await client.get("/api/v1/wallet/admin/balances/?party=rider&search=karth", headers=admin)
    ).json()
    assert riders["meta"]["count"] == 1 and Decimal(riders["data"][0]["balance"]) < 0
    assert riders["data"][0]["bank"]["account_holder_name"] == "Karthik"
    none = (await client.get("/api/v1/wallet/admin/balances/?party=rider&search=zzz", headers=admin)).json()
    assert none["data"] == []

    # #117: reference required; paid once, idempotent; payout entry zeroes the balance.
    pay = f"/api/v1/wallet/admin/statements/{sid}/pay/"
    assert (await client.post(pay, json={"reference": "ab"}, headers=admin)).status_code == 400
    assert (await client.post(pay, json={"reference": "UTR123"}, headers=s["owner"])).status_code == 403
    p = await client.post(pay, json={"reference": "UTR123"}, headers=admin)
    assert p.status_code == 200, p.text
    assert p.json()["data"]["reference"] == "UTR123" and p.json()["data"]["paid_at"]
    again = await client.post(pay, json={"reference": "again"}, headers=admin)
    assert again.json()["data"]["reference"] == "UTR123"
    assert (
        await client.post(
            f"/api/v1/wallet/admin/statements/{uuid4()}/pay/", json={"reference": "UTR1"}, headers=admin
        )
    ).status_code == 404
    rw = (await client.get(_wallet_url(s), headers=s["owner"])).json()["data"]
    assert Decimal(rw["balance"]) == 0
    assert rw["recent"][0]["kind"] == "payout" and rw["recent"][0]["note"] == "UTR123"
    assert rw["statements"][0]["reference"] == "UTR123"
    assert await _statements(NEXT_WEEK + timedelta(days=7)) == []
    async with engine.connect() as conn:
        n = (
            await conn.execute(
                text("SELECT count(*) FROM admin_audit_logs WHERE action = 'wallet.statement_paid'")
            )
        ).scalar()
        with pytest.raises(Exception, match="already paid"):
            await conn.execute(text("UPDATE payout_statements SET paid_at = NULL, reference = NULL"))
    assert n == 1
    paid = (await client.get("/api/v1/wallet/admin/statements/?status=paid", headers=admin)).json()["data"]
    assert [x["id"] for x in paid] == [sid]
    assert (await client.get("/api/v1/wallet/admin/statements/", headers=admin)).json()["data"] == []


@pytest.mark.usefixtures("db_clean")
async def test_rider_debt_carries_forward(client, sent_otps):
    s = await _setup(client, sent_otps)
    oid = await _deliver(client, s)
    m = await _money(oid)
    await _statements(NEXT_WEEK)
    async with engine.begin() as conn:
        await conn.execute(
            text("INSERT INTO wallet_entries (rider_id, kind, amount) VALUES (:u, 'cash_deposit', :a)"),
            {"u": s["rider_id"], "a": m["total"]},
        )
    made = await _statements(NEXT_WEEK)
    assert len(made) == 1
    me = (await client.get("/api/v1/delivery/partners/me/wallet/", headers=s["rider"])).json()["data"]
    assert Decimal(me["statements"][0]["amount"]) == m["rider_pay"]


@pytest.mark.usefixtures("db_clean")
async def test_partner_sees_only_own_wallet_and_statement(client, sent_otps):
    from tests.test_restaurants import _owner_headers

    s = await _setup(client, sent_otps)
    await _deliver(client, s)
    (sid,) = await _statements(NEXT_WEEK)

    detail = await client.get(f"/api/v1/wallet/statements/{sid}/", headers=s["owner"])
    assert detail.status_code == 200 and len(detail.json()["data"]["entries"]) == 1
    other_owner = await _owner_headers(client, 2)
    other_rider, _ = await _rider_headers(client, 2)
    assert (await client.get(f"/api/v1/wallet/statements/{sid}/", headers=other_owner)).status_code == 404
    assert (await client.get(f"/api/v1/wallet/statements/{sid}/", headers=other_rider)).status_code == 404
    assert (await client.get(f"/api/v1/wallet/statements/{sid}/", headers=s["rider"])).status_code == 404
    assert (await client.get(f"/api/v1/wallet/statements/{sid}/", headers=s["customer"])).status_code == 403
    assert (await client.get(_wallet_url(s), headers=other_owner)).status_code == 404
    assert (await client.get(f"/api/v1/restaurants/{s['rid']}/upi/", headers=other_owner)).status_code == 404
    # A rider without a profile has no wallet and can't set a UPI ID.
    assert (await client.get("/api/v1/delivery/partners/me/wallet/", headers=other_rider)).status_code == 404
    assert (
        await client.put(
            "/api/v1/delivery/partners/me/upi/", json={"upi_id": "a.b@okaxis"}, headers=other_rider
        )
    ).status_code == 404
    up = await client.put(
        "/api/v1/delivery/partners/me/upi/", json={"upi_id": "a.b@okaxis"}, headers=s["rider"]
    )
    assert up.json()["data"] == {"upi_id": "a.b@okaxis"}
    assert (await client.get("/api/v1/delivery/partners/me/", headers=s["rider"])).json()["data"][
        "upi_id"
    ] == ("a.b@okaxis")
    bad = await client.put("/api/v1/delivery/partners/me/upi/", json={"upi_id": "nope"}, headers=s["rider"])
    assert bad.status_code == 400 and "upi_id" in bad.json()["error"]["details"]


@pytest.mark.usefixtures("db_clean")
async def test_admin_generate_entries_and_csv(client, sent_otps, monkeypatch):
    s = await _setup(client, sent_otps)
    admin = s["admin"]
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE restaurants SET name = '=Kitchen', upi_id = 'kitchen@upi' WHERE id = :r"),
            {"r": s["rid"]},
        )
    oid = await _deliver(client, s)
    m = await _money(oid)

    # #114 field errors and party checks; admins only.
    entries = "/api/v1/wallet/admin/entries/"
    for body, field in (
        ({"party": "restaurant", "party_id": s["rid"], "kind": "cash_deposit", "amount": "5"}, "kind"),
        ({"party": "rider", "party_id": s["rider_id"], "kind": "cash_deposit", "amount": "-5"}, "amount"),
        ({"party": "rider", "party_id": s["rider_id"], "kind": "adjustment", "amount": "-5"}, "note"),
        (
            {"party": "rider", "party_id": str(uuid4()), "kind": "adjustment", "amount": "5", "note": "x"},
            "party_id",
        ),
        ({"party": "rider", "party_id": s["rider_id"], "kind": "payout", "amount": "5"}, "kind"),
    ):
        r = await client.post(entries, json=body, headers=admin)
        assert r.status_code == 400 and field in r.json()["error"]["details"], (body, r.text)
    adj = {
        "party": "restaurant",
        "party_id": s["rid"],
        "kind": "adjustment",
        "amount": "-50.25",
        "note": "Refund",
    }
    assert (await client.post(entries, json=adj, headers=s["owner"])).status_code == 403
    r = await client.post(entries, json=adj, headers=admin)
    assert r.status_code == 201 and r.json()["data"]["note"] == "Refund"
    rw = (await client.get(_wallet_url(s), headers=s["owner"])).json()["data"]
    assert Decimal(rw["balance"]) == m["payout"] - Decimal("50.25")

    # #116 with the clock a week ahead (as the Monday job would see it); audited; then nothing new.
    gen = "/api/v1/wallet/admin/statements/generate/"
    assert (await client.post(gen, headers=s["owner"])).status_code == 403
    monkeypatch.setattr(wallet, "_now", lambda: NEXT_WEEK)
    g = (await client.post(gen, headers=admin)).json()["data"]
    assert g["created"] == 1 and g["statements"][0]["name"] == "=Kitchen"
    assert (await client.post(gen, headers=admin)).json()["data"] == {"created": 0, "statements": []}

    # #118 CSV: not the envelope; the name is neutralised.
    export = "/api/v1/wallet/admin/statements/export/?status=unpaid"
    assert (await client.get(export, headers=s["owner"])).status_code == 403
    csv = await client.get(export, headers=admin)
    assert csv.status_code == 200 and csv.headers["content-type"].startswith("text/csv")
    assert csv.headers["content-disposition"].startswith('attachment; filename="garuda-statements-')
    lines = csv.text.splitlines()
    assert lines[0].startswith("statement_id,week_ending,party,name,amount,upi_id")
    assert "'=Kitchen," in lines[1] and "kitchen@upi" in lines[1]
    assert str(m["payout"] - Decimal("50.25")) in lines[1]
    async with engine.connect() as conn:
        actions = (
            (
                await conn.execute(
                    text("SELECT action FROM admin_audit_logs WHERE action LIKE 'wallet.%' ORDER BY id")
                )
            )
            .scalars()
            .all()
        )
    assert actions == ["wallet.adjustment", "wallet.statements_generate", "wallet.statements_generate"]

    # Admin lists refuse other roles.
    for url in ("/api/v1/wallet/admin/balances/", "/api/v1/wallet/admin/statements/"):
        assert (await client.get(url, headers=s["rider"])).status_code == 403
    assert (
        await client.put("/api/v1/delivery/partners/me/upi/", json={}, headers=s["owner"])
    ).status_code == 403
    assert (await client.get(f"/api/v1/restaurants/{s['rid']}/upi/", headers=s["rider"])).status_code == 403
