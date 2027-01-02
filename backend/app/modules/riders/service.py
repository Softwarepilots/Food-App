import asyncio
import hmac
import logging
import secrets
from datetime import UTC, datetime
from decimal import Decimal
from uuid import UUID, uuid4

from fastapi import UploadFile
from redis.asyncio import Redis
from redis.exceptions import RedisError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.database import set_actor
from app.core.exceptions import Conflict, NotFound, PermissionDenied, Throttled, ValidationFailed
from app.core.periods import (
    IST,  # noqa: F401  re-exported: tests and older imports use riders.service.IST
    ZERO,
    change_percent,
    day_start,
    earnings_window,
    last_7_days,
    money,
)
from app.core.rate_limit import hit
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.notifications import push
from app.modules.notifications import service as notifications
from app.modules.orders import repository as orders_repo
from app.modules.orders import service as orders_service
from app.modules.orders.billing import straight_distance_m
from app.modules.orders.schemas import OrderOut
from app.modules.restaurants import storage
from app.modules.restaurants.service import read_document
from app.modules.riders import repository as repo
from app.modules.riders.schemas import (
    AdminPartnerOut,
    AdminRiderDocumentOut,
    AdminRiderKycOut,
    BankAccountIn,
    BankAccountOut,
    EarningsDayOut,
    EarningsOut,
    EarningsPeriod,
    LocationIn,
    LocationOut,
    PartnerCreateIn,
    PartnerOut,
    PartnerStatusPatch,
    RiderDocumentOut,
    RiderHereIn,
)
from app.modules.wallet import service as wallet
from app.realtime.ws import publish_order_event

log = logging.getLogger(__name__)


async def my_profile(db: AsyncSession, rider: User) -> PartnerOut:
    """#37. 404 means "no profile yet": the app sends the rider to Setup (D4)."""
    row = await repo.partner_of(db, rider.id)
    if row is None:
        raise NotFound("You haven't set up your rider profile yet.")
    return PartnerOut(**row)


async def my_documents(db: AsyncSession, rider: User) -> list[RiderDocumentOut]:
    """#58: what's uploaded so far, so a half-finished Setup continues where it stopped."""
    return [RiderDocumentOut(**d) for d in await repo.documents_of(db, rider.id)]


async def _require_unverified(db: AsyncSession, rider: User) -> None:
    # An admin verified these exact files and this account; swapping them afterwards would
    # put unchecked ones behind a verified badge.
    profile = await repo.partner_of(db, rider.id)
    if profile and profile["is_verified"]:
        raise Conflict("Your profile is already verified. Contact support to change this.")


async def upload_document(
    db: AsyncSession, redis: Redis, rider: User, document_type: str, file: UploadFile
) -> RiderDocumentOut:
    """#59. Comes before #38 (the profile), so it only needs the account."""
    await _require_unverified(db, rider)
    # Per rider, not per IP: phones on mobile data share IPs (CGNAT).
    await hit(redis, f"rider-doc-upload:user:{rider.id}", 30, 3600)
    data, content_type, ext = await read_document(file)
    if document_type == "selfie" and content_type == "application/pdf":
        raise ValidationFailed("The selfie must be a photo.", {"file": ["Take a photo."]})

    path = f"riders/{rider.id}/{document_type}/{uuid4()}.{ext}"
    await storage.upload(path, data, content_type)
    try:
        old_path = await repo.document_path_for_update(db, rider.id, document_type)
        row = await repo.save_document(
            db,
            {
                "user_id": rider.id,
                "document_type": document_type,
                "storage_bucket": settings.supabase_documents_bucket,
                "storage_path": path,
                "original_filename": (file.filename or "")[:255] or None,
                "content_type": content_type,
                "file_size_bytes": len(data),
            },
        )
        await db.commit()
    except BaseException:
        await db.rollback()
        await storage.remove(path)  # no row points at it
        raise
    if old_path:
        await storage.remove(old_path)  # after commit: a failed write must keep the old file
    return RiderDocumentOut(**row)


