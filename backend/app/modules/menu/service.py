import uuid
from collections import defaultdict
from decimal import Decimal
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import Conflict, NotFound, ValidationFailed
from app.core.responses import Page
from app.core.storage import upload_image
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.menu import repository as repo
from app.modules.menu.models import Food
from app.modules.menu.schemas import (
    AddonOut,
    AdminFoodIn,
    AdminFoodOut,
    AdminFoodPatch,
    AdminMenuOut,
    CategoryCreateIn,
    CategoryOut,
    FoodCreateIn,
    FoodOut,
    FoodReviewOut,
    MenuCategoryOut,
    MenuOut,
    OwnerFoodOut,
    OwnerFoodPatch,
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


async def update_food(
    db: AsyncSession, owner: User, restaurant_id: UUID, food_id: UUID, body: OwnerFoodPatch
) -> OwnerFoodOut:
    """#126: the owner edits one of their own dishes (else 404). Customers see the change on
    their next #19 read; nothing is cached server-side."""
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    food = await repo.food_in(db, rid, food_id)
    if food is None:
        raise NotFound("Dish not found.")
    changes = body.model_dump(exclude_unset=True)
    # `null` only clears the description; for the other fields it means "leave as is".
    changes = {k: v for k, v in changes.items() if v is not None or k == "description"}
    if "description" in changes:
        changes["description"] = changes["description"] or None
    # An admin-set discount (#81) must stay below the price (foods_discount_below_price).
    if changes.get("base_price", food.base_price) <= food.discount_amount:
        raise ValidationFailed(
            "The price must be more than this dish's discount.",
            {"base_price": [f"Must be more than the discount of {food.discount_amount}."]},
        )
    for field, value in changes.items():
        setattr(food, field, value)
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


# ---------- dish photos (#83 admin, #85 owner) ----------
FOOD_IMAGE_BUCKET = "foods"
_EXT = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif"}


async def _store_food_image(food: Food, content: bytes, content_type: str) -> str:
    # A new object name each time, so phones and CDNs never show a cached old photo.
    # ponytail: the replaced object stays in the bucket; add a cleanup job if storage grows.
    path = f"{food.restaurant_id}/{food.id}-{uuid.uuid4().hex[:8]}.{_EXT.get(content_type, 'img')}"
    return await upload_image(FOOD_IMAGE_BUCKET, path, content, content_type)


async def owner_food_image(
    db: AsyncSession, owner: User, restaurant_id: UUID, food_id: UUID, content: bytes, content_type: str
) -> OwnerFoodOut:
    """#85: the owner sets the photo of one of their own dishes (else 404)."""
    rid = await _owned_restaurant_id(db, owner, restaurant_id)
    food = await repo.food_in(db, rid, food_id)
    if food is None:
        raise NotFound("Dish not found.")
    food.image_url = await _store_food_image(food, content, content_type)
    await db.commit()
    await db.refresh(food)
    return OwnerFoodOut.model_validate(food)


# ---------- admin menu management (A12): #79-#84 ----------
def _audit(
    admin: User, action: str, food_id: UUID | None, ip: str | None, old=None, new=None
) -> AdminAuditLog:
    return AdminAuditLog(
        admin_id=admin.id,
        action=action,
        entity_type="food",
        entity_id=food_id,
        old_values=old,
        new_values=new,
        ip_address=ip,
    )


def _plain(values: dict) -> dict:
    # JSONB can't hold Decimal/UUID directly.
    return {k: (str(v) if isinstance(v, Decimal | UUID) else v) for k, v in values.items()}


async def _restaurant(db: AsyncSession, restaurant_id: UUID):
    restaurant = await restaurants_repo.by_id(db, restaurant_id)
    if restaurant is None:
        raise NotFound("Restaurant not found.")
    return restaurant


async def _admin_food(db: AsyncSession, food_id: UUID) -> Food:
    food = await repo.food_by_id(db, food_id)
    if food is None:
        raise NotFound("Dish not found.")
    return food


async def _check_category(db: AsyncSession, restaurant_id: UUID, category_id: UUID | None) -> None:
    if category_id is not None and not await repo.category_in(db, restaurant_id, category_id):
        raise ValidationFailed(
            "That category isn't on this restaurant's menu.", {"category_id": ["Unknown category."]}
        )


async def admin_menu(db: AsyncSession, restaurant_id: UUID) -> AdminMenuOut:
    """#79: any restaurant (approved or not), every dish."""
    restaurant = await _restaurant(db, restaurant_id)
    categories = await repo.menu_categories(db, restaurant_id)
    foods = await repo.foods_of(db, restaurant_id)
    return AdminMenuOut(
        restaurant_id=restaurant.id,
        restaurant_name=restaurant.name,
        categories=[CategoryOut(**c) for c in categories],
        foods=[AdminFoodOut.model_validate(f) for f in foods],
    )


async def admin_create_food(
    db: AsyncSession, admin: User, restaurant_id: UUID, body: AdminFoodIn, ip: str | None
) -> AdminFoodOut:
    """#80."""
    await _restaurant(db, restaurant_id)
    await _check_category(db, restaurant_id, body.category_id)
    data = body.model_dump()
    data["description"] = data["description"] or None
    food = Food(restaurant_id=restaurant_id, **data)
    db.add(food)
    await db.flush()
    db.add(
        _audit(
            admin, "food.create", food.id, ip, new=_plain({"name": food.name, "restaurant_id": restaurant_id})
        )
    )
    await db.commit()
    await db.refresh(food)
    return AdminFoodOut.model_validate(food)


async def admin_update_food(
    db: AsyncSession, admin: User, food_id: UUID, body: AdminFoodPatch, ip: str | None
) -> AdminFoodOut:
    """#81: partial update; discount must stay below the (new or saved) price."""
    food = await _admin_food(db, food_id)
    changes = body.model_dump(exclude_unset=True)
    # `null` only makes sense for category (and description: clears it); ignore it elsewhere.
    changes = {k: v for k, v in changes.items() if v is not None or k in ("category_id", "description")}
    if "category_id" in changes:
        await _check_category(db, food.restaurant_id, changes["category_id"])
    if "description" in changes:
        changes["description"] = changes["description"] or None
    price = changes.get("base_price", food.base_price)
    discount = changes.get("discount_amount", food.discount_amount)
    if discount >= price:
        raise ValidationFailed(
            "The discount must be less than the price.",
            {"discount_amount": ["Must be less than the price."]},
        )
    old = _plain({k: getattr(food, k) for k in changes})
    for field, value in changes.items():
        setattr(food, field, value)
    db.add(_audit(admin, "food.update", food.id, ip, old=old, new=_plain(changes)))
    await db.commit()
    await db.refresh(food)
    return AdminFoodOut.model_validate(food)


async def admin_delete_food(db: AsyncSession, admin: User, food_id: UUID, ip: str | None) -> None:
    """#82: past orders keep their copied names and prices (order_items.food_id becomes NULL);
    the dish's variants, add-ons and reviews go with it."""
    food = await _admin_food(db, food_id)
    db.add(
        _audit(
            admin,
            "food.delete",
            food.id,
            ip,
            old=_plain({"name": food.name, "restaurant_id": food.restaurant_id}),
        )
    )
    await db.delete(food)
    await db.commit()


async def admin_food_image(
    db: AsyncSession, admin: User, food_id: UUID, content: bytes, content_type: str, ip: str | None
) -> AdminFoodOut:
    """#83: upload to the public `foods` bucket and point the dish at it."""
    food = await _admin_food(db, food_id)
    old = food.image_url
    food.image_url = await _store_food_image(food, content, content_type)
    db.add(
        _audit(admin, "food.image", food.id, ip, old={"image_url": old}, new={"image_url": food.image_url})
    )
    await db.commit()
    await db.refresh(food)
    return AdminFoodOut.model_validate(food)


async def admin_create_category(
    db: AsyncSession, admin: User, restaurant_id: UUID, body: CategoryCreateIn, ip: str | None
) -> CategoryOut:
    """#84."""
    await _restaurant(db, restaurant_id)
    if await repo.category_named(db, restaurant_id, body.name):
        raise Conflict("This restaurant already has a category with that name.")
    row = await repo.insert_category(db, restaurant_id, body.name)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="menu_category.create",
            entity_type="menu_category",
            entity_id=row["id"],
            new_values={"name": body.name, "restaurant_id": str(restaurant_id)},
            ip_address=ip,
        )
    )
    await db.commit()
    return CategoryOut(**row)
