import asyncio
import logging
import re
from collections import defaultdict
from datetime import UTC, date, datetime, time, timedelta, timezone
from decimal import Decimal
from urllib.parse import quote
from uuid import UUID, uuid4

from fastapi import UploadFile
from pydantic import ValidationError
from redis.asyncio import Redis
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import Conflict, NotFound, ValidationFailed
from app.core.periods import (
    IST,
    Period,
    change_percent,
    day_start,
    earnings_window,
    last_7_days,
    money,
)
from app.core.rate_limit import hit
from app.core.responses import Page
from app.core.storage import upload_image
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.notifications import service as notifications
from app.modules.restaurants import repository as repo
from app.modules.restaurants import storage
from app.modules.restaurants.models import Restaurant, RestaurantDocument
from app.modules.restaurants.schemas import (
    DOCUMENT_NUMBER,
    MIDNIGHT,
    SLOT_NAMES,
    AdminCategoryOut,
    AdminRestaurantOut,
    AnalyticsBucketOut,
    AnalyticsRange,
    BusinessHoursEntry,
    BusinessHoursIn,
    CategoryOut,
    DashboardOut,
    FavoriteOut,
    HomeCategoryIn,
    HomeCategoryOut,
    HomeCategoryPatch,
    HourSlotOut,
    OwnerRestaurantOut,
    PausePatch,
    PayoutRowOut,
    RestaurantAnalyticsOut,
    RestaurantBankAccountIn,
    RestaurantBankAccountOut,
    RestaurantCardOut,
    RestaurantCreateIn,
    RestaurantDetailOut,
    RestaurantDocumentOut,
    RestaurantEarningsDayOut,
    RestaurantEarningsOut,
    RestaurantImageOut,
    RestaurantLocationPatch,
    ScheduleIn,
    ScheduleOut,
    SpecialDayIn,
    SpecialDayOut,
    TopRestaurantOut,
)

_ALREADY = "You already have a restaurant registered."


def _default_hours() -> list[dict]:
    """09:00-23:00 every day; the same default migration 0016 gave restaurants with no hours."""
    return [
        {"day_of_week": d, "opening_time": time(9), "closing_time": time(23), "is_closed": False}
        for d in range(7)
    ]


log = logging.getLogger(__name__)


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
        latitude=r.latitude,
        longitude=r.longitude,
        average_rating=r.average_rating,
        total_reviews=r.total_reviews,
        is_active=r.is_active,
        is_accepting_orders=r.is_accepting_orders,
        approval_status=r.approval_status,
        display_status=display,
        delivery_radius_km=float(r.delivery_radius_km) if r.delivery_radius_km is not None else None,
        closed_until=_future(r.closed_until),
        busy_until=_future(r.busy_until),
    )


def _future(t: datetime | None) -> datetime | None:
    # A pause that already ended reads as none: nothing clears the column when it runs out.
    return t if t is not None and t > datetime.now(UTC) else None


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
    # Without any hours the restaurant would show Closed every day, even with its switch on.
    # The owner changes them in Settings -> Business Hours (#36).
    await repo.upsert_business_hours(db, r.id, _default_hours())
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


async def update_location(
    db: AsyncSession, owner: User, restaurant_id: UUID, body: RestaurantLocationPatch
) -> OwnerRestaurantOut:
    """#72. Owner-only (404 for anyone else's). Orders already placed keep their own copy of
    the pickup point via the restaurant row, so the rider map moves with it.
    ponytail: an approved restaurant can move without re-approval; revisit if admins need to vet it."""
    r = await _owned(db, owner, restaurant_id)
    await repo.set_location(db, r, body.address_line, body.city, body.latitude, body.longitude)
    await db.commit()
    await db.refresh(r)
    return await to_owner_out(db, r)


async def dashboard(db: AsyncSession, owner: User, restaurant_id: UUID) -> DashboardOut:
    r = await _owned(db, owner, restaurant_id)
    stats = await repo.today_stats(db, r.id)  # the view has one row per restaurant, so never None here
    return DashboardOut(**stats, display_status=await _display_status(db, r))