async def save_bank_account(db: AsyncSession, rider: User, body: BankAccountIn) -> BankAccountOut:
    """#60: where earnings are paid. The full number is never sent back."""
    await _require_unverified(db, rider)
    await repo.save_bank_account(db, rider.id, body.account_number, body.ifsc_code)
    await db.commit()
    return BankAccountOut(account_last4=body.account_number[-4:], ifsc_code=body.ifsc_code)


async def _require_setup_complete(db: AsyncSession, rider: User) -> None:
    have = {d["document_type"] for d in await repo.documents_of(db, rider.id)}
    missing = []
    if not have & {"aadhaar", "voter_id"}:
        missing.append("Aadhaar or Voter ID")
    for kind, label in (
        ("pan_card", "PAN card"),
        ("driving_licence", "driving licence"),
        ("selfie", "selfie"),
    ):
        if kind not in have:
            missing.append(label)
    if missing:
        raise ValidationFailed(f"Still needed: {', '.join(missing)}.", {"documents": missing})
    if not await repo.has_bank_account(db, rider.id):
        raise ValidationFailed("Add your bank account.", {"bank_account": ["Required."]})


async def create_profile(db: AsyncSession, rider: User, body: PartnerCreateIn) -> PartnerOut:
    """#38, the last step of Setup: refused until the documents (#59) and bank account (#60) are in.
    A new rider starts offline and unverified; delivery_partners_verified_to_work keeps them
    offline until an admin verifies (#51)."""
    if await repo.partner_of(db, rider.id):
        raise Conflict("You already have a rider profile.")
    await _require_setup_complete(db, rider)
    row = await repo.create_partner(db, rider.id, body.vehicle_type, body.vehicle_number, body.license_number)
    if row is None:
        raise Conflict("You already have a rider profile.")
    await db.commit()
    return PartnerOut(**row)


async def set_status(db: AsyncSession, rider: User, body: PartnerStatusPatch) -> PartnerOut:
    """#39 online/offline switch. The row lock keeps this from racing an admin's unverify (#51)."""
    current = await repo.lock_for_verify(db, rider.id)
    if current is None:
        raise NotFound("You haven't set up your rider profile yet.")
    if current["status"] == "on_delivery":
        # N12: switching would hide an active delivery; delivering (#43) ends it.
        raise Conflict("You're on a delivery. Finish it before changing your status.")
    if body.status == "online" and not current["is_verified"]:
        # delivery_partners_verified_to_work would refuse it anyway; this gives a clear message.
        raise PermissionDenied("An admin must verify your profile before you can go online.")
    if current["status"] != body.status:
        await repo.set_status(db, rider.id, body.status)
        await db.commit()
    return await my_profile(db, rider)


# ---------- job board (D6) ----------
async def _room_for_orders(db: AsyncSession, rider: User, *, lock: bool = False) -> UUID | None:
    """Can this rider take (another) order? Returns None = any restaurant, or the restaurant id
    an extra order must come from. Riders carry up to settings.rider_max_orders, all from one
    restaurant and added before the first is picked up (one pickup stop)."""
    current = await (repo.lock_for_verify(db, rider.id) if lock else repo.partner_of(db, rider.id))
    if current is None:
        raise NotFound("You haven't set up your rider profile yet.")
    if not current["is_verified"]:
        raise PermissionDenied("An admin must verify your profile before you can take orders.")
    if current["status"] == "online":
        return None
    if current["status"] != "on_delivery":
        raise PermissionDenied("Go online to see and accept orders.")
    held = await repo.active_orders(db, rider.id)
    if not held:
        # e.g. the order was cancelled after accept: nothing to carry, so the rider is free again.
        await repo.set_online(db, rider.id)
        return None
    if len(held) >= settings.rider_max_orders or any(o["status"] != "ready_for_pickup" for o in held):
        raise Conflict("Finish your current delivery first.")
    return held[0]["restaurant_id"]


