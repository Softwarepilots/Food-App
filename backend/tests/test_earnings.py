"""#93 GET /delivery/partners/me/earnings/: period windows (pure) and the endpoint."""

from datetime import UTC, date, datetime, timedelta
from decimal import Decimal

import pytest
from sqlalchemy import text

from app.core.database import engine
from app.modules.riders.service import IST, change_percent, earnings_window, last_7_days

# Wed 23 Dec 2026, 00:30 IST == Tue 22 Dec 19:00 UTC: the local date is what counts.
NOW = datetime(2026, 12, 22, 19, 0, tzinfo=UTC)


def _ist(y, m, d) -> datetime:
    return datetime(y, m, d, tzinfo=IST)


def test_today_window_uses_local_midnight():
    w = earnings_window("today", NOW)
    assert w.start == _ist(2026, 12, 23)
    assert (w.previous_start, w.previous_end) == (_ist(2026, 12, 22), _ist(2026, 12, 23))
    assert w.start.astimezone(UTC) == datetime(2026, 12, 22, 18, 30, tzinfo=UTC)


def test_week_window_starts_monday():
    w = earnings_window("week", NOW)
    assert w.start == _ist(2026, 12, 21)  # Monday
    assert (w.previous_start, w.previous_end) == (_ist(2026, 12, 14), _ist(2026, 12, 21))
    # On a Monday the week starts that same midnight.
    monday = datetime(2026, 12, 21, 10, 0, tzinfo=IST)
    assert earnings_window("week", monday).start == _ist(2026, 12, 21)


def test_month_window_and_previous_month():
    w = earnings_window("month", NOW)
    assert (w.start, w.previous_start, w.previous_end) == (
        _ist(2026, 12, 1),
        _ist(2026, 11, 1),
        _ist(2026, 12, 1),
    )
    jan = earnings_window("month", datetime(2027, 1, 15, tzinfo=IST))
    assert (jan.start, jan.previous_start) == (_ist(2027, 1, 1), _ist(2026, 12, 1))
    mar = earnings_window("month", datetime(2027, 3, 1, 0, 0, tzinfo=IST))
    assert (mar.start, mar.previous_start) == (_ist(2027, 3, 1), _ist(2027, 2, 1))


def test_last_7_days_oldest_first_ending_local_today():
    days = last_7_days(NOW)
    assert len(days) == 7 and days[-1] == date(2026, 12, 23) and days[0] == date(2026, 12, 17)


def test_change_percent():
    assert change_percent(Decimal("850.00"), Decimal("760.00")) == 11.84
    assert change_percent(Decimal("0.00"), Decimal("100.00")) == -100.0
    assert change_percent(Decimal("50.00"), Decimal("0.00")) is None


async def test_earnings_needs_a_rider_token(client):
    assert (await client.get("/api/v1/delivery/partners/me/earnings/")).status_code == 401


@pytest.mark.usefixtures("db_clean")
async def test_earnings_endpoint(client, sent_otps):
    from tests.test_restaurants import _owner_headers
    from tests.test_riders import _rider_headers
    from tests.test_tracking import _out_for_delivery

    url = "/api/v1/delivery/partners/me/earnings/"
    nobody, _ = await _rider_headers(client, 7)
    assert (await client.get(url, headers=nobody)).status_code == 404  # no profile yet
    assert (await client.get(url, headers=await _owner_headers(client, 7))).status_code == 403

    oid, _customer, _owner, r1, _r2 = await _out_for_delivery(client, sent_otps)
    bad = await client.get(url, params={"period": "year"}, headers=r1)
    assert bad.status_code == 400 and "period" in bad.json()["error"]["details"]

    empty = (await client.get(url, headers=r1)).json()["data"]
    assert (empty["total"], empty["deliveries"], empty["change_percent"]) == ("0.00", 0, None)
    assert len(empty["daily"]) == 7

    await client.post(f"/api/v1/delivery/orders/{oid}/accept/", headers=r1)
    from tests.test_riders import _at, _pick_up

    await _pick_up(client, oid, r1)
    assert (
        await client.post(
            f"/api/v1/delivery/orders/{oid}/deliver/", json=await _at(oid, "customer"), headers=r1
        )
    ).status_code == 200
    async with engine.begin() as conn:
        # The rider's pay frozen by #24 (0011): base pay, as the drop is inside the base distance.
        fee = await conn.scalar(text("SELECT rider_pay FROM orders WHERE id = :o"), {"o": oid})
    assert fee == Decimal("20.00")

    for period in ("today", "week", "month"):
        e = (await client.get(url, params={"period": period}, headers=r1)).json()["data"]
        assert e["period"] == period
        assert (Decimal(e["total"]), Decimal(e["delivery_fees"]), e["deliveries"]) == (fee, fee, 1)
        assert (e["incentives"], e["tips"], e["previous_total"]) == ("0.00", "0.00", "0.00")
    today = datetime.now(UTC).astimezone(IST).date()
    daily = e["daily"]
    assert daily[-1]["date"] == today.isoformat() and Decimal(daily[-1]["amount"]) == fee
    assert daily[0]["date"] == (today - timedelta(days=6)).isoformat() and daily[0]["deliveries"] == 0