# ---------- earnings (#98) ----------
def payout(
    sales: Decimal | None, commission: Decimal | None, earned: Decimal | None
) -> tuple[Decimal, Decimal, Decimal]:
    """(sales, commission, payout) in rupees, each rounded. Since migration 0011 payout isn't
    sales - commission: packing charge and the restaurant's own offers sit in between."""
    return money(sales), money(commission), money(earned)


async def earnings(
    db: AsyncSession, owner: User, restaurant_id: UUID, period: Period
) -> RestaurantEarningsOut:
    """#98 R-Earnings. What the restaurant earns from its delivered orders, by orders.delivered_at:
    sales = sum of the item total (subtotal); commission = commission + GST on it, and total =
    payout = restaurant_payout, both frozen per order by #24 (migration 0011: item total + packing
    - the restaurant's offer - commission - its GST; Garuda's coupons don't touch it). Older orders
    fall back to subtotal x the current rate. Same windows as the rider's #93 (app/core/periods.py)."""
    r = await _owned(db, owner, restaurant_id)
    now = datetime.now(UTC)
    w = earnings_window(period, now)
    sales, commission, earned, count = await repo.delivered_totals(db, r.id, w.start, None)
    previous = money((await repo.delivered_totals(db, r.id, w.previous_start, w.previous_end))[2])
    days = last_7_days(now)
    by_day = await repo.delivered_by_day(db, r.id, day_start(days[0]))
    daily = []
    for d in days:
        _, _, day_payout, day_orders = by_day.get(d, (None, None, None, 0))
        daily.append(RestaurantEarningsDayOut(date=d, amount=money(day_payout), orders=day_orders))
    sales, commission, total = payout(sales, commission, earned)
    return RestaurantEarningsOut(
        period=period,
        total=total,
        sales=sales,
        commission=commission,
        completed_orders=count,
        previous_total=previous,
        change_percent=change_percent(total, previous),
        daily=daily,
    )


# ---------- analytics (#102) ----------
_RANGE_DAYS = {"7d": 7, "30d": 30}
_WEEKS_90D = 13


def analytics_days(range_: AnalyticsRange, now: datetime) -> tuple[list[date], int]:
    """(bucket start dates oldest first, window length in days). The window ends today (Asia/Kolkata).
    7d / 30d: one bucket per day. 90d: 13 weekly buckets, Monday-based, so the window starts on the
    Monday 12 weeks before this week's and is 85-91 days long (always whole buckets)."""
    today = now.astimezone(IST).date()
    if range_ in _RANGE_DAYS:
        n = _RANGE_DAYS[range_]
        return [today - timedelta(days=k) for k in range(n - 1, -1, -1)], n
    monday = today - timedelta(days=today.weekday())
    starts = [monday - timedelta(weeks=k) for k in range(_WEEKS_90D - 1, -1, -1)]
    return starts, (today - starts[0]).days + 1


async def analytics(
    db: AsyncSession, owner: User, restaurant_id: UUID, range_: AnalyticsRange
) -> RestaurantAnalyticsOut:
    """#102 R-Analytics: delivered orders and payout (the #98 formula) per day or week, vs the
    window of the same length just before."""
    r = await _owned(db, owner, restaurant_id)
    now = datetime.now(UTC)
    starts, length = analytics_days(range_, now)
    start = day_start(starts[0])
    previous_start = day_start(starts[0] - timedelta(days=length))
    _, _, earned, count = await repo.delivered_totals(db, r.id, start, None)
    _, _, prev_earned, prev_count = await repo.delivered_totals(db, r.id, previous_start, start)

    weekly = range_ == "90d"
    sums: dict[date, list] = {d: [Decimal(0), 0] for d in starts}
    for d, (_, _, day_payout, day_orders) in (await repo.delivered_by_day(db, r.id, start)).items():
        bucket = sums[d - timedelta(days=d.weekday())] if weekly else sums[d]
        bucket[0] += day_payout
        bucket[1] += day_orders

    earnings_now = money(earned)
    earnings_before = money(prev_earned)
    return RestaurantAnalyticsOut(
        range=range_,
        total_orders=count,
        previous_total_orders=prev_count,
        orders_change_percent=change_percent(Decimal(count), Decimal(prev_count)),
        earnings=earnings_now,
        previous_earnings=earnings_before,
        earnings_change_percent=change_percent(earnings_now, earnings_before),
        buckets=[
            AnalyticsBucketOut(start_date=d, orders=n, earnings=money(p_)) for d, (p_, n) in sums.items()
        ],
    )


