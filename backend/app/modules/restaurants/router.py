from datetime import date
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, Query, Request, UploadFile
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, get_redis, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.restaurants import service
from app.modules.restaurants.schemas import (
    AnalyticsRange,
    BusinessHoursIn,
    CommissionPatchIn,
    DeliveryRadiusPatch,
    DocumentApproveIn,
    DocumentRejectIn,
    DocumentType,
    EarningsPeriod,
    HomeCategoryIn,
    HomeCategoryPatch,
    PausePatch,
    RestaurantBankAccountIn,
    RestaurantCategoriesIn,
    RestaurantCreateIn,
    RestaurantLocationPatch,
    RestaurantRejectIn,
    RestaurantStatusPatch,
    ScheduleIn,
    SpecialDayIn,
)

router = APIRouter(tags=["restaurants"])
owner_only = require_role("restaurant_owner")
admin_only = require_role("admin")
# C1: customer endpoints refuse other roles on the server, not just in the app.
customer_only = require_role("customer")

# Remaining endpoints added as each screen is wired:
# #15 detail, #16 favorites list


@router.get("/restaurants/mine/")
async def my_restaurants(owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)):
    """#31: the owner's restaurant as a list (0 or 1 items; the app uses item 0)."""
    return ok(await service.list_mine(db, owner))


