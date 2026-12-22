"""Rider gigs: P1-P4."""

from uuid import uuid4

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.gigs.schemas import ShiftCreateIn
from tests.test_riders import _rider_headers

SHIFTS = "/api/v1/delivery/shifts/"
ADMIN_SHIFTS = "/api/v1/delivery/admin/shifts/"
GIG = {
    "date": "2099-01-01",
    "start_time": "11:00",
    "end_time": "13:00",
    "rate_min_per_hour": "80",
    "rate_max_per_hour": "120",
    "capacity": 5,
}


async def test_gig_routes_need_a_token(client):
    assert (await client.get(SHIFTS)).status_code == 401


async def test_admin_gig_routes_need_a_token(client):
    assert (await client.get(ADMIN_SHIFTS)).status_code == 401
    assert (await client.post(ADMIN_SHIFTS, json=GIG)).status_code == 401


@pytest.mark.parametrize(
    "bad",
    [
        {"end_time": "11:00"},
        {"rate_max_per_hour": "79"},
        {"date": "2020-01-01"},
        {"capacity": 0},
        {"city": "  "},
    ],
)
def test_gig_rules(bad):
    ShiftCreateIn(**GIG)
    with pytest.raises(ValidationError):
        ShiftCreateIn(**GIG | bad)


@pytest.mark.usefixtures("db_clean")
async def test_admin_creates_a_gig(client):
    from tests.test_restaurants import _admin_headers, _owner_headers

    admin = await _admin_headers(client)
    made = await client.post(ADMIN_SHIFTS, json=GIG, headers=admin)
    assert made.status_code == 201 and made.json()["data"]["booked_count"] == 0
    assert (await client.post(ADMIN_SHIFTS, json=GIG, headers=admin)).status_code == 409
    listed = (await client.get(ADMIN_SHIFTS, headers=admin)).json()
    assert [s["id"] for s in listed["data"]] == [made.json()["data"]["id"]]
    owner = await _owner_headers(client)
    assert (await client.post(ADMIN_SHIFTS, json=GIG, headers=owner)).status_code == 403


async def _slot(conn, start: str, *, capacity: int = 1, days: int = 1):
    return (
        await conn.execute(
            text(
                "INSERT INTO shifts (shift_date, start_time, end_time, rate_min_per_hour, rate_max_per_hour,"
                " is_peak, capacity) VALUES ((now() AT TIME ZONE 'Asia/Kolkata')::date + :d,"
                " CAST(:s AS time), CAST(:s AS time) + interval '2 hours', 80, 120, true, :c) RETURNING id"
            ),
            {"d": days, "s": start, "c": capacity},
        )
    ).scalar()


@pytest.mark.usefixtures("db_clean")
async def test_book_and_cancel_gigs(client):
    from tests.test_restaurants import _admin_headers, _owner_headers

    admin = await _admin_headers(client)
    body = {"vehicle_number": "PY02 AB 1234", "license_number": "PY0220190012345"}
    riders = []
    for n in (1, 2, 3):
        headers, uid = await _rider_headers(client, n)
        await client.post("/api/v1/delivery/partners/me/", json=body, headers=headers)
        if n < 3:  # rider 3 stays unverified
            await client.post(
                f"/api/v1/delivery/admin/partners/{uid}/verify/", json={"is_verified": True}, headers=admin
            )
        riders.append(headers)
    r1, r2, r3 = riders
    async with engine.begin() as conn:
        lunch = await _slot(conn, "11:00")
        dinner = await _slot(conn, "19:00", capacity=5)
        old = await _slot(conn, "11:00", days=-1)  # already over: never listed

    # P1: upcoming only, soonest first, with is_booked_by_me.
    r = (await client.get(SHIFTS, headers=r1)).json()
    assert [s["id"] for s in r["data"]] == [str(lunch), str(dinner)] and r["meta"]["count"] == 2
    assert r["data"][0]["start_time"] == "11:00:00" and r["data"][0]["is_booked_by_me"] is False

    def book(sid, headers):
        return client.post(f"{SHIFTS}{sid}/book/", headers=headers)

    def cancel(sid, headers):
        return client.post(f"{SHIFTS}{sid}/cancel/", headers=headers)

    # P3: unverified 403; book; again 409; someone else on a full slot 409; past slot 409; unknown 404.
    assert (await book(lunch, r3)).status_code == 403
    b = (await book(lunch, r1)).json()["data"]
    assert (b["booked_count"], b["is_full"], b["is_booked_by_me"]) == (1, True, True)
    assert (await book(lunch, r1)).status_code == 409
    assert (await book(lunch, r2)).status_code == 409
    assert (await book(old, r1)).status_code == 409
    assert (await book(uuid4(), r1)).status_code == 404

    # P2: only my active bookings.
    assert [s["id"] for s in (await client.get(f"{SHIFTS}mine/", headers=r1)).json()["data"]] == [str(lunch)]
    assert (await client.get(f"{SHIFTS}mine/", headers=r2)).json()["data"] == []

    # P4: not mine 404; cancel frees the place (trigger), then rider 2 can take it.
    assert (await cancel(lunch, r2)).status_code == 404
    c = (await cancel(lunch, r1)).json()["data"]
    assert (c["booked_count"], c["is_booked_by_me"]) == (0, False)
    assert (await client.get(f"{SHIFTS}mine/", headers=r1)).json()["data"] == []
    assert (await book(lunch, r2)).status_code == 200
    async with engine.connect() as conn:
        rows = (
            await conn.execute(
                text(
                    "SELECT status::text, cancelled_at IS NOT NULL FROM shift_bookings"
                    " WHERE shift_id = :s ORDER BY booked_at"
                ),
                {"s": lunch},
            )
        ).all()
    assert [tuple(x) for x in rows] == [("cancelled", True), ("booked", False)]
    assert (await client.get(SHIFTS, headers=await _owner_headers(client))).status_code == 403
