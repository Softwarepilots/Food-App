from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator

Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]


class AddressIn(BaseModel):
    label: Literal["home", "work", "other"] = "home"
    address_line1: Text
    address_line2: Annotated[str, StringConstraints(strip_whitespace=True, max_length=200)] | None = None
    city: Text
    state: Text
    pincode: Annotated[str, StringConstraints(pattern=r"^[0-9]{4,10}$")]
    latitude: Annotated[Decimal, Field(ge=-90, le=90)] | None = None
    longitude: Annotated[Decimal, Field(ge=-180, le=180)] | None = None
    is_default: bool = False

    @model_validator(mode="after")
    def _no_placeholder_location(self) -> "AddressIn":
        # N19: with no map picker the app sends 0,0, a real point in the Atlantic. Store "unknown"
        # (NULL) instead, as the addresses schema intends; a later delivery-radius check skips it.
        if self.latitude == 0 and self.longitude == 0:
            self.latitude = self.longitude = None
        return self


class AddressPatch(BaseModel):
    # The app only sends is_default; the rest are optional for a future edit screen.
    label: Literal["home", "work", "other"] | None = None
    address_line1: Text | None = None
    address_line2: str | None = None
    city: Text | None = None
    state: Text | None = None
    pincode: Annotated[str, StringConstraints(pattern=r"^[0-9]{4,10}$")] | None = None
    is_default: bool | None = None


class AddressOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    label: str
    address_line1: str
    address_line2: str | None
    city: str
    state: str
    pincode: str
    latitude: Decimal | None
    longitude: Decimal | None
    is_default: bool
    created_at: datetime


class PlaceOut(BaseModel):
    """#122: address parts for a map point, the same shape the apps pre-fill Add Address with.
    Every field stays editable in the app; nothing here is stored."""

    title: str  # short name for the pin / Home pill: the locality or village, else the road
    house_number: str | None
    area: str  # road and locality, e.g. "Bharathiar Road, Thalatheru"
    city: str
    state: str
    pincode: str  # 6 digits or ""
