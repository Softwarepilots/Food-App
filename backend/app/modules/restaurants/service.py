from collections import defaultdict
from datetime import UTC, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import Conflict, NotFound
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.restaurants import repository as repo
from app.modules.restaurants.models import Restaurant
from app.modules.restaurants.schemas import (
    AdminRestaurantOut,
    BusinessHoursEntry,
    BusinessHoursIn,
    CategoryOut,
    DashboardOut,
    FavoriteOut,
    OwnerRestaurantOut,
    RestaurantCardOut,
    RestaurantCreateIn,
    RestaurantDetailOut,
    RestaurantImageOut,
    TopRestaurantOut,
)

_ALREADY = "You already have a restaurant registered."


async def _display_status(db: AsyncSession, r: Restaurant) -> str:
    if r.approval_status != "approved":
        return r.approval_status  # pending | rejected
    return "open" if await repo.is_open_now(db, r.id) else "closed"


async def _owned(db: AsyncSession, owner: User, restaurant_id: UUID) -> Restaurant:
    # 404 if the restaurant doesn't belong to this owner (never 403), so ids don't leak.
    r = await repo.by_owner(db, owner.id)
    if r is None or r.id != restaurant_id:
        raise NotFound("Restaurant not found.")
    return r


async def to_owner_out(db: AsyncSession, r: Restaurant) -> OwnerRestaurantOut:
    display = await _display_status(db, r)
    return OwnerRestaurantOut(
        id=r.id,
        name=r.name,
        cover_image_url=r.cover_image_url,
        address_line=r.address_line,
        city=r.city,
        average_rating=r.average_rating,
        total_reviews=r.total_reviews,
        is_active=r.is_active,
        is_accepting_orders=r.is_accepting_orders,
        approval_status=r.approval_status,
        display_status=display,
    )


async def list_mine(db: AsyncSession, owner: User) -> list[OwnerRestaurantOut]:
    r = await repo.by_owner(db, owner.id)
    return [await to_owner_out(db, r)] if r else []


async def create(db: AsyncSession, owner: User, body: RestaurantCreateIn) -> OwnerRestaurantOut:
    # One restaurant per owner (restaurants.owner_id UNIQUE).
    if await repo.by_owner(db, owner.id):
        raise Conflict(_ALREADY)

    # approval_status=pending, is_accepting_orders=false, etc. come from DB defaults:
    # a new restaurant can't take orders until an admin approves it.
    r = Restaurant(owner_id=owner.id, **body.model_dump())
    db.add(r)
    try:
        await db.flush()
    except IntegrityError as e:
        await db.rollback()
        # Two submits racing past the check above: the UNIQUE index is the final guard.
        if getattr(e.orig, "sqlstate", None) == "23505":
            raise Conflict(_ALREADY) from e
        raise
    await db.commit()
    await db.refresh(r)
    return await to_owner_out(db, r)


async def set_status(db: AsyncSession, owner: User, restaurant_id: UUID, value: bool) -> OwnerRestaurantOut:
    r = await _owned(db, owner, restaurant_id)
    # Checked here so the app gets 409 with a clear message. The DB CHECK
    # restaurants_accepting_requires_approval is only the final guard: it raises 23514,
    # which the generic handler turns into a vague 400 "Invalid or duplicate value".
    if value and (r.approval_status != "approved" or not r.is_active):
        raise Conflict("Your restaurant can accept orders once an admin approves it.")
    await repo.set_accepting_orders(db, r, value)
    await db.commit()
    await db.refresh(r)
    return await to_owner_out(db, r)


async def dashboard(db: AsyncSession, owner: User, restaurant_id: UUID) -> DashboardOut:
    r = await _owned(db, owner, restaurant_id)
    stats = await repo.today_stats(db, r.id)  # the view has one row per restaurant, so never None here
    return DashboardOut(**stats, display_status=await _display_status(db, r))


async def get_business_hours(db: AsyncSession, owner: User, restaurant_id: UUID) -> list[BusinessHoursEntry]:
    r = await _owned(db, owner, restaurant_id)
    # Days with no row are closed (restaurant_is_open_now treats them so); the app fills them in.
    return [BusinessHoursEntry(**row) for row in await repo.business_hours(db, r.id)]


async def replace_business_hours(
    db: AsyncSession, owner: User, restaurant_id: UUID, body: BusinessHoursIn
) -> list[BusinessHoursEntry]:
    r = await _owned(db, owner, restaurant_id)
    # All 7 days in one transaction: a failure leaves the old week untouched.
    await repo.upsert_business_hours(db, r.id, [e.model_dump() for e in body.entries])
    await db.commit()
    return [BusinessHoursEntry(**row) for row in await repo.business_hours(db, r.id)]


# ---------- admin (A5) ----------
async def admin_list(
    db: AsyncSession, page: Page, approval_status: str | None
) -> tuple[list[AdminRestaurantOut], int]:
    rows, total = await repo.admin_page(db, approval_status, page.offset, page.page_size)
    return [AdminRestaurantOut.model_validate(r) for r in rows], total


async def review(
    db: AsyncSession, admin: User, restaurant_id: UUID, decision: str, reason: str | None, ip: str | None
) -> AdminRestaurantOut:
    """#46 approve / #47 reject. Update + audit row in one transaction."""
    r = await repo.for_review(db, restaurant_id)
    if r is None:
        raise NotFound("Restaurant not found.")
    # Only pending restaurants are decided; "back to pending" or re-deciding isn't supported yet.
    if r.approval_status != "pending":
        raise Conflict(f"This restaurant is already {r.approval_status}.")

    r.approval_status = decision
    r.rejection_reason = reason  # None on approve
    r.reviewed_by = admin.id
    r.reviewed_at = datetime.now(UTC)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action=f"restaurant.{'approve' if decision == 'approved' else 'reject'}",
            entity_type="restaurant",
            entity_id=r.id,
            old_values={"approval_status": "pending"},
            new_values={"approval_status": decision},
            reason=reason,
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(r)
    return AdminRestaurantOut.model_validate(r)


