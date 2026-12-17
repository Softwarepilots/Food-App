from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

Title = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
Subtitle = Annotated[str, StringConstraints(strip_whitespace=True, max_length=160)]
# Every name the apps know how to map to an IconData (see core/widgets banner mapping).
IconName = Literal[
    "local_offer",
    "delivery_dining",
    "local_shipping_outlined",
    "storefront_outlined",
    "restaurant_menu",
    "discount",
    "celebration",
    "fastfood",
]
HexColor = Annotated[str, StringConstraints(pattern=r"^#[0-9A-Fa-f]{6}$")]


class BannerOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    title: str
    subtitle: str | None
    icon_name: str
    background_color: str
    image_url: str | None
    sort_order: int
    is_active: bool
    created_at: datetime


class BannerCreateIn(BaseModel):
    title: Title
    subtitle: Subtitle | None = None
    icon_name: IconName = "local_offer"
    background_color: HexColor = "#800020"
    image_url: Annotated[str, StringConstraints(strip_whitespace=True, max_length=2048)] | None = None
    sort_order: Annotated[int, Field(ge=0)] = 0


class BannerPatchIn(BaseModel):
    title: Title | None = None
    subtitle: Subtitle | None = None
    icon_name: IconName | None = None
    background_color: HexColor | None = None
    image_url: Annotated[str, StringConstraints(strip_whitespace=True, max_length=2048)] | None = None
    sort_order: Annotated[int, Field(ge=0)] | None = None
    is_active: bool | None = None


class BannerImageOut(BaseModel):
    url: str
