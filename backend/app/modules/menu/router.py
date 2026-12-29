from uuid import UUID

from fastapi import APIRouter, Depends, File, Request, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.menu import service
from app.modules.menu.schemas import (
    AdminFoodIn,
    AdminFoodPatch,
    CategoryCreateIn,
    FoodAvailabilityPatch,
    FoodCreateIn,
    OwnerFoodPatch,
)

router = APIRouter(tags=["menu"])
owner_only = require_role("restaurant_owner")
customer_only = require_role("customer")
admin_only = require_role("admin")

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


@router.patch("/menu/restaurants/{restaurant_id}/foods/{food_id}/")
async def update_food(
    restaurant_id: UUID,
    food_id: UUID,
    body: OwnerFoodPatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#126: R9 Edit Dish (name, price, type, description; only the fields sent change).
    The dish must belong to the path's restaurant, else 404."""
    return ok(await service.update_food(db, owner, restaurant_id, food_id, body))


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


@router.post("/menu/restaurants/{restaurant_id}/foods/{food_id}/image/")
async def owner_food_image(
    restaurant_id: UUID,
    food_id: UUID,
    file: UploadFile = File(...),
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#85: R8 dish photo (multipart `file`, PNG/JPEG/WEBP/GIF up to 5 MB). Another owner's
    dish gives 404."""
    content = await file.read()
    return ok(
        await service.owner_food_image(
            db, owner, restaurant_id, food_id, content, file.content_type or "application/octet-stream"
        )
    )


# ---------- admin: A12 Food Menus ----------
@router.get("/menu/admin/restaurants/{restaurant_id}/foods/")
async def admin_menu(restaurant_id: UUID, _: User = Depends(admin_only), db: AsyncSession = Depends(get_db)):
    """#79: a restaurant's categories and every dish, for the admin menu editor."""
    return ok(await service.admin_menu(db, restaurant_id))


@router.post("/menu/admin/restaurants/{restaurant_id}/foods/", status_code=201)
async def admin_create_food(
    restaurant_id: UUID,
    body: AdminFoodIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#80: add a dish to any restaurant (audited)."""
    return ok(await service.admin_create_food(db, admin, restaurant_id, body, client_ip(request)))


@router.patch("/menu/admin/foods/{food_id}/")
async def admin_update_food(
    food_id: UUID,
    body: AdminFoodPatch,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#81: edit a dish (only the fields sent change; audited)."""
    return ok(await service.admin_update_food(db, admin, food_id, body, client_ip(request)))


@router.delete("/menu/admin/foods/{food_id}/")
async def admin_delete_food(
    food_id: UUID, request: Request, admin: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    """#82: delete a dish (audited). Past orders keep their own copy of name and price."""
    await service.admin_delete_food(db, admin, food_id, client_ip(request))
    return ok(None)


@router.post("/menu/admin/foods/{food_id}/image/")
async def admin_food_image(
    food_id: UUID,
    request: Request,
    file: UploadFile = File(...),
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#83: upload or replace a dish photo (multipart `file`, up to 5 MB; audited)."""
    content = await file.read()
    ctype = file.content_type or "application/octet-stream"
    return ok(await service.admin_food_image(db, admin, food_id, content, ctype, client_ip(request)))


@router.post("/menu/admin/restaurants/{restaurant_id}/categories/", status_code=201)
async def admin_create_category(
    restaurant_id: UUID,
    body: CategoryCreateIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#84: add a menu category to a restaurant (audited)."""
    return ok(await service.admin_create_category(db, admin, restaurant_id, body, client_ip(request)))