async def job_board(
    db: AsyncSession, rider: User, page: Page, here: RiderHereIn | None = None
) -> tuple[list[OrderOut], int]:
    """#40: ready, unclaimed orders for an online, verified rider; while holding one order not yet
    picked up, only that restaurant's (to add a second). With the Pilot's GPS (`here`): only
    restaurants within RIDER_JOB_RADIUS_KM, nearest first, and the point is saved so new-order
    alerts go to nearby Pilots (0017). No customer name or phone until the rider has claimed the
    order (section 7: only the assigned rider sees them)."""
    only = await _room_for_orders(db, rider)
    if here is not None:
        await repo.save_location(db, rider.id, here.latitude, here.longitude, None)
    await db.commit()  # the point and a self-healed status (see _room_for_orders)
    rows, total = await orders_repo.job_board(
        db,
        page.offset,
        page.page_size,
        only,
        rider_id=rider.id,
        lat=float(here.latitude) if here else None,
        lng=float(here.longitude) if here else None,
        radius_km=settings.rider_job_radius_km,
    )
    for r in rows:
        r["customer_name"] = r["customer_phone"] = None
    return await orders_service.with_items(db, rows, "delivery_partner"), total


async def accept_order(db: AsyncSession, rider: User, order_id: UUID) -> OrderOut:
    """#41 in one transaction: lock the rider and the order, claim it, mark the rider on_delivery,
    commit, then tell the customer's and restaurant's apps. A rider already holding an order may
    add one more from the same restaurant (see _room_for_orders)."""
    only = await _room_for_orders(db, rider, lock=True)
    order = await orders_repo.claim_for_update(db, order_id)
    if order is None:
        raise NotFound("Order not found.")
    if order["delivery_partner_id"] is not None or order["status"] != "ready_for_pickup":
        raise Conflict("Another rider already took this order.")
    if only is not None and order["restaurant_id"] != only:
        raise Conflict("You can add a second order only from the same restaurant.")
    await wallet.check_cash_limit(db, rider.id, order_id)  # 409 cash_limit; online orders pass
    # The order stays ready_for_pickup: the rider rides to the restaurant, taps Arrived (#124)
    # and picks up with the code the restaurant shows (#125).
    await orders_repo.assign_rider(db, order_id, rider.id, f"{secrets.randbelow(10_000):04d}")
    await repo.set_on_delivery(db, rider.id)
    await notifications.notify_rider_assigned(db, order_id, rider.full_name)
    await db.commit()
    push.order_status_to_customer(order_id, "rider_assigned")
    await _publish_rider_step(order_id, "assigned")
    return await orders_service.order_out(db, order_id, "delivery_partner")


async def decline_order(db: AsyncSession, rider: User, order_id: UUID) -> None:
    """#127: logged in order_rider_releases (reason "declined"), which #40 and the new-order alerts
    already skip for this Pilot. Only an open order can be declined (404 otherwise, e.g. another
    Pilot took it meanwhile); declining twice is harmless."""
    if not await repo.decline_order(db, order_id, rider.id):
        raise NotFound("Order not found.")
    await db.commit()


async def _publish_rider_step(order_id: UUID, step: str) -> None:
    # After commit, like every order event; Redis down only delays the change until the next poll.
    try:
        await publish_order_event(order_id, {"type": "rider", "step": step})
    except Exception:
        log.warning("rider step publish failed", exc_info=True)


async def _pickup_row(db: AsyncSession, rider: User, order_id: UUID) -> dict:
    row = await orders_repo.pickup_row_for_update(db, rider.id, order_id)
    if row is None:
        raise NotFound("Order not found.")  # not assigned to this rider
    if row["status"] != "ready_for_pickup":
        raise Conflict(f"This order is {row['status'].replace('_', ' ')}, not waiting for pickup.")
    return row


class TooFar(Conflict):
    code = "too_far"


def _how_far(metres: int) -> str:
    return f"{metres} m" if metres < 1000 else f"{metres / 1000:.1f} km"