async def set_commission(
    db: AsyncSession, admin: User, restaurant_id: UUID, rate: Decimal, ip: str | None
) -> AdminRestaurantOut:
    """A9 Restaurants table "Commission %" edit."""
    r = await repo.for_review(db, restaurant_id)
    if r is None:
        raise NotFound("Restaurant not found.")
    old_rate = r.commission_rate_percent
    await repo.set_commission(db, r, rate)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="restaurant.commission",
            entity_type="restaurant",
            entity_id=r.id,
            old_values={"commission_rate_percent": str(old_rate)},
            new_values={"commission_rate_percent": str(rate)},
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(r)
    return AdminRestaurantOut.model_validate(r)


async def top_restaurants(db: AsyncSession, limit: int) -> list[TopRestaurantOut]:
    """A1 Dashboard "Top Performing Partners" table."""
    rows = await repo.top_restaurants(db, limit)
    return [TopRestaurantOut(**row) for row in rows]


# ---------- customer browse (C5) ----------
async def browse(
    db: AsyncSession,
    customer: User,
    page: Page,
    *,
    search: str | None,
    category: str | None,
    cuisine: str | None,
    city: str | None,
    only_open: bool,
    veg: str | None,
    lat: float | None,
    lng: float | None,
) -> tuple[list[RestaurantCardOut], int]:
    """#13: one page of cards."""
    rows, total = await repo.browse(
        db,
        customer.id,
        search=search,
        category=category,
        cuisine=cuisine,
        city=city,
        only_open=only_open,
        veg=veg,
        lat=lat,
        lng=lng,
        offset=page.offset,
        limit=page.page_size,
    )
    return await _cards(db, rows), total


async def _cards(db: AsyncSession, rows: list[dict]) -> list[RestaurantCardOut]:
    """Builds cards from browse rows. Categories and images come in two batched queries for the
    whole page, not one per card."""
    ids = [r["id"] for r in rows]
    cats: dict[UUID, list[CategoryOut]] = defaultdict(list)
    imgs: dict[UUID, list[dict]] = defaultdict(list)  # already in sort_order
    if ids:
        for c in await repo.categories_for(db, ids):
            cats[c.pop("restaurant_id")].append(CategoryOut(**c))
        for i in await repo.images_for(db, ids):
            imgs[i["restaurant_id"]].append(i)

    cards = []
    for r in rows:
        gallery = imgs[r["id"]]
        cards.append(
            RestaurantCardOut(
                id=r["id"],
                name=r["name"],
                cover_image_url=r["cover_image_url"],
                # The first gallery image (lowest sort_order) is the primary; else the cover.
                primary_image_url=gallery[0]["image_url"] if gallery else r["cover_image_url"],
                images=[
                    RestaurantImageOut(id=g["id"], image_url=g["image_url"], is_primary=n == 0)
                    for n, g in enumerate(gallery)
                ],
                cuisine_tags=r["cuisine_tags"],
                categories=cats[r["id"]],
                address_line=r["address_line"],
                city=r["city"],
                avg_prep_time_minutes=r["avg_prep_time_minutes"],
                average_rating=r["average_rating"],
                total_reviews=r["total_reviews"],
                display_status="open" if r["is_open_now"] else "closed",  # only approved ones are listed
                is_open_now=r["is_open_now"],
                distance_km=r["distance_km"],
                is_favorite=r["is_favorite"],
            )
        )
    return cards


async def favorites(db: AsyncSession, customer: User, page: Page) -> tuple[list[RestaurantCardOut], int]:
    """#16: the customer's saved restaurants as cards, most recently saved first. A saved restaurant
    that is no longer approved and active drops out of the list (the favourite row stays)."""
    rows, total = await repo.browse(
        db, customer.id, favorites_only=True, offset=page.offset, limit=page.page_size
    )
    return await _cards(db, rows), total


async def detail(db: AsyncSession, customer: User, restaurant_id: UUID) -> RestaurantDetailOut:
    """#15. Same card as the list (so open/favourite always agree), plus description, delivery
    radius and the week's hours. Pending, rejected, inactive or unknown ids give 404."""
    rows, _ = await repo.browse(db, customer.id, restaurant_id=restaurant_id)
    if not rows:
        raise NotFound("Restaurant not found.")
    (card,) = await _cards(db, rows)
    r = await repo.by_id(db, restaurant_id)
    hours = [BusinessHoursEntry(**h) for h in await repo.business_hours(db, restaurant_id)]
    return RestaurantDetailOut(
        **card.model_dump(),
        description=r.description,
        delivery_radius_km=r.delivery_radius_km,
        business_hours=hours,
    )


async def categories(db: AsyncSession) -> list[CategoryOut]:
    """#14: the Home category chips."""
    return [CategoryOut(**c) for c in await repo.all_categories(db)]


async def set_favorite(db: AsyncSession, customer: User, restaurant_id: UUID, value: bool) -> FavoriteOut:
    """#17 / #18. Idempotent both ways. Unlisted (pending, rejected, inactive) restaurants give 404."""
    if not await repo.is_listed(db, restaurant_id):
        raise NotFound("Restaurant not found.")
    if value:
        await repo.add_favorite(db, customer.id, restaurant_id)
    else:
        await repo.remove_favorite(db, customer.id, restaurant_id)
    await db.commit()
    return FavoriteOut(is_favorite=value)