# ---------- payouts (#103-#105) ----------
def _bank_out(row: dict) -> RestaurantBankAccountOut:
    return RestaurantBankAccountOut(
        account_holder_name=row["account_holder_name"],
        account_last4=row["account_number"][-4:],
        ifsc_code=row["ifsc_code"],
        bank_name=row["bank_name"],
        updated_at=row["updated_at"],
    )


async def get_bank_account(
    db: AsyncSession, owner: User, restaurant_id: UUID
) -> RestaurantBankAccountOut | None:
    """#103: null until the owner saves one. The full number is never sent back."""
    r = await _owned(db, owner, restaurant_id)
    row = await repo.bank_account(db, r.id)
    return _bank_out(row) if row else None


async def save_bank_account(
    db: AsyncSession, owner: User, restaurant_id: UUID, body: RestaurantBankAccountIn
) -> RestaurantBankAccountOut:
    """#104: add or replace the account the restaurant's earnings are paid to.
    Admins see it on the weekly payout statements (#113/#115, migration 0012)."""
    r = await _owned(db, owner, restaurant_id)
    row = await repo.save_bank_account(db, r.id, body.model_dump())
    await db.commit()
    return _bank_out(row)


async def payouts(
    db: AsyncSession, owner: User, restaurant_id: UUID, page: Page
) -> tuple[list[PayoutRowOut], int]:
    """#105: what each delivered order earned the restaurant, newest first. A ledger of earnings,
    not of transfers: Garuda has no payout system yet."""
    r = await _owned(db, owner, restaurant_id)
    rows, total = await repo.delivered_rows(db, r.id, page.offset, page.page_size)
    out = []
    for row in rows:
        sales, commission, earned = payout(row["sales"], row["commission"], row["payout"])
        out.append(
            PayoutRowOut(
                order_id=row["order_id"],
                order_number=row["order_number"],
                delivered_at=row["delivered_at"],
                sales=sales,
                commission=commission,
                commission_gst=row["commission_gst"],
                restaurant_discount=money(row["restaurant_discount"]),
                payout=earned,
            )
        )
    return out, total


async def set_delivery_radius(
    db: AsyncSession, owner: User, restaurant_id: UUID, km: Decimal | None
) -> OwnerRestaurantOut:
    """#106: R-Settings "Delivery radius". #13 then hides the restaurant from customers further away."""
    r = await _owned(db, owner, restaurant_id)
    await repo.set_delivery_radius(db, r, km)
    await db.commit()
    await db.refresh(r)
    return await to_owner_out(db, r)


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
    # Per-day hours from an older Partner app: the meal slots (#129) would override them, so
    # saving here switches the restaurant back to per-day hours.
    await repo.replace_hour_slots(db, r.id, [])
    await db.commit()
    return [BusinessHoursEntry(**row) for row in await repo.business_hours(db, r.id)]


# ---------- meal slots, special days, pause (migration 0019) ----------
# The Partner app's suggested slots before the owner saves any (the design's times).
_DEFAULT_SLOTS = (
    (time(7), time(11)),
    (time(11, 30), time(15, 30)),
    (time(15, 30), time(19)),
    (time(19), time(23)),
)
_SPECIAL_DAYS_AHEAD = 365
_MAX_CLOSURE = timedelta(days=90)


async def get_schedule(db: AsyncSession, owner: User, restaurant_id: UUID) -> ScheduleOut:
    """#128: the Business Hours screen. Without saved slots: the defaults, uses_slots false."""
    r = await _owned(db, owner, restaurant_id)
    saved = await repo.hour_slots(db, r.id)
    hours = await repo.business_hours(db, r.id)
    open_days = [h["day_of_week"] for h in hours if not h["is_closed"]]
    if saved:
        slots = [HourSlotOut(name=SLOT_NAMES[x["slot"]], **x) for x in saved]
    else:
        slots = [
            HourSlotOut(slot=i, name=SLOT_NAMES[i], opening_time=o, closing_time=c, is_enabled=True)
            for i, (o, c) in enumerate(_DEFAULT_SLOTS)
        ]
    return ScheduleOut(uses_slots=bool(saved), open_days=open_days, slots=slots)