async def _require_near(db: AsyncSession, order_id: UUID, here: RiderHereIn, place: str) -> None:
    """Geofence for #124 (place="restaurant") and #43 (place="customer"): the rider's GPS fix
    must be within settings.rider_geofence_m of that pin. A missing pin (old rows) isn't checked.
    ponytail: the fix comes from the phone, so a fake-GPS app can still pass; the Pilot app
    refuses mocked locations, and a server-side check against #70's track would be stronger."""
    places = await orders_repo.rider_places(db, order_id)
    lat, lng = places[f"{place}_lat"], places[f"{place}_lng"]
    if lat is None or lng is None:
        return
    metres = straight_distance_m(float(here.latitude), float(here.longitude), float(lat), float(lng))
    if metres > settings.rider_geofence_m:
        await db.rollback()  # release the row lock
        where = "the restaurant" if place == "restaurant" else "the customer's location"
        action = "tap Arrived" if place == "restaurant" else "mark it delivered"
        raise TooFar(
            f"You're {_how_far(metres)} from {where}. Reach it first, then {action}.",
            {"distance_m": [str(metres)]},
        )


async def arrived(db: AsyncSession, rider: User, order_id: UUID, here: RiderHereIn) -> OrderOut:
    """#124: the rider is at the restaurant (GPS within the geofence). The owner is told once
    (repeat taps are no-ops)."""
    row = await _pickup_row(db, rider, order_id)
    if row["rider_arrived_at"] is None:
        await _require_near(db, order_id, here, "restaurant")
        await orders_repo.mark_arrived(db, order_id)
        await notifications.notify_rider_arrived(db, order_id, rider.full_name)
        await db.commit()
        await _publish_rider_step(order_id, "arrived")
    else:
        await db.rollback()  # release the row lock
    return await orders_service.order_out(db, order_id, "delivery_partner")


_PICKUP_TRIES = 5
_PICKUP_LOCK_S = 15 * 60


async def pick_up(db: AsyncSession, redis: Redis, rider: User, order_id: UUID, code: str) -> OrderOut:
    """#125: the code the restaurant shows proves the rider was handed the food. Five wrong codes
    lock pickup for 15 minutes (4 digits are guessable otherwise)."""
    row = await _pickup_row(db, rider, order_id)
    tries_key = f"pickup:{order_id}"
    try:
        tries = int(await redis.get(f"rl:{tries_key}") or 0)
        wait = await redis.ttl(f"rl:{tries_key}")
    except RedisError:
        tries, wait = 0, 0  # fail open: the code is still checked
    if tries >= _PICKUP_TRIES:
        raise Throttled(
            "Too many wrong codes. Ask the restaurant, or try again in 15 minutes.",
            retry_after=max(wait, 1),
        )
    if row["pickup_code"] is None or not hmac.compare_digest(row["pickup_code"], code):
        await hit(redis, tries_key, _PICKUP_TRIES, _PICKUP_LOCK_S)
        msg = "That code doesn't match. Ask the restaurant for the pickup code."
        raise ValidationFailed(msg, {"code": [msg]})
    await set_actor(db, rider.id)  # history records the rider as the one who picked it up
    await orders_repo.mark_picked_up(db, order_id)
    await notifications.notify_rider_picked_up(db, order_id, rider.full_name)
    await db.commit()
    await orders_service.publish_status(order_id, "out_for_delivery")
    return await orders_service.order_out(db, order_id, "delivery_partner")


# ---------- my deliveries (D8) ----------
async def my_deliveries(db: AsyncSession, rider: User, page: Page) -> tuple[list[OrderOut], int]:
    """#42: active and past deliveries. The customer's phone is shown only while the delivery
    is active (section 7: the rider needs it to reach the door, not afterwards)."""
    rows, total = await orders_repo.rider_orders(db, rider.id, page.offset, page.page_size)
    for r in rows:
        if r["status"] != "out_for_delivery":
            r["customer_phone"] = None
    return await orders_service.with_items(db, rows, "delivery_partner"), total