@router.post("/restaurants/", status_code=201)
async def create_restaurant(
    body: RestaurantCreateIn, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#32: Setup screen. Creates the owner's restaurant as pending admin approval."""
    return ok(await service.create(db, owner, body))


@router.get("/restaurants/{restaurant_id}/dashboard/")
async def dashboard(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#33: R6 Dashboard figures for today (Asia/Kolkata). Another owner's id gives 404."""
    return ok(await service.dashboard(db, owner, restaurant_id))


@router.get("/restaurants/{restaurant_id}/earnings/")
async def earnings(
    restaurant_id: UUID,
    period: EarningsPeriod = Query("today"),
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#98: R-Earnings. Payout (sales - commission) of delivered orders for today / this week /
    this month (Asia/Kolkata), vs the previous period, plus the last 7 days. Another owner's id: 404."""
    return ok(await service.earnings(db, owner, restaurant_id, period))


@router.get("/restaurants/{restaurant_id}/analytics/")
async def analytics(
    restaurant_id: UUID,
    range_: AnalyticsRange = Query("7d", alias="range"),
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#102: R-Analytics. Delivered orders and payout over 7 / 30 days (daily) or 13 weeks (weekly),
    vs the window just before. Another owner's id: 404."""
    return ok(await service.analytics(db, owner, restaurant_id, range_))


@router.get("/restaurants/{restaurant_id}/bank-account/")
async def get_bank_account(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#103: the payout account (last 4 digits only), or null when none is saved."""
    return ok(await service.get_bank_account(db, owner, restaurant_id))


@router.put("/restaurants/{restaurant_id}/bank-account/")
async def put_bank_account(
    restaurant_id: UUID,
    body: RestaurantBankAccountIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#104: add or replace the payout account. Same number / IFSC rules as the rider's #60."""
    return ok(await service.save_bank_account(db, owner, restaurant_id, body))


@router.get("/restaurants/{restaurant_id}/payouts/")
async def payouts(
    restaurant_id: UUID,
    request: Request,
    page: Page = Depends(page_params),
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#105: earnings ledger, one row per delivered order, newest first (not transfers)."""
    rows, total = await service.payouts(db, owner, restaurant_id, page)
    return ok(rows, page_meta(request, page, total))


@router.patch("/restaurants/{restaurant_id}/delivery-radius/")
async def patch_delivery_radius(
    restaurant_id: UUID,
    body: DeliveryRadiusPatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#106: R-Settings delivery radius (1-30 km, or null for no limit). Returns the #31 object."""
    return ok(await service.set_delivery_radius(db, owner, restaurant_id, body.delivery_radius_km))


@router.patch("/restaurants/{restaurant_id}/status/")
async def patch_status(
    restaurant_id: UUID,
    body: RestaurantStatusPatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#34: Accepting-orders switch on R10 Settings and R6 Dashboard.
    Only turns on for an approved, active restaurant; otherwise 409 conflict.
    """
    return ok(await service.set_status(db, owner, restaurant_id, body.is_accepting_orders))


@router.patch("/restaurants/{restaurant_id}/location/")
async def patch_location(
    restaurant_id: UUID,
    body: RestaurantLocationPatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#72: R10 Settings "Restaurant location": new address text and map pin."""
    return ok(await service.update_location(db, owner, restaurant_id, body))


@router.get("/restaurants/{restaurant_id}/business-hours/")
async def get_business_hours(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#35: R11 weekly hours, Monday (0) first. Missing days mean closed."""
    return ok(await service.get_business_hours(db, owner, restaurant_id))


@router.put("/restaurants/{restaurant_id}/business-hours/")
async def put_business_hours(
    restaurant_id: UUID,
    body: BusinessHoursIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#36: R11 Save hours. Replaces the whole week (exactly 7 days) and returns it."""
    return ok(await service.replace_business_hours(db, owner, restaurant_id, body))


@router.get("/restaurants/{restaurant_id}/schedule/")
async def get_schedule(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#128: Business Hours (meal slots + open weekdays, migration 0019)."""
    return ok(await service.get_schedule(db, owner, restaurant_id))


@router.put("/restaurants/{restaurant_id}/schedule/")
async def put_schedule(
    restaurant_id: UUID,
    body: ScheduleIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#129: save the 4 slots and the open weekdays; returns #128."""
    return ok(await service.replace_schedule(db, owner, restaurant_id, body))


@router.get("/restaurants/{restaurant_id}/special-days/")
async def list_special_days(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#130: Holiday Schedule + Special Timings, from today on."""
    return ok(await service.list_special_days(db, owner, restaurant_id))


@router.put("/restaurants/{restaurant_id}/special-days/{day}/")
async def put_special_day(
    restaurant_id: UUID,
    day: date,
    body: SpecialDayIn,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#131: mark a date closed, or open at other hours."""
    return ok(await service.save_special_day(db, owner, restaurant_id, day, body))


@router.delete("/restaurants/{restaurant_id}/special-days/{day}/")
async def delete_special_day(
    restaurant_id: UUID, day: date, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#132: remove a holiday or special timing."""
    await service.delete_special_day(db, owner, restaurant_id, day)
    return ok({"deleted": True})


@router.patch("/restaurants/{restaurant_id}/pause/")
async def patch_pause(
    restaurant_id: UUID,
    body: PausePatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#133: Busy Mode (`busy_minutes`) and Temporary Closure (`closed_until`). Returns the #31 object."""
    return ok(await service.set_pause(db, owner, restaurant_id, body))


@router.get("/restaurants/{restaurant_id}/documents/")
async def list_documents(
    restaurant_id: UUID, owner: User = Depends(owner_only), db: AsyncSession = Depends(get_db)
):
    """#53: the owner's FSSAI / PAN / GSTIN documents with short-lived signed `file_url`s."""
    return ok(await service.list_documents(db, owner, restaurant_id))


@router.post("/restaurants/{restaurant_id}/documents/", status_code=201)
async def upload_document(
    restaurant_id: UUID,
    document_type: DocumentType = Form(...),
    document_number: str = Form(..., max_length=20),
    expiry_date: date | None = Form(None),
    file: UploadFile = File(...),
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
):
    """#54: multipart upload of one document (PDF/JPG/PNG). Replaces that type's previous file
    and sends it back to `pending` review. FSSAI needs `expiry_date` (YYYY-MM-DD)."""
    return ok(
        await service.upload_document(
            db,
            redis,
            owner,
            restaurant_id,
            document_type=document_type,
            document_number=document_number,
            expiry_date=expiry_date,
            file=file,
        )
    )


# ---------- admin: A5 approvals ----------
@router.get("/restaurants/admin/all/")
async def admin_all(
    request: Request,
    approval_status: Literal["pending", "approved", "rejected"] | None = None,
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#45: every restaurant, newest first, optionally filtered by approval status."""
    rows, total = await service.admin_list(db, page, approval_status)
    return ok(rows, page_meta(request, page, total))


@router.get("/restaurants/admin/{restaurant_id}/documents/")
async def admin_documents(
    restaurant_id: UUID, _: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    """#55: A5 Documents dialog. Any restaurant's FSSAI / PAN / GSTIN files with links that expire."""
    return ok(await service.admin_documents(db, restaurant_id))


@router.post("/restaurants/admin/{restaurant_id}/documents/{document_id}/approve/")
async def approve_document(
    restaurant_id: UUID,
    document_id: UUID,
    body: DocumentApproveIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#56: approve one document (audited). Replaced since the admin opened it, or already approved: 409."""
    return ok(
        await service.review_document(
            db,
            admin,
            restaurant_id,
            document_id,
            decision="approved",
            seen_updated_at=body.updated_at,
            reason=None,
            ip=client_ip(request),
        )
    )


@router.post("/restaurants/admin/{restaurant_id}/documents/{document_id}/reject/")
async def reject_document(
    restaurant_id: UUID,
    document_id: UUID,
    body: DocumentRejectIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#57: reject one document with a reason (audited). Same 409s as #56."""
    return ok(
        await service.review_document(
            db,
            admin,
            restaurant_id,
            document_id,
            decision="rejected",
            seen_updated_at=body.updated_at,
            reason=body.reason,
            ip=client_ip(request),
        )
    )


@router.post("/restaurants/{restaurant_id}/approve/")
async def approve(
    restaurant_id: UUID,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#46: pending -> approved (else 409). The owner can then switch on ordering. Audited."""
    return ok(await service.review(db, admin, restaurant_id, "approved", None, client_ip(request)))


@router.post("/restaurants/{restaurant_id}/reject/")
async def reject(
    restaurant_id: UUID,
    body: RestaurantRejectIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#47: pending -> rejected with a reason (else 409). Audited."""
    return ok(await service.review(db, admin, restaurant_id, "rejected", body.reason, client_ip(request)))


# ---------- admin: A13 Home categories (#88-#92) ----------
@router.get("/restaurants/admin/categories/")
async def admin_home_categories(_: User = Depends(admin_only), db: AsyncSession = Depends(get_db)):
    """#88: every Home category with its photo, order and linked-restaurant count."""
    return ok(await service.home_categories(db))


@router.post("/restaurants/admin/categories/", status_code=201)
async def admin_create_home_category(
    body: HomeCategoryIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#89: add a Home category (audited)."""
    return ok(await service.create_home_category(db, admin, body, client_ip(request)))


@router.patch("/restaurants/admin/categories/{category_id}/")
async def admin_update_home_category(
    category_id: UUID,
    body: HomeCategoryPatch,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#90: rename or reorder (audited)."""
    return ok(await service.update_home_category(db, admin, category_id, body, client_ip(request)))


@router.delete("/restaurants/admin/categories/{category_id}/")
async def admin_delete_home_category(
    category_id: UUID, request: Request, admin: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    """#91: delete a Home category (audited); restaurant links go with it."""
    await service.delete_home_category(db, admin, category_id, client_ip(request))
    return ok(None)


@router.post("/restaurants/admin/categories/{category_id}/image/")
async def admin_home_category_image(
    category_id: UUID,
    request: Request,
    file: UploadFile = File(...),
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#92: upload or replace the tile photo (multipart `file`, PNG/JPEG/WEBP/GIF up to 5 MB; audited)."""
    content = await file.read()
    ctype = file.content_type or "application/octet-stream"
    return ok(await service.home_category_image(db, admin, category_id, content, ctype, client_ip(request)))


@router.get("/restaurants/admin/{restaurant_id}/categories/")
async def admin_categories(
    restaurant_id: UUID, _: User = Depends(admin_only), db: AsyncSession = Depends(get_db)
):
    """#86: every Home category with `selected` for this restaurant."""
    return ok(await service.admin_categories(db, restaurant_id))


@router.put("/restaurants/admin/{restaurant_id}/categories/")
async def put_categories(
    restaurant_id: UUID,
    body: RestaurantCategoriesIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#87: replace the restaurant's Home categories. Audited."""
    return ok(await service.set_categories(db, admin, restaurant_id, body.category_ids, client_ip(request)))


@router.patch("/restaurants/{restaurant_id}/commission/")
async def patch_commission(
    restaurant_id: UUID,
    body: CommissionPatchIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#63 A9: admin sets a restaurant's commission rate and (optionally) packing charge. Audited."""
    return ok(
        await service.set_commission(
            db, admin, restaurant_id, body.commission_rate_percent, client_ip(request), body.packing_charge
        )
    )


@router.get("/restaurants/admin/top/")
async def admin_top(
    limit: int = 5,
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """A1 Dashboard "Top Performing Partners" table."""
    return ok(await service.top_restaurants(db, limit))


# ---------- customer: C5 Home ----------
@router.get("/restaurants/")
async def browse(
    request: Request,
    search: str | None = Query(None, max_length=100),
    category: str | None = Query(None, max_length=100),
    cuisine: str | None = Query(None, max_length=100),
    city: str | None = Query(None, max_length=100),
    only_open: bool = False,
    veg: Literal["veg", "non_veg"] | None = None,
    lat: float | None = Query(None, ge=-90, le=90),
    lng: float | None = Query(None, ge=-180, le=180),
    page: Page = Depends(page_params),
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#13: approved, active restaurants, best rated first, with is_open_now and is_favorite."""
    cards, total = await service.browse(
        db,
        customer,
        page,
        search=(search or "").strip() or None,
        category=category or None,
        cuisine=cuisine or None,
        city=city or None,
        only_open=only_open,
        veg=veg,
        lat=lat,
        lng=lng,
    )
    return ok(cards, page_meta(request, page, total))


@router.get("/restaurants/categories/")
async def categories(_: User = Depends(customer_only), db: AsyncSession = Depends(get_db)):
    """#14: category chips, in sort_order."""
    return ok(await service.categories(db))


@router.post("/restaurants/{restaurant_id}/favorite/")
async def add_favorite(
    restaurant_id: UUID, customer: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#17: save a restaurant (repeat calls are fine)."""
    return ok(await service.set_favorite(db, customer, restaurant_id, True))


@router.delete("/restaurants/{restaurant_id}/favorite/")
async def remove_favorite(
    restaurant_id: UUID, customer: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#18: unsave a restaurant (repeat calls are fine)."""
    return ok(await service.set_favorite(db, customer, restaurant_id, False))


@router.get("/restaurants/favorites/")
async def favorites(
    request: Request,
    page: Page = Depends(page_params),
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#16: C17 Favorites, most recently saved first."""
    cards, total = await service.favorites(db, customer, page)
    return ok(cards, page_meta(request, page, total))


# Declared after /restaurants/mine/, /categories/ and /favorites/: FastAPI matches in order.
@router.get("/restaurants/{restaurant_id}/")
async def restaurant_detail(
    restaurant_id: UUID, customer: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#15: C10 Restaurant Detail header. Only approved, active restaurants (else 404)."""
    return ok(await service.detail(db, customer, restaurant_id))