async def replace_schedule(
    db: AsyncSession, owner: User, restaurant_id: UUID, body: ScheduleIn
) -> ScheduleOut:
    """#129: save the slots and open days. business_hours gets each day's span (first enabled slot's
    opening to the last one's closing) so older apps and the customer's detail page still read
    sensible hours; restaurant_is_open_now uses the slots themselves."""
    r = await _owned(db, owner, restaurant_id)
    enabled = [x for x in body.slots if x.is_enabled]
    opening = min(x.opening_time for x in enabled)
    # 00:00 closes at midnight, the latest possible; business_hours reads opening > closing as
    # "open past midnight", which here means until midnight (the slot stops it there).
    closing = (
        MIDNIGHT if any(x.closing_time == MIDNIGHT for x in enabled) else max(x.closing_time for x in enabled)
    )
    await repo.replace_hour_slots(db, r.id, [x.model_dump() for x in body.slots])
    await repo.upsert_business_hours(
        db,
        r.id,
        [
            {
                "day_of_week": d,
                "opening_time": opening,
                "closing_time": closing,
                "is_closed": d not in body.open_days,
            }
            for d in range(7)
        ],
    )
    await db.commit()
    return await get_schedule(db, owner, restaurant_id)


def _today_ist() -> date:
    return datetime.now(IST).date()


async def list_special_days(db: AsyncSession, owner: User, restaurant_id: UUID) -> list[SpecialDayOut]:
    """#130: holidays and special timings from today (Asia/Kolkata) on, soonest first."""
    r = await _owned(db, owner, restaurant_id)
    return [SpecialDayOut(**row) for row in await repo.special_days(db, r.id, _today_ist())]


async def save_special_day(
    db: AsyncSession, owner: User, restaurant_id: UUID, day: date, body: SpecialDayIn
) -> SpecialDayOut:
    """#131: add or change one date. Today up to a year ahead."""
    r = await _owned(db, owner, restaurant_id)
    today = _today_ist()
    if not today <= day <= today + timedelta(days=_SPECIAL_DAYS_AHEAD):
        raise ValidationFailed("Pick a date from today up to a year ahead.", {"day": ["Out of range."]})
    row = await repo.upsert_special_day(db, r.id, day, body.model_dump())
    await db.commit()
    return SpecialDayOut(**row)


async def delete_special_day(db: AsyncSession, owner: User, restaurant_id: UUID, day: date) -> None:
    """#132: remove a date; the usual hours apply again."""
    r = await _owned(db, owner, restaurant_id)
    if not await repo.delete_special_day(db, r.id, day):
        raise NotFound("No holiday or special timing on that date.")
    await db.commit()


async def set_pause(
    db: AsyncSession, owner: User, restaurant_id: UUID, body: PausePatch
) -> OwnerRestaurantOut:
    """#133: Busy Mode (busy_minutes from now) and Temporary Closure (closed_until). Either stops
    new orders (restaurant_is_open_now) until it runs out; null ends it now."""
    r = await _owned(db, owner, restaurant_id)
    now = datetime.now(UTC)
    if "busy_minutes" in body.model_fields_set:
        r.busy_until = now + timedelta(minutes=body.busy_minutes) if body.busy_minutes else None
    if "closed_until" in body.model_fields_set:
        until = body.closed_until
        if until is not None and not now < until <= now + _MAX_CLOSURE:
            raise ValidationFailed(
                "Pick a reopening time in the next 90 days.", {"closed_until": ["Out of range."]}
            )
        r.closed_until = until
    await db.commit()
    await db.refresh(r)
    return await to_owner_out(db, r)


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
    notifications.notify_restaurant_reviewed(db, r.owner_id, r.id, decision, reason)
    await db.commit()
    await db.refresh(r)
    return AdminRestaurantOut.model_validate(r)


