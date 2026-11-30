from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, StringConstraints

VehicleType = Literal["bicycle", "motorcycle", "scooter", "car"]
PartnerStatus = Literal["offline", "online", "on_delivery"]


# Non-blank like the delivery_partners CHECKs; stored upper-case so admins compare like with like.
DocNumber = Annotated[
    str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=1, max_length=30)
]


class PartnerCreateIn(BaseModel):
    """#38 D4 Setup. Status, verification and ratings come from DB defaults (offline, unverified)."""

    vehicle_type: VehicleType = "motorcycle"
    vehicle_number: DocNumber
    license_number: DocNumber


class PartnerStatusPatch(BaseModel):
    """#39. `on_delivery` is set only by accepting an order (#41), never by the rider."""

    status: Literal["online", "offline"]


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
