from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator

FoodType = Literal["veg", "non_veg", "egg", "vegan"]


class FoodCreateIn(BaseModel):
    """#22 Add Dish. Mirrors the foods CHECKs (non-blank name, base_price > 0) so the app
    gets field errors instead of a generic 400. Everything else comes from DB defaults."""

    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
    # numeric(10,2): at most 8 digits before the point, 2 after.
    base_price: Annotated[Decimal, Field(gt=0, max_digits=10, decimal_places=2)]
    food_type: FoodType = "veg"
    description: Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] | None = None


class OwnerFoodPatch(BaseModel):
    """#126 Edit Dish. Only the fields sent change; the rules match #22 (and the foods CHECKs).
    `description: null` or "" clears it."""

    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)] | None = None
    base_price: Annotated[Decimal, Field(gt=0, max_digits=10, decimal_places=2)] | None = None
    food_type: FoodType | None = None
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


# ---------- admin menu management (A12): #79-#84 ----------
DishName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
DishText = Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)]
# numeric(10,2) money; numeric(5,2) GST matching the foods CHECKs.
Money = Annotated[Decimal, Field(ge=0, max_digits=10, decimal_places=2)]
GstRate = Annotated[Decimal, Field(ge=0, le=28, max_digits=5, decimal_places=2)]


class AdminFoodIn(BaseModel):
    """#80. Same rules as the foods CHECKs, so the admin app gets field errors."""

    name: DishName
    base_price: Annotated[Decimal, Field(gt=0, max_digits=10, decimal_places=2)]
    discount_amount: Money = Decimal("0")
    gst_rate: GstRate = Decimal("5")
    food_type: FoodType = "veg"
    description: DishText | None = None
    category_id: UUID | None = None
    is_available: bool = True
    is_bestseller: bool = False

    @model_validator(mode="after")
    def _discount_below_price(self) -> "AdminFoodIn":
        if self.discount_amount >= self.base_price:
            raise ValueError("discount_amount must be less than base_price")
        return self


class AdminFoodPatch(BaseModel):
    """#81. Only the fields sent change; `category_id: null` moves the dish out of its category.
    The discount-below-price rule is checked in the service against the saved values."""

    name: DishName | None = None
    base_price: Annotated[Decimal, Field(gt=0, max_digits=10, decimal_places=2)] | None = None
    discount_amount: Money | None = None
    gst_rate: GstRate | None = None
    food_type: FoodType | None = None
    description: DishText | None = None
    category_id: UUID | None = None
    is_available: bool | None = None
    is_in_stock: bool | None = None
    is_bestseller: bool | None = None


class AdminFoodOut(BaseModel):
    """`AdminFood`: every editable `foods` column for the A12 menu screen."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    restaurant_id: UUID
    category_id: UUID | None
    name: str
    description: str | None
    image_url: str | None
    food_type: FoodType
    base_price: Decimal
    discount_amount: Decimal
    gst_rate: Decimal
    is_available: bool
    is_in_stock: bool
    is_bestseller: bool
    sort_order: int
    average_rating: Decimal
    total_reviews: int
    updated_at: datetime


class CategoryOut(BaseModel):
    id: UUID
    name: str
    sort_order: int


class AdminMenuOut(BaseModel):
    """#79: the restaurant's categories and every dish (available or not)."""

    restaurant_id: UUID
    restaurant_name: str
    categories: list[CategoryOut]
    foods: list[AdminFoodOut]


class CategoryCreateIn(BaseModel):
    """#84. menu_categories is UNIQUE (restaurant_id, name)."""

    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