async def set_commission(
    db: AsyncSession,
    admin: User,
    restaurant_id: UUID,
    rate: Decimal,
    ip: str | None,
    packing_charge: Decimal | None = None,
) -> AdminRestaurantOut:
    """#63: A9 Restaurants table "Commission %" edit, plus the optional packing charge (0011).
    Both apply to new orders only; placed orders keep what #24 froze."""
    r = await repo.for_review(db, restaurant_id)
    if r is None:
        raise NotFound("Restaurant not found.")
    old_values = {"commission_rate_percent": str(r.commission_rate_percent)}
    new_values = {"commission_rate_percent": str(rate)}
    if packing_charge is not None:
        old_values["packing_charge"] = str(r.packing_charge)
        new_values["packing_charge"] = str(packing_charge)
    await repo.set_commission(db, r, rate, packing_charge)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="restaurant.commission",
            entity_type="restaurant",
            entity_id=r.id,
            old_values=old_values,
            new_values=new_values,
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(r)
    return AdminRestaurantOut.model_validate(r)


async def admin_categories(db: AsyncSession, restaurant_id: UUID) -> list[AdminCategoryOut]:
    """#86: every Home category, flagged when this restaurant is in it."""
    if await repo.for_review(db, restaurant_id) is None:
        raise NotFound("Restaurant not found.")
    return [AdminCategoryOut(**c) for c in await repo.categories_with_selection(db, restaurant_id)]


async def set_categories(
    db: AsyncSession, admin: User, restaurant_id: UUID, category_ids: list[UUID], ip: str | None
) -> list[AdminCategoryOut]:
    """#87: replace the restaurant's categories (the customer Home chips filter on these). Audited."""
    r = await repo.for_review(db, restaurant_id)
    if r is None:
        raise NotFound("Restaurant not found.")
    ids = list(dict.fromkeys(category_ids))
    unknown = set(ids) - await repo.existing_category_ids(db, ids)
    if unknown:
        raise ValidationFailed(
            "Unknown category.", {"category_ids": [f"Unknown category: {u}" for u in unknown]}
        )
    before = [c["slug"] for c in await repo.categories_with_selection(db, r.id) if c["selected"]]
    await repo.replace_category_links(db, r.id, ids)
    rows = await repo.categories_with_selection(db, r.id)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="restaurant.categories",
            entity_type="restaurant",
            entity_id=r.id,
            old_values={"categories": before},
            new_values={"categories": [c["slug"] for c in rows if c["selected"]]},
            ip_address=ip,
        )
    )
    await db.commit()
    return [AdminCategoryOut(**c) for c in rows]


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
        category_keywords=category_keywords(category) if category else None,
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


# Dish-name words each seeded Home category (migration 0007) matches, so tapping a chip finds
# restaurants without an admin tagging them first. Unknown slugs match on their own name.
# ponytail: move to a restaurant_categories.keywords column if admins need to edit these.
CATEGORY_KEYWORDS: dict[str, tuple[str, ...]] = {
    "biryani": ("biryani", "biriyani", "briyani"),
    "south-indian": ("dosa", "dosai", "idli", "idly", "vada", "pongal", "uttapam", "upma", "sambar", "appam"),
    "north-indian": ("paneer", "naan", "roti", "kulcha", "dal", "tikka", "butter masala", "chapati"),
    "chinese": ("noodle", "fried rice", "manchurian", "chilli", "schezwan", "momo"),
    "seafood": ("fish", "prawn", "crab", "squid", "meen", "seafood"),
    "pizza": ("pizza",),
    "burgers": ("burger",),
    "rolls": ("roll", "wrap", "shawarma", "frankie"),
    "tiffin": ("dosa", "dosai", "idli", "idly", "pongal", "poori", "puri", "upma", "vada", "parotta"),
    "meals": ("meals", "thali", "rice", "curry"),
    "desserts": ("dessert", "halwa", "payasam", "gulab", "ice cream", "cake", "kheer", "sweet", "kulfi"),
    "beverages": ("juice", "tea", "coffee", "shake", "lassi", "soda", "lime", "milk"),
}


