from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

FoodType = Literal["veg", "non_veg", "egg", "vegan"]


class FoodCreateIn(BaseModel):
    """#22 Add Dish. Mirrors the foods CHECKs (non-blank name, base_price > 0) so the app
    gets field errors instead of a generic 400. Everything else comes from DB defaults."""

    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
    # numeric(10,2): at most 8 digits before the point, 2 after.
    base_price: Annotated[Decimal, Field(gt=0, max_digits=10, decimal_places=2)]
    food_type: FoodType = "veg"
    description: Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] | None = None


class OwnerFoodOut(BaseModel):
    """#21/#23 owner view: the `foods` columns R8 shows. Pricing, variants and add-ons
    come with the customer menu (#19)."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    name: str
    description: str | None
    image_url: str | None
    food_type: FoodType
    base_price: Decimal
    gst_rate: Decimal
    is_available: bool
    is_in_stock: bool
    is_bestseller: bool
    average_rating: Decimal
    total_reviews: int
    sort_order: int


class FoodAvailabilityPatch(BaseModel):
    is_available: bool


# ---------- customer menu (C10): #19 ----------
class PricingOut(BaseModel):
    """One row of the food_pricing view: GST is charged on the price after discount."""

    unit_price: Decimal
    discount_amount: Decimal
    price_after_discount: Decimal
    gst_rate: Decimal
    gst_amount: Decimal
    final_price: Decimal


class VariantOut(BaseModel):
    id: UUID
    name: str
    price: Decimal
    is_default: bool
    is_available: bool
    is_in_stock: bool
    is_orderable: bool


class AddonOut(BaseModel):
    id: UUID
    name: str
    price: Decimal
    is_available: bool
    max_quantity: int


class FoodOut(BaseModel):
    """`Food` in docs/api-db/README.md section 2.4 (customer view)."""

    id: UUID
    category: UUID | None
    name: str
    description: str | None
    image_url: str | None
    primary_image_url: str | None
    food_type: FoodType
    base_price: Decimal
    gst_rate: Decimal
    pricing: PricingOut
    is_available: bool
    is_in_stock: bool
    is_bestseller: bool
    is_orderable: bool
    calories: int | None
    preparation_time_minutes: int | None
    average_rating: Decimal
    total_reviews: int
    variants: list[VariantOut]
    addons: list[AddonOut]


class MenuCategoryOut(BaseModel):
    id: UUID
    name: str
    sort_order: int
    foods: list[FoodOut]


class MenuOut(BaseModel):
    restaurant_id: UUID
    categories: list[MenuCategoryOut]
    uncategorized: list[FoodOut]


class FoodReviewOut(BaseModel):
    """#20 row. Only the reviewer's name is shown, never their phone or email."""

    id: UUID
    user_name: str
    rating: int
    comment: str
    created_at: datetime
