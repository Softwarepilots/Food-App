"""Migration 0019: meal slots (#128/#129), holidays and special timings (#130-#132), Temporary
Closure and Busy Mode (#133), all enforced by restaurant_is_open_now."""

from datetime import UTC, datetime, time, timedelta
from zoneinfo import ZoneInfo

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app.core.database import engine
from app.modules.restaurants.schemas import HourSlot, PausePatch, ScheduleIn, SpecialDayIn
from tests.test_restaurants import BODY, _owner_headers

IST = ZoneInfo("Asia/Kolkata")


def _slot(i: int, o: str, c: str, on: bool = True) -> dict:
    return {"slot": i, "opening_time": o, "closing_time": c, "is_enabled": on}


def _now_ist() -> datetime:
    now = datetime.now(IST)
    if now.hour in (0, 1, 22, 23):
        pytest.skip("slot windows around now need an hour either side inside the day")
    return now


def _around_now() -> tuple[str, str]:
    h = _now_ist().hour
    return f"{h - 1:02d}:00", f"{h + 1:02d}:00"


def _not_now() -> tuple[str, str]:
    h = _now_ist().hour
    return ("02:00", "03:00") if h >= 12 else ("20:00", "21:00")


def _week(first: tuple[str, str]) -> list[dict]:
    # Only the first slot is on; the others are valid but off.
    return [
        _slot(0, *first),
        _slot(1, "11:30", "15:30", on=False),
        _slot(2, "15:30", "19:00", on=False),
        _slot(3, "19:00", "00:00", on=False),
    ]


async def _open_restaurant(client) -> tuple[dict, str]:
    h = await _owner_headers(client)
    rid = (await client.post("/api/v1/restaurants/", json=BODY, headers=h)).json()["data"]["id"]
    async with engine.begin() as conn:
        await conn.execute(
            text(
                "UPDATE restaurants SET approval_status = 'approved', is_accepting_orders = true"
                " WHERE id = :id"
            ),
            {"id": rid},
        )
    return h, rid


async def _status(client, h: dict) -> str:
    return (await client.get("/api/v1/restaurants/mine/", headers=h)).json()["data"][0]["display_status"]


# ---------- unit ----------
def test_slot_and_day_rules():
    assert HourSlot(slot=3, opening_time=time(19), closing_time=time(0)).closing_time == time(0)  # midnight
    with pytest.raises(ValidationError, match="Dinner: closing time must be after opening"):
        HourSlot(slot=3, opening_time=time(19), closing_time=time(18))
    with pytest.raises(ValidationError, match="at least one time slot"):
        ScheduleIn(open_days=[0], slots=[_slot(i, "07:00", "08:00", on=False) for i in range(4)])
    with pytest.raises(ValidationError, match="exactly once"):
        ScheduleIn(open_days=[0], slots=[_slot(0, "07:00", "08:00") for _ in range(4)])
    with pytest.raises(ValidationError, match="opening and closing time"):
        SpecialDayIn(is_closed=False, opening_time=time(9))
    holiday = SpecialDayIn(is_closed=True, opening_time=time(9), closing_time=time(10), note="")
    assert (holiday.opening_time, holiday.note) == (None, None)
    with pytest.raises(ValidationError, match="busy_minutes or closed_until"):
        PausePatch()
    assert PausePatch(busy_minutes=None).model_fields_set == {"busy_minutes"}


