from datetime import UTC, date, datetime, time, timedelta, timezone
from decimal import Decimal
from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints, model_validator

# Fixed offset: India has no DST, and ZoneInfo needs tzdata (absent on Windows).
IST = timezone(timedelta(hours=5, minutes=30))
City = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]
Rate = Annotated[Decimal, Field(ge=0, max_digits=8, decimal_places=2)]  # shifts.rate_* numeric(8,2)


class ShiftOut(BaseModel):
    """`Shift` in docs/api-db/README.md section 2.7."""

    id: UUID
    date: date
    start_time: time
    end_time: time
    rate_min_per_hour: Decimal
    rate_max_per_hour: Decimal
    is_peak: bool
    capacity: int
    booked_count: int
    is_full: bool
    is_booked_by_me: bool


class ShiftCreateIn(BaseModel):
    """Admin: open a gig slot (#74). Date and times are Karaikal wall-clock."""

    # Never null: UNIQUE (city, shift_date, start_time) would not catch duplicates with a NULL city.
    city: City = "Karaikal"
    date: date
    start_time: time
    end_time: time
    rate_min_per_hour: Rate
    rate_max_per_hour: Rate
    is_peak: bool = False
    capacity: Annotated[int, Field(gt=0, le=1000)]

    @model_validator(mode="after")
    def _checks(self) -> "ShiftCreateIn":
        # Mirrors shifts_time_order / shifts_rate_order so the app gets a readable message.
        if self.end_time <= self.start_time:
            raise ValueError("End time must be after start time.")
        if self.rate_max_per_hour < self.rate_min_per_hour:
            raise ValueError("Maximum rate can't be lower than the minimum rate.")
        if datetime.combine(self.date, self.start_time, IST) <= datetime.now(UTC):
            raise ValueError("A gig must start in the future.")
        return self
