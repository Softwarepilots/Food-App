from datetime import date, datetime, time
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import (
    AwareDatetime,
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    StringConstraints,
    TypeAdapter,
    field_validator,
    model_validator,
)

from app.modules.riders.schemas import BankAccountIn


def _upper_or_none(v: object) -> object:
    # The app sends "" for an empty optional GST field; the DB CHECK would reject "".
    if isinstance(v, str):
        v = v.strip().upper()
        return v or None
    return v


Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
# Same patterns as the restaurants CHECK constraints, so the app gets field errors, not a generic 400.
Pan = Annotated[str, BeforeValidator(_upper_or_none), StringConstraints(pattern=r"^[A-Z]{5}[0-9]{4}[A-Z]$")]
Fssai = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^[0-9]{14}$")]
Gst = Annotated[
    Annotated[str, StringConstraints(pattern=r"^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][0-9]Z[A-Z0-9]$")] | None,
    BeforeValidator(_upper_or_none),
]

DisplayStatus = Literal["pending", "rejected", "open", "closed"]


class RestaurantCreateIn(BaseModel):
    name: Text
    description: Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] | None = None
    address_line: Text
    city: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
    # Extra decimals are fine: the numeric(9,6) column rounds to 6 places (~0.1 m).
    latitude: Annotated[Decimal, Field(ge=-90, le=90)]
    longitude: Annotated[Decimal, Field(ge=-180, le=180)]
    pan_number: Pan
    fssai_number: Fssai
    shop_license_number: Text
    gst_number: Gst = None


class OwnerRestaurantOut(BaseModel):
    """OwnerRestaurant in docs/api-db/README.md section 2.6."""

    id: UUID
    name: str
    cover_image_url: str | None
    address_line: str
    city: str
    # The pin riders and customers see (#71); R10 Settings opens its map here (#72).
    latitude: Decimal
    longitude: Decimal
    average_rating: Decimal
    total_reviews: int
    is_active: bool
    is_accepting_orders: bool
    approval_status: str
    display_status: DisplayStatus
    # #106: km from the restaurant that #13 lists it within; null = no limit.
    delivery_radius_km: float | None
    # 0019: Temporary Closure / Busy Mode end times (#133); null when not paused (or already over).
    closed_until: datetime | None = None
    busy_until: datetime | None = None


class RestaurantLocationPatch(BaseModel):
    """#72: move the restaurant's address and map pin (R10 Settings). Same rules as #32."""

    address_line: Text
    city: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
    latitude: Annotated[Decimal, Field(ge=-90, le=90)]
    longitude: Annotated[Decimal, Field(ge=-180, le=180)]


class RestaurantStatusPatch(BaseModel):
    """#34 request body: the only field the owner may flip from this endpoint."""

    is_accepting_orders: bool


# ---------- earnings (#98) ----------
EarningsPeriod = Literal["today", "week", "month"]


class RestaurantEarningsDayOut(BaseModel):
    date: date  # local (Asia/Kolkata) calendar day
    amount: Decimal  # payout that day (see RestaurantEarningsOut)
    orders: int


class RestaurantEarningsOut(BaseModel):
    """#98 R-Earnings over delivered orders. total = payout = each order's frozen restaurant_payout
    (item total + packing - restaurant offer - commission - GST on commission, migration 0011); older
    orders: subtotal - subtotal x the current commission rate."""

    period: EarningsPeriod
    total: Decimal
    sales: Decimal  # food subtotal (no delivery fee, tax or coupon discount)
    # frozen commission + its GST; older orders: subtotal x restaurants.commission_rate_percent
    commission: Decimal
    completed_orders: int
    previous_total: Decimal
    change_percent: float | None  # vs previous_total; null when that is 0
    daily: list[RestaurantEarningsDayOut]  # always 7: the last 7 local days ending today, oldest first


# ---------- analytics (#102) ----------
AnalyticsRange = Literal["7d", "30d", "90d"]


class AnalyticsBucketOut(BaseModel):
    start_date: date  # local day; for 90d the Monday of the week
    orders: int
    earnings: Decimal  # payout, as #98