async def deliver_order(db: AsyncSession, rider: User, order_id: UUID, here: RiderHereIn) -> OrderOut:
    """#43 (only at the customer's pin, see _require_near) in one transaction: mark delivered
    (COD -> paid), count it, put the rider back online,
    post the wallet entries, commit, then tell the customer's and restaurant's apps."""
    await repo.lock_for_verify(db, rider.id)  # same lock order as #41: rider, then order
    current = await orders_repo.rider_order_for_update(db, rider.id, order_id)
    if current is None:
        raise NotFound("Order not found.")  # not assigned to this rider
    if current != "out_for_delivery":
        raise Conflict(f"This order is {current.replace('_', ' ')} and can't be marked delivered.")
    await _require_near(db, order_id, here, "customer")
    await wallet.ensure_deliverable(db, order_id)  # online and unpaid: 409
    await set_actor(db, rider.id)
    await orders_repo.mark_delivered(db, order_id)
    await repo.finish_delivery(db, rider.id)
    await wallet.post_delivery(db, order_id)  # same transaction: delivered <=> posted
    fee = await orders_repo.rider_pay_of(db, order_id)
    notifications.notify_delivery_completed(db, rider.id, order_id, fee or Decimal("0.00"))
    await notifications.notify_order_delivered(db, order_id)
    await db.commit()
    await orders_service.publish_status(order_id, "delivered")
    order = await orders_service.order_out(db, order_id, "delivery_partner")
    order.customer_phone = None  # history from now on (see #42)
    return order


# ---------- live location (#70) ----------
async def update_location(db: AsyncSession, redis: Redis, rider: User, body: LocationIn) -> LocationOut:
    """Save the rider's latest point, then push it to the customer's tracking map. Only while the
    rider holds an order (on the way to the restaurant or out for delivery): the location is shared
    for the order, not to track riders. Before pickup it also shows whether they set off (0017)."""
    # ~1 point every 2 s is plenty for a moving pin; more is a buggy or abusive client.
    await hit(redis, f"rider-location:user:{rider.id}", 30, 60)
    order_ids = await repo.active_delivery_ids(db, rider.id)
    if not order_ids:
        raise Conflict("You have no delivery in progress, so your location isn't shared.")
    order_id = order_ids[0]
    recorded_at = await repo.save_location(db, rider.id, body.latitude, body.longitude, body.heading)
    await db.commit()
    event = {
        "type": "rider_location",
        "latitude": body.latitude,
        "longitude": body.longitude,
        "heading": body.heading,
        "recorded_at": recorded_at,
    }
    try:  # after commit, like every order event; Redis down only delays the pin until the next poll
        for oid in order_ids:  # a rider carrying two orders moves both customers' maps
            await publish_order_event(oid, event)
    except Exception:
        log.warning("rider location publish failed", exc_info=True)
    return LocationOut(order_id=order_id, recorded_at=recorded_at)


# ---------- earnings (#93) ----------
# The period helpers live in app/core/periods.py (shared with #98); re-exported here for callers.
async def earnings(db: AsyncSession, rider: User, period: EarningsPeriod) -> EarningsOut:
    """#93. A rider earns each delivered order's rider_pay (frozen by #24 since migration 0011;
    older orders fall back to their delivery_fee). `delivery_fees` keeps its name: it means trip pay."""
    if await repo.partner_of(db, rider.id) is None:
        raise NotFound("You haven't set up your rider profile yet.")
    now = datetime.now(UTC)
    w = earnings_window(period, now)
    total, count = await repo.delivered_totals(db, rider.id, w.start, None)
    previous, _ = await repo.delivered_totals(db, rider.id, w.previous_start, w.previous_end)
    days = last_7_days(now)
    first = day_start(days[0])
    by_day = await repo.delivered_by_day(db, rider.id, first)
    daily = [
        EarningsDayOut(
            date=d, amount=money(by_day.get(d, (None, 0))[0]), deliveries=by_day.get(d, (None, 0))[1]
        )
        for d in days
    ]
    total, previous = money(total), money(previous)
    return EarningsOut(
        period=period,
        total=total,
        deliveries=count,
        delivery_fees=total,
        # ponytail: no incentive or tip data exists yet; always 0 until those are designed.
        incentives=ZERO,
        tips=ZERO,
        previous_total=previous,
        change_percent=change_percent(total, previous),
        daily=daily,
    )


