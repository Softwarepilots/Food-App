from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import set_actor
from app.core.exceptions import Conflict, NotFound, PermissionDenied
from app.core.responses import Page
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.orders import repository as orders_repo
from app.modules.orders import service as orders_service
from app.modules.orders.schemas import OrderOut
from app.modules.riders import repository as repo
from app.modules.riders.schemas import AdminPartnerOut, PartnerCreateIn, PartnerOut, PartnerStatusPatch


async def my_profile(db: AsyncSession, rider: User) -> PartnerOut:
    """#37. 404 means "no profile yet": the app sends the rider to Setup (D4)."""
    row = await repo.partner_of(db, rider.id)
    if row is None:
        raise NotFound("You haven't set up your rider profile yet.")
    return PartnerOut(**row)


async def create_profile(db: AsyncSession, rider: User, body: PartnerCreateIn) -> PartnerOut:
    """#38. A new rider starts offline and unverified; delivery_partners_verified_to_work keeps
    them offline until an admin verifies (#51)."""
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
async def _require_online(db: AsyncSession, rider: User, *, lock: bool = False) -> dict:
    current = await (repo.lock_for_verify(db, rider.id) if lock else repo.partner_of(db, rider.id))
    if current is None:
        raise NotFound("You haven't set up your rider profile yet.")
    if not current["is_verified"]:
        raise PermissionDenied("An admin must verify your profile before you can take orders.")
    if current["status"] == "on_delivery":
        raise Conflict("Finish your current delivery first.")
    if current["status"] != "online":
        raise PermissionDenied("Go online to see and accept orders.")
    return current


async def job_board(db: AsyncSession, rider: User, page: Page) -> tuple[list[OrderOut], int]:
    """#40: ready, unclaimed orders for an online, verified rider. No customer name or phone
    until the rider has claimed the order (section 7: only the assigned rider sees them)."""
    await _require_online(db, rider)
    rows, total = await orders_repo.job_board(db, page.offset, page.page_size)
    for r in rows:
        r["customer_name"] = r["customer_phone"] = None
    return await orders_service.with_items(db, rows), total


async def accept_order(db: AsyncSession, rider: User, order_id: UUID) -> OrderOut:
    """#41 in one transaction: lock the rider and the order, claim it, mark the rider on_delivery,
    commit, then tell the customer's and restaurant's apps."""
    await _require_online(db, rider, lock=True)
    order = await orders_repo.claim_for_update(db, order_id)
    if order is None:
        raise NotFound("Order not found.")
    if order["delivery_partner_id"] is not None or order["status"] != "ready_for_pickup":
        raise Conflict("Another rider already took this order.")
    await set_actor(db, rider.id)  # history records the rider as the one who picked it up
    await orders_repo.assign_rider(db, order_id, rider.id)
    await repo.set_on_delivery(db, rider.id)
    await db.commit()
    await orders_service.publish_status(order_id, "out_for_delivery")
    return await orders_service.order_out(db, order_id)  # now the rider may see who to deliver to


# ---------- my deliveries (D8) ----------
async def my_deliveries(db: AsyncSession, rider: User, page: Page) -> tuple[list[OrderOut], int]:
    """#42: active and past deliveries. The customer's phone is shown only while the delivery
    is active (section 7: the rider needs it to reach the door, not afterwards)."""
    rows, total = await orders_repo.rider_orders(db, rider.id, page.offset, page.page_size)
    for r in rows:
        if r["status"] != "out_for_delivery":
            r["customer_phone"] = None
    return await orders_service.with_items(db, rows), total


async def deliver_order(db: AsyncSession, rider: User, order_id: UUID) -> OrderOut:
    """#43 in one transaction: mark delivered (COD -> paid), count it, put the rider back online,
    commit, then tell the customer's and restaurant's apps."""
    await repo.lock_for_verify(db, rider.id)  # same lock order as #41: rider, then order
    current = await orders_repo.rider_order_for_update(db, rider.id, order_id)
    if current is None:
        raise NotFound("Order not found.")  # not assigned to this rider
    if current != "out_for_delivery":
        raise Conflict(f"This order is {current.replace('_', ' ')} and can't be marked delivered.")
    await set_actor(db, rider.id)
    await orders_repo.mark_delivered(db, order_id)
    await repo.finish_delivery(db, rider.id)
    await db.commit()
    await orders_service.publish_status(order_id, "delivered")
    order = await orders_service.order_out(db, order_id)
    order.customer_phone = None  # history from now on (see #42)
    return order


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
        await db.commit()
    # Same value again: nothing changes and no audit row (a double click isn't a decision).
    return AdminPartnerOut(**await repo.admin_partner(db, rider_id))