class RestaurantAnalyticsOut(BaseModel):
    """#102 R-Analytics. Delivered orders only; earnings = payout (same formula as #98)."""

    range: AnalyticsRange
    total_orders: int
    previous_total_orders: int
    orders_change_percent: float | None
    earnings: Decimal
    previous_earnings: Decimal
    earnings_change_percent: float | None
    buckets: list[AnalyticsBucketOut]  # oldest first: 7 / 30 daily, or 13 weekly


# ---------- payouts (#103-#105) ----------
def _blank_to_none(v: object) -> object:
    if isinstance(v, str):
        return v.strip() or None
    return v


class RestaurantBankAccountIn(BankAccountIn):
    """#104. The rider's #60 rules (and the same CHECKs on restaurant_bank_accounts), plus the
    holder's name and an optional bank name."""

    account_holder_name: Annotated[
        str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)
    ]
    bank_name: Annotated[
        Annotated[str, StringConstraints(max_length=100)] | None, BeforeValidator(_blank_to_none)
    ] = None


class RestaurantBankAccountOut(BaseModel):
    """#103/#104. Never the full number: only enough for the owner to recognise the account."""

    account_holder_name: str
    account_last4: str
    ifsc_code: str
    bank_name: str | None
    updated_at: datetime


class PayoutRowOut(BaseModel):
    """#105: one delivered order's share. An earnings ledger, not money actually paid out."""

    order_id: UUID
    order_number: str
    delivered_at: datetime
    sales: Decimal  # item total (subtotal)
    commission: Decimal  # commission + its GST; older orders: subtotal x the current rate
    commission_gst: Decimal | None  # null on orders placed before migration 0011
    restaurant_discount: Decimal  # the restaurant's own offer on this order ("0.00" if none)
    payout: Decimal  # orders.restaurant_payout; older orders: sales - commission


class DeliveryRadiusPatch(BaseModel):
    """#106. Required key; null removes the limit. Mirrors restaurants_delivery_radius_range."""

    delivery_radius_km: Annotated[Decimal, Field(ge=1, le=30, decimal_places=1)] | None


class DashboardOut(BaseModel):
    """#33 response: today's figures from the restaurant_today_stats view ("today" = Asia/Kolkata)."""

    restaurant_name: str
    display_status: DisplayStatus
    today_orders_count: int
    pending_orders_count: int
    completed_orders_count: int
    cancellation_rate_percent: Decimal
    rating: Decimal
    today_sales: Decimal
    average_order_value: Decimal


class BusinessHoursEntry(BaseModel):
    """One weekday row of business_hours (#35 response item, #36 request item)."""

    day_of_week: Annotated[int, Field(ge=0, le=6)]  # 0 = Monday, same as Python's date.weekday()
    opening_time: time
    closing_time: time
    is_closed: bool = False

    @model_validator(mode="after")
    def _open_day_needs_a_span(self) -> "BusinessHoursEntry":
        # Mirrors the business_hours_order CHECK so the app gets a field error, not a vague 400.
        # Overnight hours (18:00 -> 02:00) are allowed; only equal times are invalid.
        if not self.is_closed and self.opening_time == self.closing_time:
            raise ValueError("Opening and closing time can't be the same.")
        return self


class BusinessHoursIn(BaseModel):
    """#36 request: the whole week, replaced at once."""

    entries: Annotated[list[BusinessHoursEntry], Field(min_length=7, max_length=7)]

    @field_validator("entries")
    @classmethod
    def _each_day_once(cls, v: list[BusinessHoursEntry]) -> list[BusinessHoursEntry]:
        if sorted(e.day_of_week for e in v) != list(range(7)):
            raise ValueError("Send each weekday (0-6) exactly once.")
        return v


# ---------- meal slots, special days, pause (migration 0019) ----------
SLOT_NAMES = ("Breakfast", "Lunch", "Evening", "Dinner")
MIDNIGHT = time(0)


def _span_ok(opening: time, closing: time) -> bool:
    # Mirrors the 0019 CHECKs: closing after opening, or 00:00 = until midnight.
    return closing > opening or (closing == MIDNIGHT and opening != MIDNIGHT)