def category_keywords(slug: str) -> list[str]:
    return list(CATEGORY_KEYWORDS.get(slug, (slug.replace("-", " "),)))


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


# ---------- restaurant documents (FSSAI / PAN / GSTIN) ----------
# Trust the file's first bytes, not the name or the Content-Type the app sends.
_SIGNATURES: list[tuple[bytes, str, str]] = [
    (b"%PDF-", "application/pdf", "pdf"),
    (b"\xff\xd8\xff", "image/jpeg", "jpg"),
    (b"\x89PNG\r\n\x1a\n", "image/png", "png"),
]
# The restaurants column each document must agree with.
_RESTAURANT_NUMBER = {
    "fssai_license": "fssai_number",
    "pan_card": "pan_number",
    "gstin_certificate": "gst_number",
}
# Fixed offset (India has no DST): Windows Python ships no tz database for ZoneInfo.
_IST = timezone(timedelta(hours=5, minutes=30))


def _sniff(data: bytes) -> tuple[str, str]:
    for magic, content_type, ext in _SIGNATURES:
        if data.startswith(magic):
            return content_type, ext
    raise ValidationFailed("Upload a PDF, JPG or PNG file.", {"file": ["Upload a PDF, JPG or PNG file."]})


async def read_document(file: UploadFile) -> tuple[bytes, str, str]:
    """An uploaded file's bytes, real content type and extension, within the size limit.
    Also used for rider documents (#59)."""
    # Read one byte past the limit so an oversized file is refused without buffering all of it.
    data = await file.read(settings.document_max_bytes + 1)
    if not data:
        raise ValidationFailed("The file is empty.", {"file": ["The file is empty."]})
    if len(data) > settings.document_max_bytes:
        mb = settings.document_max_bytes // (1024 * 1024)
        raise ValidationFailed(f"Files can be up to {mb} MB.", {"file": [f"Max {mb} MB."]})
    content_type, ext = _sniff(data)
    return data, content_type, ext


def _clean_number(r: Restaurant, document_type: str, raw: str) -> str:
    try:
        number = DOCUMENT_NUMBER[document_type].validate_python(raw)
    except ValidationError:
        number = None
    if not number:
        raise ValidationFailed("Enter a valid document number.", {"document_number": ["Invalid format."]})
    # The proof must be for the numbers the restaurant registered with (admins compare them).
    registered = getattr(r, _RESTAURANT_NUMBER[document_type])
    if registered and registered != number:
        msg = "This number doesn't match the one on your restaurant profile."
        raise ValidationFailed(msg, {"document_number": [msg]})
    return number


def _check_expiry(document_type: str, expiry_date: date | None) -> None:
    # Mirrors restaurant_documents_expiry_rule: only FSSAI licences expire.
    if document_type == "fssai_license":
        if expiry_date is None:
            raise ValidationFailed("FSSAI expiry date is required.", {"expiry_date": ["Required."]})
        if expiry_date <= datetime.now(_IST).date():
            msg = "This FSSAI licence has expired. Upload the renewed licence."
            raise ValidationFailed(msg, {"expiry_date": [msg]})
    elif expiry_date is not None:
        raise ValidationFailed("Only FSSAI licences have an expiry date.", {"expiry_date": ["Not allowed."]})


async def _document_out(d: RestaurantDocument) -> RestaurantDocumentOut:
    url = await storage.signed_url(d.storage_path)
    # Our own name ("pan_card-ABCDE1234F.pdf"), not the uploader's: it's clearer in a downloads folder.
    name = f"{d.document_type}-{d.document_number}.{d.storage_path.rsplit('.', 1)[-1]}"
    return RestaurantDocumentOut(
        id=d.id,
        document_type=d.document_type,
        document_number=d.document_number,
        original_filename=d.original_filename,
        content_type=d.content_type,
        file_size_bytes=d.file_size_bytes,
        expiry_date=d.expiry_date,
        verification_status=d.verification_status,
        rejection_reason=d.rejection_reason,
        reviewed_at=d.reviewed_at,
        created_at=d.created_at,
        updated_at=d.updated_at,
        file_url=url,
        download_url=f"{url}&download={quote(name)}" if url else None,
    )