# ---------- admin (A7) ----------
async def admin_list(
    db: AsyncSession, is_verified: bool | None, page: Page
) -> tuple[list[AdminPartnerOut], int]:
    rows, total = await repo.admin_partners(db, is_verified, page.offset, page.page_size)
    return [AdminPartnerOut(**r) for r in rows], total


async def set_verified(
    db: AsyncSession, admin: User, rider_id: UUID, value: bool, ip: str | None
) -> AdminPartnerOut:
    """#51. Verify lets the rider go online; unverify sends them offline. Update + audit row
    in one transaction."""
    current = await repo.lock_for_verify(db, rider_id)
    if current is None:
        raise NotFound("Rider not found.")
    if current["is_verified"] != value:
        if not value and await repo.has_active_delivery(db, rider_id):
            raise Conflict("This rider is on a delivery. Unverify them after it's delivered.")
        await repo.set_verified(db, rider_id, admin.id, value)
        db.add(
            AdminAuditLog(
                admin_id=admin.id,
                action=f"delivery_partner.{'verify' if value else 'unverify'}",
                entity_type="delivery_partner",
                entity_id=rider_id,
                old_values={"is_verified": current["is_verified"], "status": current["status"]},
                new_values={"is_verified": value, "status": current["status"] if value else "offline"},
                ip_address=ip,
            )
        )
        if value:
            notifications.notify_rider_verified(db, rider_id)
        await db.commit()
    # Same value again: nothing changes and no audit row (a double click isn't a decision).
    return AdminPartnerOut(**await repo.admin_partner(db, rider_id))


async def admin_kyc(db: AsyncSession, rider_id: UUID) -> AdminRiderKycOut:
    """#61: the rider's files with links that expire, licence number and bank account."""
    kyc = await repo.kyc_of(db, rider_id)
    if kyc is None:
        raise NotFound("Rider not found.")

    async def out(d: dict) -> AdminRiderDocumentOut:
        path = d["storage_path"]
        url = await storage.signed_url(path)
        # Our own name: several riders' files end up in the same downloads folder.
        name = f"{d['document_type']}-{str(rider_id)[:8]}.{path.rsplit('.', 1)[-1]}"
        return AdminRiderDocumentOut(
            **d, file_url=url, download_url=f"{url}&download={name}" if url else None
        )

    docs = await asyncio.gather(*(out(d) for d in await repo.documents_of(db, rider_id)))
    return AdminRiderKycOut(**kyc, documents=docs)


# ---------- idle release (0017, arq worker every minute) ----------
async def release_idle_riders(db: AsyncSession) -> int:
    """Take idle Pilots off the orders they accepted (see repo.idle_assignments), one order per
    transaction, and offer each order to nearby Pilots again. Returns how many were released."""
    released = 0
    for row in await repo.idle_assignments(db, settings.rider_idle_release_min, settings.rider_geofence_m):
        order_id, rider_id = row["id"], row["rider_id"]
        if not await repo.release_order(db, order_id, rider_id, "idle"):
            await db.rollback()
            continue
        if not await repo.active_orders(db, rider_id):
            await repo.set_online(db, rider_id)  # free again; they can take a nearby order
        notifications.notify_rider_released(db, rider_id, order_id, row["order_number"] or "")
        await notifications.notify_owner_rider_released(db, order_id)
        await notifications.notify_order_available(db, order_id)  # nearby Pilots, not this one
        await db.commit()
        log.info("released idle rider from order %s", order_id)
        await _publish_rider_step(order_id, "released")
        released += 1
    return released
