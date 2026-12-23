"""Earnings periods shared by the rider (#93) and restaurant (#98) Earnings screens.
Pure functions only, so the calendar boundaries are unit-tested without a database."""

from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from typing import Literal

# India has no daylight saving, so a fixed +05:30 is exact and needs no tz database (tzdata on Windows).
IST = timezone(timedelta(hours=5, minutes=30), "Asia/Kolkata")
ZERO = Decimal("0.00")

Period = Literal["today", "week", "month"]


@dataclass(frozen=True)
class EarningsWindow:
    """[start, now) for the chosen period and [previous_start, previous_end) for the one before it.
    All aware datetimes; bucketed on orders.delivered_at."""

    start: datetime
    previous_start: datetime
    previous_end: datetime


def earnings_window(period: Period, now: datetime) -> EarningsWindow:
    """Local (Asia/Kolkata) calendar: today = midnight; week = Monday 00:00; month = the 1st 00:00.
    The previous period is the whole of yesterday / last Mon-Sun week / last calendar month."""
    local = now.astimezone(IST)
    midnight = local.replace(hour=0, minute=0, second=0, microsecond=0)
    if period == "today":
        start = midnight
        previous_start = start - timedelta(days=1)
    elif period == "week":
        start = midnight - timedelta(days=local.weekday())
        previous_start = start - timedelta(days=7)
    else:
        start = midnight.replace(day=1)
        previous_start = (start - timedelta(days=1)).replace(day=1)
    return EarningsWindow(start=start, previous_start=previous_start, previous_end=start)


def last_7_days(now: datetime) -> list[date]:
    """The 7 local dates ending today, oldest first (the Earnings bar chart)."""
    today = now.astimezone(IST).date()
    return [today - timedelta(days=n) for n in range(6, -1, -1)]


def day_start(d: date) -> datetime:
    """Local midnight at the start of `d`, as an aware datetime."""
    return datetime.combine(d, datetime.min.time(), IST)


def change_percent(total: Decimal, previous: Decimal) -> float | None:
    """vs the previous period, 2 dp; None when there is nothing to compare with."""
    if previous == 0:
        return None
    return round(float((total - previous) * 100 / previous), 2)


def money(v: Decimal | None) -> Decimal:
    """Rupees to 2 dp; None (an empty SUM) is 0.00."""
    return (v or ZERO).quantize(Decimal("0.01"))