async def list_documents(db: AsyncSession, owner: User, restaurant_id: UUID) -> list[RestaurantDocumentOut]:
    r = await _owned(db, owner, restaurant_id)
    return list(await asyncio.gather(*(_document_out(d) for d in await repo.documents(db, r.id))))


async def admin_documents(db: AsyncSession, restaurant_id: UUID) -> list[RestaurantDocumentOut]:
    """#55: any restaurant's documents, for the admin who reviews them. Empty when none were uploaded."""
    if await repo.by_id(db, restaurant_id) is None:
        raise NotFound("Restaurant not found.")
    return list(await asyncio.gather(*(_document_out(d) for d in await repo.documents(db, restaurant_id))))


async def review_document(
    db: AsyncSession,
    admin: User,
    restaurant_id: UUID,
    document_id: UUID,
    *,
    decision: str,
    seen_updated_at: datetime,
    reason: str | None,
    ip: str | None,
) -> RestaurantDocumentOut:
    """#56 approve / #57 reject one document. Unlike a restaurant (#46/#47) a decision can be
    changed later: a wrong click must be fixable. Update + audit row in one transaction."""
    d = await repo.document_for_review(db, restaurant_id, document_id)
    if d is None:
        raise NotFound("Document not found.")
    if d.updated_at != seen_updated_at:
        raise Conflict("This document changed since you opened it. Check it again before deciding.")
    if d.verification_status == decision:
        raise Conflict(f"This document is already {decision}.")

    old = d.verification_status
    d.verification_status = decision
    d.rejection_reason = reason  # None on approve
    d.reviewed_by = admin.id
    d.reviewed_at = datetime.now(UTC)
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action=f"restaurant_document.{'approve' if decision == 'approved' else 'reject'}",
            entity_type="restaurant_document",
            entity_id=d.id,
            old_values={"verification_status": old},
            new_values={"verification_status": decision, "document_type": d.document_type},
            reason=reason,
            ip_address=ip,
        )
    )
    owner_id = await repo.owner_id_of(db, restaurant_id)
    if owner_id is not None:
        notifications.notify_document_reviewed(
            db, owner_id, restaurant_id, d.id, d.document_type, decision, reason
        )
    await db.commit()
    await db.refresh(d)  # updated_at from the trigger
    return await _document_out(d)


async def upload_document(
    db: AsyncSession,
    redis: Redis,
    owner: User,
    restaurant_id: UUID,
    *,
    document_type: str,
    document_number: str,
    expiry_date: date | None,
    file: UploadFile,
) -> RestaurantDocumentOut:
    """Validate, store the file in the private bucket, then insert or replace the row.
    A replaced row goes back to `pending` review (DB trigger) and its old file is deleted."""
    r = await _owned(db, owner, restaurant_id)
    number = _clean_number(r, document_type, document_number)
    _check_expiry(document_type, expiry_date)
    # Per owner, not per IP: phones on mobile data share IPs (CGNAT).
    await hit(redis, f"doc-upload:user:{owner.id}", 20, 3600)

    data, content_type, ext = await read_document(file)

    path = f"restaurants/{r.id}/{document_type}/{uuid4()}.{ext}"
    # Upload first, outside any row lock: Storage can take seconds on a phone-sized PDF.
    await storage.upload(path, data, content_type)

    old_path: str | None = None
    try:
        doc = await repo.document_by_type(db, r.id, document_type, for_update=True)
        if doc is None:
            doc = RestaurantDocument(restaurant_id=r.id, document_type=document_type)
            db.add(doc)
        else:
            old_path = doc.storage_path
        doc.document_number = number
        doc.storage_bucket = settings.supabase_documents_bucket
        doc.storage_path = path
        doc.original_filename = (file.filename or "")[:255] or None
        doc.content_type = content_type
        doc.file_size_bytes = len(data)
        doc.expiry_date = expiry_date
        doc.uploaded_by = owner.id
        await db.flush()
        await db.commit()
    except BaseException as e:
        # The row didn't change, so the new file is an orphan: remove it.
        await db.rollback()
        await storage.remove(path)
        if isinstance(e, IntegrityError) and getattr(e.orig, "sqlstate", None) == "23505":
            # Two uploads of the same type raced past the SELECT above.
            raise Conflict("This document is already being uploaded. Please try again.") from e
        raise
    await db.refresh(doc)  # trigger-set status/timestamps
    if old_path:
        await storage.remove(old_path)  # after commit: a failed DB write must keep the old file
    return await _document_out(doc)


