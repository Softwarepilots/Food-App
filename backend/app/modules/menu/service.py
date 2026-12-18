from collections import defaultdict
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFound
from app.core.responses import Page
from app.modules.auth.models import User
from app.modules.menu import repository as repo
from app.modules.menu.models import Food
from app.modules.menu.schemas import (
    AddonOut,
    FoodCreateIn,
    FoodOut,
    FoodReviewOut,
    MenuCategoryOut,
    MenuOut,
    OwnerFoodOut,
    PricingOut,
    VariantOut,
)
from app.modules.restaurants import repository as restaurants_repo


async def _owned_restaurant_id(db: AsyncSession, owner: User, restaurant_id: UUID) -> UUID:
    # 404 (never 403) when the restaurant isn't this owner's, so ids don't leak.
    r = await restaurants_repo.by_owner(db, owner.id)
    if r is None or r.id != restaurant_id:
        raise NotFound("Restaurant not found.")
    return r.id


async def owner_foods(db: AsyncSession, owner: User, restaurant_id: UUID) -> list[OwnerFoodOut]:
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    return [OwnerFoodOut.model_validate(f) for f in await repo.foods_of(db, rid)]


async def create_food(db: AsyncSession, owner: User, restaurant_id: UUID, body: FoodCreateIn) -> OwnerFoodOut:
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    # is_available/is_in_stock true, gst_rate 5, discount 0, sort_order 0 come from DB defaults.
    # A new dish is visible to customers straight away.
    data = body.model_dump()
    data["description"] = data["description"] or None  # "" from the app is stored as NULL
    food = Food(restaurant_id=rid, **data)
    db.add(food)
    await db.commit()
    await db.refresh(food)
    return OwnerFoodOut.model_validate(food)


async def set_availability(
    db: AsyncSession, owner: User, restaurant_id: UUID, food_id: UUID, value: bool
) -> OwnerFoodOut:
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    food = await repo.food_in(db, rid, food_id)
    if food is None:
        raise NotFound("Dish not found.")
    # Unavailable dishes stay listed for customers but can't be ordered (is_orderable=false).
    food.is_available = value
    await db.commit()
    await db.refresh(food)  # picks up updated_at from the foods_updated_at trigger
    return OwnerFoodOut.model_validate(food)


# ---------- customer menu (C10) ----------
_PRICING_COLUMNS = ("unit_price", "discount_amount", "price_after_discount", "gst_amount", "final_price")


async def customer_menu(db: AsyncSession, restaurant_id: UUID) -> MenuOut:
    """#19: the full menu, grouped by menu category (NULL category -> uncategorized).
    Four queries for the whole menu (categories, foods+pricing, variants, add-ons), not one per dish."""
    if not await restaurants_repo.is_listed(db, restaurant_id):
        raise NotFound("Restaurant not found.")

    foods = await repo.menu_foods(db, restaurant_id)
    ids = [f["id"] for f in foods]
    variants: dict[UUID, list[dict]] = defaultdict(list)
    addons: dict[UUID, list[AddonOut]] = defaultdict(list)
    if ids:
        for v in await repo.variants_of(db, ids):
            variants[v.pop("food_id")].append(v)
        for a in await repo.addons_of(db, ids):
            addons[a.pop("food_id")].append(AddonOut(**a))

    def food_out(f: dict) -> FoodOut:
        orderable = f["is_available"] and f["is_in_stock"]
        return FoodOut(
            id=f["id"],
            category=f["category_id"],
            name=f["name"],
            description=f["description"],
            image_url=f["image_url"],
            primary_image_url=f["image_url"],  # dishes have one image today
            food_type=f["food_type"],
            base_price=f["base_price"],
            gst_rate=f["gst_rate"],
            pricing=PricingOut(gst_rate=f["gst_rate"], **{k: f[k] for k in _PRICING_COLUMNS}),
            is_available=f["is_available"],
            is_in_stock=f["is_in_stock"],
            is_bestseller=f["is_bestseller"],
            is_orderable=orderable,
            calories=f["calories"],
            preparation_time_minutes=f["preparation_time_minutes"],
            average_rating=f["average_rating"],
            total_reviews=f["total_reviews"],
            # A variant can be ordered only when its dish can be.
            variants=[
                VariantOut(**v, is_orderable=orderable and v["is_available"] and v["is_in_stock"])
                for v in variants[f["id"]]
            ],
            addons=addons[f["id"]],
        )

    by_category: dict[UUID | None, list[FoodOut]] = defaultdict(list)
    for f in foods:
        by_category[f["category_id"]].append(food_out(f))
    return MenuOut(
        restaurant_id=restaurant_id,
        categories=[
            MenuCategoryOut(**c, foods=by_category[c["id"]])
            for c in await repo.menu_categories(db, restaurant_id)
        ],
        uncategorized=by_category[None],
    )


async def food_reviews(db: AsyncSession, food_id: UUID, page: Page) -> tuple[list[FoodReviewOut], int]:
    """#20: a dish's reviews. Dishes of unlisted restaurants (or unknown ids) give 404, like #19."""
    if not await repo.food_is_listed(db, food_id):
        raise NotFound("Dish not found.")
    rows, total = await repo.food_reviews(db, food_id, page.offset, page.page_size)
    return [FoodReviewOut(**r) for r in rows], total