class HourSlot(BaseModel):
    """One meal slot (#128/#129): 0 Breakfast, 1 Lunch, 2 Evening, 3 Dinner. Same every open day."""

    slot: Annotated[int, Field(ge=0, le=3)]
    opening_time: time
    closing_time: time  # 00:00 = until midnight
    is_enabled: bool = True

    @model_validator(mode="after")
    def _closing_after_opening(self) -> "HourSlot":
        if not _span_ok(self.opening_time, self.closing_time):
            raise ValueError(f"{SLOT_NAMES[self.slot]}: closing time must be after opening time.")
        return self


class HourSlotOut(HourSlot):
    name: str


class ScheduleIn(BaseModel):
    """#129: the open weekdays (0 = Monday) and all 4 slots, replaced at once."""

    open_days: Annotated[list[Annotated[int, Field(ge=0, le=6)]], Field(max_length=7)]
    slots: Annotated[list[HourSlot], Field(min_length=4, max_length=4)]

    @field_validator("open_days")
    @classmethod
    def _days_once(cls, v: list[int]) -> list[int]:
        if len(set(v)) != len(v):
            raise ValueError("Send each weekday once.")
        return sorted(v)

    @field_validator("slots")
    @classmethod
    def _slots_once(cls, v: list[HourSlot]) -> list[HourSlot]:
        if sorted(x.slot for x in v) != [0, 1, 2, 3]:
            raise ValueError("Send each slot (0-3) exactly once.")
        if not any(x.is_enabled for x in v):
            raise ValueError("Turn on at least one time slot.")
        return sorted(v, key=lambda x: x.slot)


class ScheduleOut(BaseModel):
    """#128. `uses_slots` false = the restaurant still runs on per-day hours (#35); `slots` are then
    the suggested defaults and `open_days` the days #35 has open."""

    uses_slots: bool
    open_days: list[int]
    slots: list[HourSlotOut]


class SpecialDayIn(BaseModel):
    """#131: a holiday (is_closed) or special timings for one date."""

    is_closed: bool = True
    opening_time: time | None = None
    closing_time: time | None = None
    note: Annotated[str, StringConstraints(strip_whitespace=True, max_length=80)] | None = None

    @model_validator(mode="after")
    def _open_day_needs_hours(self) -> "SpecialDayIn":
        if self.is_closed:
            self.opening_time = self.closing_time = None
        elif self.opening_time is None or self.closing_time is None:
            raise ValueError("Set the opening and closing time for this date.")
        elif not _span_ok(self.opening_time, self.closing_time):
            raise ValueError("Closing time must be after opening time.")
        if self.note == "":
            self.note = None
        return self


class SpecialDayOut(SpecialDayIn):
    day: date


class PausePatch(BaseModel):
    """#133. Send either key (or both); null ends it. `busy_minutes`: Busy Mode for that long;
    `closed_until`: Temporary Closure until then (at most 90 days ahead)."""

    busy_minutes: Annotated[int, Field(ge=5, le=240)] | None = None
    closed_until: AwareDatetime | None = None

    @model_validator(mode="after")
    def _something(self) -> "PausePatch":
        if not self.model_fields_set & {"busy_minutes", "closed_until"}:
            raise ValueError("Send busy_minutes or closed_until.")
        return self


ApprovalStatus = Literal["pending", "approved", "rejected"]


class AdminRestaurantOut(BaseModel):
    """#45-#47 A5 table row."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    name: str
    city: str
    approval_status: ApprovalStatus
    is_active: bool
    is_accepting_orders: bool
    rejection_reason: str | None
    commission_rate_percent: Decimal
    packing_charge: Decimal  # added to every order's bill, taxed as food (migration 0011)
    created_at: datetime


class RestaurantRejectIn(BaseModel):
    # Mirrors restaurants_rejection_has_reason (non-blank), so the app gets a field error.
    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]


class CommissionPatchIn(BaseModel):
    """#63 admin: A9 Restaurants table "Commission %" (and packing charge) edit."""

    commission_rate_percent: Annotated[Decimal, Field(ge=0, le=100)]
    # Optional: left out = unchanged. Per order, before the restaurant offer and GST.
    packing_charge: Annotated[Decimal, Field(ge=0, le=500, decimal_places=2)] | None = None