# ---------- admin: Home categories (A13): #88-#92 ----------
CATEGORY_IMAGE_BUCKET = "categories"
_IMAGE_EXT = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif"}


def _slugify(name: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    return slug[:50] or "category"


def _category_audit(admin: User, action: str, category_id: UUID, ip: str | None, old=None, new=None):
    return AdminAuditLog(
        admin_id=admin.id,
        action=action,
        entity_type="restaurant_category",
        entity_id=category_id,
        old_values=old,
        new_values=new,
        ip_address=ip,
    )


async def _home_category(db: AsyncSession, category_id: UUID) -> dict:
    row = await repo.home_category(db, category_id)
    if row is None:
        raise NotFound("Category not found.")
    return row


async def home_categories(db: AsyncSession) -> list[HomeCategoryOut]:
    """#88."""
    return [HomeCategoryOut(**c) for c in await repo.home_categories(db)]


async def create_home_category(
    db: AsyncSession, admin: User, body: HomeCategoryIn, ip: str | None
) -> HomeCategoryOut:
    """#89: slug from the name; a name that slugifies to an existing slug is 409."""
    slug = _slugify(body.name)
    if await repo.category_slug_taken(db, slug):
        raise Conflict("A category with this name already exists.")
    category_id = await repo.insert_home_category(db, slug, body.name, body.sort_order)
    db.add(_category_audit(admin, "category.create", category_id, ip, new={"slug": slug, "name": body.name}))
    await db.commit()
    return HomeCategoryOut(**await _home_category(db, category_id))


async def update_home_category(
    db: AsyncSession, admin: User, category_id: UUID, body: HomeCategoryPatch, ip: str | None
) -> HomeCategoryOut:
    """#90: rename / reorder. The slug never changes, so filters and links keep working."""
    before = await _home_category(db, category_id)
    changes = {k: v for k, v in body.model_dump(exclude_unset=True).items() if v is not None}
    if changes:
        await repo.update_home_category(db, category_id, changes)
        db.add(
            _category_audit(
                admin,
                "category.update",
                category_id,
                ip,
                old={k: before[k] for k in changes},
                new=changes,
            )
        )
        await db.commit()
    return HomeCategoryOut(**await _home_category(db, category_id))


async def delete_home_category(db: AsyncSession, admin: User, category_id: UUID, ip: str | None) -> None:
    """#91: restaurants linked to it lose the link (cascade); no restaurant or dish is touched."""
    before = await _home_category(db, category_id)
    await repo.delete_home_category(db, category_id)
    db.add(
        _category_audit(
            admin, "category.delete", category_id, ip, old={"slug": before["slug"], "name": before["name"]}
        )
    )
    await db.commit()


async def home_category_image(
    db: AsyncSession, admin: User, category_id: UUID, content: bytes, content_type: str, ip: str | None
) -> HomeCategoryOut:
    """#92: upload the tile photo to the public `categories` bucket and point the category at it."""
    before = await _home_category(db, category_id)
    # A fresh object name each time so apps never show a cached old photo.
    # ponytail: the replaced object stays in the bucket.
    path = f"{before['slug']}-{uuid4().hex[:8]}.{_IMAGE_EXT.get(content_type, 'img')}"
    url = await upload_image(CATEGORY_IMAGE_BUCKET, path, content, content_type)
    await repo.update_home_category(db, category_id, {"icon_url": url})
    db.add(
        _category_audit(
            admin,
            "category.image",
            category_id,
            ip,
            old={"icon_url": before["icon_url"]},
            new={"icon_url": url},
        )
    )
    await db.commit()
    return HomeCategoryOut(**await _home_category(db, category_id))
