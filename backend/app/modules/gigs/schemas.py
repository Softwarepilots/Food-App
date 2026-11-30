from datetime import date, time
from decimal import Decimal
from uuid import UUID

from pydantic import BaseModel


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
