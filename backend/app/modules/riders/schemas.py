from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, BeforeValidator, Field, StringConstraints


def _compact(v: object) -> object:
    return "".join(v.split()) if isinstance(v, str) else v


VehicleType = Literal["bicycle", "motorcycle", "scooter", "car"]
PartnerStatus = Literal["offline", "online", "on_delivery"]


# Non-blank like the delivery_partners CHECKs; stored upper-case so admins compare like with like.
DocNumber = Annotated[
    str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=30)
]


# The files and bank account riders give on Setup (migration 0004).
RiderDocumentType = Literal["aadhaar", "voter_id", "pan_card", "driving_licence", "selfie"]


class RiderDocumentOut(BaseModel):
    """`RiderDocument` in docs/api-db/README.md section 2.7. No link: the rider only needs to see
    what is uploaded."""

    document_type: RiderDocumentType
    original_filename: str | None
    content_type: str
    file_size_bytes: int
    updated_at: datetime


class BankAccountIn(BaseModel):
    """#60. Mirrors the rider_bank_accounts CHECKs. Spaces are dropped (passbooks print groups)."""

    account_number: Annotated[str, BeforeValidator(_compact), StringConstraints(pattern=r"^[0-9]{9,18}$")]
    ifsc_code: Annotated[
        str,
        BeforeValidator(_compact),
        StringConstraints(to_upper=True, pattern=r"^[A-Za-z]{4}0[A-Za-z0-9]{6}$"),
    ]


class BankAccountOut(BaseModel):
    """Never the full number: only enough for the rider to recognise the account."""

    account_last4: str
    ifsc_code: str


class PartnerCreateIn(BaseModel):
    """#38 D4 Setup. Status, verification and ratings come from DB defaults (offline, unverified)."""

    vehicle_type: VehicleType = "motorcycle"
    vehicle_number: DocNumber
    license_number: DocNumber


class PartnerStatusPatch(BaseModel):
    """#39. `on_delivery` is set only by accepting an order (#41), never by the rider."""

    status: Literal["online", "offline"]


class RiderHereIn(BaseModel):
    """#124 / #43: the phone's GPS fix when the rider taps Arrived / Delivered."""

    latitude: Annotated[Decimal, Field(ge=-90, le=90)]
    longitude: Annotated[Decimal, Field(ge=-180, le=180)]


class PickupIn(BaseModel):
    """#125. Matches the orders_pickup_code_format CHECK (4 digits)."""

    code: Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^[0-9]{4}$")]


class LocationIn(BaseModel):
    """#70. Bounds match the delivery_partner_locations CHECKs, so a bad point is a field error."""

    latitude: Annotated[Decimal, Field(ge=-90, le=90)]
    longitude: Annotated[Decimal, Field(ge=-180, le=180)]
    heading: Annotated[Decimal, Field(ge=0, lt=360)] | None = None


class LocationOut(BaseModel):
    order_id: UUID  # the delivery this point was shared with
    recorded_at: datetime


class PartnerOut(BaseModel):
    """`Partner` in docs/api-db/README.md section 2.7."""

    user_id: UUID
    vehicle_type: VehicleType
    vehicle_number: str
    license_number: str
    status: PartnerStatus
    is_verified: bool
    rating_avg: Decimal
    total_deliveries: int
    upi_id: str | None = None  # optional payout UPI ID (#120, migration 0012)


# ---------- admin (A7) ----------
class AdminPartnerOut(BaseModel):
    """#50/#51 row. No licence number (N5): the list is for verifying, not for copying IDs."""

    user_id: UUID
    full_name: str
    phone_number: str | None
    vehicle_type: VehicleType
    vehicle_number: str
    status: PartnerStatus
    is_verified: bool
    total_deliveries: int
    rating_avg: Decimal


class PartnerVerifyIn(BaseModel):
    is_verified: bool


class AdminRiderDocumentOut(RiderDocumentOut):
    """Signed links that expire after SIGNED_URL_SECONDS (null if Storage couldn't sign); never store them."""

    file_url: str | None
    download_url: str | None  # same link, but the browser saves the file instead of showing it


class AdminRiderKycOut(BaseModel):
    """#61: what an admin checks before verifying (#51)."""

    license_number: str
    account_number: str | None  # in full: admins pay this account. Null for riders from before #60
    ifsc_code: str | None
    documents: list[AdminRiderDocumentOut]


# ---------- earnings (#93) ----------
EarningsPeriod = Literal["today", "week", "month"]


class EarningsDayOut(BaseModel):
    date: date  # local (Asia/Kolkata) calendar day
    amount: Decimal
    deliveries: int


class EarningsOut(BaseModel):
    """#93 D-Earnings. total = delivery_fees + incentives + tips."""

    period: EarningsPeriod
    total: Decimal
    deliveries: int
    delivery_fees: Decimal
    incentives: Decimal
    tips: Decimal
    previous_total: Decimal
    change_percent: float | None  # vs previous_total; null when that is 0
    daily: list[EarningsDayOut]  # always 7: the last 7 local days ending today, oldest first