class TopRestaurantOut(BaseModel):
    """A1 Dashboard "Top Performing Partners" table row."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    name: str
    owner_phone: str
    cuisine_tags: list[str]
    city: str
    average_rating: Decimal
    commission_rate_percent: Decimal
    completed_orders: int
    is_active: bool


# ---------- customer browse (C5): #13, #14, #17, #18 ----------
class CategoryOut(BaseModel):
    """#14 row, and the `categories[]` of a card."""

    id: UUID
    slug: str
    name: str
    icon_url: str | None


class AdminCategoryOut(CategoryOut):
    """#86/#87 row: `selected` = this restaurant is linked to the category."""

    selected: bool


CategoryName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=60)]


class HomeCategoryOut(CategoryOut):
    """#88-#92 admin row: a Home category with its order and how many restaurants an admin linked."""

    sort_order: int
    restaurant_count: int


class HomeCategoryIn(BaseModel):
    """#89. The slug is derived from the name."""

    name: CategoryName
    sort_order: int | None = Field(default=None, ge=0, le=1000)


class HomeCategoryPatch(BaseModel):
    """#90. Only sent fields change; the slug stays (links and filters use it)."""

    name: CategoryName | None = None
    sort_order: int | None = Field(default=None, ge=0, le=1000)


class RestaurantCategoriesIn(BaseModel):
    """#87: the full set of categories for the restaurant (replaces the old set)."""

    category_ids: list[UUID] = Field(default_factory=list, max_length=20)


class RestaurantImageOut(BaseModel):
    id: UUID
    image_url: str
    is_primary: bool


class RestaurantCardOut(BaseModel):
    """RestaurantCard in docs/api-db/README.md section 2.3."""

    id: UUID
    name: str
    cover_image_url: str | None
    primary_image_url: str | None
    images: list[RestaurantImageOut]
    cuisine_tags: list[str]
    categories: list[CategoryOut]
    address_line: str
    city: str
    avg_prep_time_minutes: int
    average_rating: Decimal
    total_reviews: int
    display_status: DisplayStatus
    is_open_now: bool
    distance_km: Decimal | None
    is_favorite: bool


class RestaurantDetailOut(RestaurantCardOut):
    """#15: the card plus what the detail page adds. Days with no business_hours row are closed."""

    description: str | None
    delivery_radius_km: Decimal | None  # null = no limit (#106)
    business_hours: list[BusinessHoursEntry]


class FavoriteOut(BaseModel):
    is_favorite: bool


# ---------- restaurant documents (FSSAI / PAN / GSTIN) ----------
DocumentType = Literal["fssai_license", "pan_card", "gstin_certificate"]

# Validators per type, the same patterns as restaurant_documents_number_format (and restaurants' columns).
DOCUMENT_NUMBER: dict[str, TypeAdapter] = {
    "fssai_license": TypeAdapter(Fssai),
    "pan_card": TypeAdapter(Pan),
    "gstin_certificate": TypeAdapter(Gst),
}


class DocumentApproveIn(BaseModel):
    """#56. `updated_at` is the value the admin's screen showed, so a file that was replaced
    in the meantime can't be approved unseen."""

    updated_at: AwareDatetime


class DocumentRejectIn(DocumentApproveIn, RestaurantRejectIn):
    """#57: the same plus the required reason (restaurant_documents_rejection_has_reason)."""


class RestaurantDocumentOut(BaseModel):
    """RestaurantDocument in docs/api-db/README.md section 2.6. `file_url` is a signed link that
    expires after SIGNED_URL_SECONDS (null if Storage couldn't sign it); never store it."""

    id: UUID
    document_type: DocumentType
    document_number: str
    original_filename: str | None
    content_type: str
    file_size_bytes: int
    expiry_date: date | None
    verification_status: Literal["pending", "approved", "rejected"]
    rejection_reason: str | None
    reviewed_at: datetime | None
    created_at: datetime
    updated_at: datetime
    file_url: str | None
    download_url: str | None  # same link, but the browser saves the file instead of showing it
