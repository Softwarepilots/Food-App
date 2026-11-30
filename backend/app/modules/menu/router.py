from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.menu import service
from app.modules.menu.schemas import FoodAvailabilityPatch, FoodCreateIn

router = APIRouter(tags=["menu"])
owner_only = require_role("restaurant_owner")
customer_only = require_role("customer")

# TODO: remaining endpoints from docs/api-db/README.md section 2.4:


@router.get("/menu/restaurants/{restaurant_id}/foods/")
async def owner_foods(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#21: R8 Menu. All the owner's dishes, including switched-off ones. Another owner's id gives 404."""
    return ok(await service.owner_foods(db, owner, restaurant_id))


@router.post("/menu/restaurants/{restaurant_id}/foods/", status_code=201)
async def create_food(
    restaurant_id: UUID,
    body: FoodCreateIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#22: R9 Add Dish. Inserts one foods row; price must be > 0. Another owner's id gives 404."""
    return ok(await service.create_food(db, owner, restaurant_id, body))


@router.patch("/menu/restaurants/{restaurant_id}/foods/{food_id}/availability/")
async def patch_availability(
    restaurant_id: UUID,
    food_id: UUID,
    body: FoodAvailabilityPatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#23: R8 dish on/off switch. The dish must belong to the path's restaurant, else 404."""
    return ok(await service.set_availability(db, owner, restaurant_id, food_id, body.is_available))


@router.get("/menu/restaurants/{restaurant_id}/menu/")
async def customer_menu(
    restaurant_id: UUID, _: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#19: C10 full menu with pricing, variants and add-ons. Unlisted restaurants give 404."""
    return ok(await service.customer_menu(db, restaurant_id))


@router.get("/menu/foods/{food_id}/reviews/")
async def food_reviews(
    food_id: UUID,
    request: Request,
    page: Page = Depends(page_params),
    _: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#20: C11 Food Details "Ratings & Reviews", newest first, paged."""
    rows, total = await service.food_reviews(db, food_id, page)
    return ok(rows, page_meta(request, page, total))