# ---------- integration ----------
@pytest.mark.usefixtures("db_clean")
async def test_meal_slots_decide_open_and_closed(client):
    h, rid = await _open_restaurant(client)
    url = f"/api/v1/restaurants/{rid}/schedule/"

    first = (await client.get(url, headers=h)).json()["data"]
    assert first["uses_slots"] is False and first["open_days"] == list(range(7))
    assert [s["name"] for s in first["slots"]] == ["Breakfast", "Lunch", "Evening", "Dinner"]

    everyday = list(range(7))
    r = await client.put(url, json={"open_days": everyday, "slots": _week(_around_now())}, headers=h)
    assert r.status_code == 200, r.text
    assert r.json()["data"]["uses_slots"] is True
    assert await _status(client, h) == "open"

    # Outside every enabled slot: closed.
    await client.put(url, json={"open_days": everyday, "slots": _week(_not_now())}, headers=h)
    assert await _status(client, h) == "closed"

    # Inside the slot but today isn't an open day: closed.
    today = _now_ist().weekday()
    others = [d for d in everyday if d != today]
    await client.put(url, json={"open_days": others, "slots": _week(_around_now())}, headers=h)
    assert await _status(client, h) == "closed"

    # business_hours keeps each day's span for older apps: first opening -> midnight (Dinner 00:00).
    slots = _week(_around_now())
    slots[3]["is_enabled"] = True
    await client.put(url, json={"open_days": everyday, "slots": slots}, headers=h)
    hours = (await client.get(f"/api/v1/restaurants/{rid}/business-hours/", headers=h)).json()["data"]
    assert (hours[0]["opening_time"], hours[0]["closing_time"]) == (f"{_around_now()[0]}:00", "00:00:00")

    # Saving per-day hours from an older app switches slots off again.
    week = [{"day_of_week": d, "opening_time": "00:30", "closing_time": "23:30"} for d in range(7)]
    assert (
        await client.put(f"/api/v1/restaurants/{rid}/business-hours/", json={"entries": week}, headers=h)
    ).status_code == 200
    assert (await client.get(url, headers=h)).json()["data"]["uses_slots"] is False
    assert await _status(client, h) == "open"

    bad = {"open_days": everyday, "slots": [_slot(i, "07:00", "08:00", on=False) for i in range(4)]}
    assert (await client.put(url, json=bad, headers=h)).status_code == 400
    other = await _owner_headers(client, 2)
    assert (await client.get(url, headers=other)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_holiday_and_special_timings_replace_the_day(client):
    h, rid = await _open_restaurant(client)
    today = _now_ist().date()
    base = f"/api/v1/restaurants/{rid}/special-days/"
    # Open all day with per-day hours, so only the special day can close it.
    week = [{"day_of_week": d, "opening_time": "00:30", "closing_time": "23:30"} for d in range(7)]
    await client.put(f"/api/v1/restaurants/{rid}/business-hours/", json={"entries": week}, headers=h)
    assert await _status(client, h) == "open"

    r = await client.put(f"{base}{today}/", json={"is_closed": True, "note": "Pongal"}, headers=h)
    assert r.status_code == 200, r.text
    assert r.json()["data"] == {
        "day": str(today),
        "is_closed": True,
        "opening_time": None,
        "closing_time": None,
        "note": "Pongal",
    }
    assert await _status(client, h) == "closed"

    # Special timings for today that don't include now: still closed; ones that do: open.
    o, c = _not_now()
    await client.put(
        f"{base}{today}/", json={"is_closed": False, "opening_time": o, "closing_time": c}, headers=h
    )
    assert await _status(client, h) == "closed"
    o, c = _around_now()
    await client.put(
        f"{base}{today}/", json={"is_closed": False, "opening_time": o, "closing_time": c}, headers=h
    )
    assert await _status(client, h) == "open"

    later = today + timedelta(days=3)
    await client.put(f"{base}{later}/", json={"is_closed": True}, headers=h)
    listed = (await client.get(base, headers=h)).json()["data"]
    assert [x["day"] for x in listed] == [str(today), str(later)]

    assert (await client.delete(f"{base}{later}/", headers=h)).status_code == 200
    assert (await client.delete(f"{base}{later}/", headers=h)).status_code == 404
    yesterday = today - timedelta(days=1)
    assert (await client.put(f"{base}{yesterday}/", json={"is_closed": True}, headers=h)).status_code == 400
    other = await _owner_headers(client, 2)
    assert (await client.put(f"{base}{today}/", json={"is_closed": True}, headers=other)).status_code == 404


@pytest.mark.usefixtures("db_clean")
async def test_busy_mode_and_temporary_closure_stop_orders(client):
    h, rid = await _open_restaurant(client)
    week = [{"day_of_week": d, "opening_time": "00:30", "closing_time": "23:30"} for d in range(7)]
    await client.put(f"/api/v1/restaurants/{rid}/business-hours/", json={"entries": week}, headers=h)
    _now_ist()
    url = f"/api/v1/restaurants/{rid}/pause/"

    r = await client.patch(url, json={"busy_minutes": 30}, headers=h)
    assert r.status_code == 200, r.text
    data = r.json()["data"]
    assert data["display_status"] == "closed" and data["busy_until"] is not None
    r = await client.patch(url, json={"busy_minutes": None}, headers=h)
    assert r.json()["data"]["display_status"] == "open" and r.json()["data"]["busy_until"] is None

    until = (datetime.now(UTC) + timedelta(days=2)).isoformat()
    data = (await client.patch(url, json={"closed_until": until}, headers=h)).json()["data"]
    assert data["display_status"] == "closed" and data["closed_until"] is not None
    # A closure that already ran out reads as none and doesn't block.
    async with engine.begin() as conn:
        await conn.execute(
            text("UPDATE restaurants SET closed_until = now() - interval '1 minute' WHERE id = :id"),
            {"id": rid},
        )
    mine = (await client.get("/api/v1/restaurants/mine/", headers=h)).json()["data"][0]
    assert mine["display_status"] == "open" and mine["closed_until"] is None

    past = (datetime.now(UTC) - timedelta(hours=1)).isoformat()
    too_far = (datetime.now(UTC) + timedelta(days=91)).isoformat()
    assert (await client.patch(url, json={"closed_until": past}, headers=h)).status_code == 400
    assert (await client.patch(url, json={"closed_until": too_far}, headers=h)).status_code == 400
    assert (await client.patch(url, json={}, headers=h)).status_code == 400
    other = await _owner_headers(client, 2)
    assert (await client.patch(url, json={"busy_minutes": 15}, headers=other)).status_code == 404
