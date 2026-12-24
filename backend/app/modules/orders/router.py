from uuid import UUID

from fastapi import APIRouter, Depends, Request, Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import limit_by_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.orders import service
from app.modules.orders.schemas import (
    OrderCancelIn,
    OrderCreateIn,
    OrderMessageIn,
    OrderQuoteIn,
    OrderReviewIn,
    OrderStatusName,
    OrderStatusPatch,
)

router = APIRouter(tags=["orders"])
customer_only = require_role("customer")
owner_only = require_role("restaurant_owner")
admin_only = require_role("admin")
tracker_only = require_role("customer", "delivery_partner")

# TODO: remaining endpoints from docs/api-db/README.md section 2.5:
#  Every status write: core.database.set_actor(session, user.id) in the same transaction,
#  then publish to realtime.ws.publish_order_event after commit.


@router.post(
    "/orders/",
    status_code=201,
    dependencies=[Depends(limit_by_ip("place_order", 20, 60))],
)
async def place_order(
    body: OrderCreateIn,
    response: Response,
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#24: C12 Checkout. Prices come from the DB; a retry with the same idempotency_key
    returns the first order with 200 instead of placing another."""
    order, created = await service.place_order(db, customer, body)
    if not created:
        response.status_code = 200
    return ok(order)


@router.post("/orders/quote/", dependencies=[Depends(limit_by_ip("order_quote", 60, 60))])
async def quote_order(
    body: OrderQuoteIn, customer: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#107: C12 Checkout bill (GST, distance slab, coupons, round-off) for the cart, priced exactly
    as #24 would. Same errors as #24; nothing is written."""
    return ok(await service.quote(db, customer, body))


@router.get("/orders/")
async def my_orders(
    request: Request,
    page: Page = Depends(page_params),
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#25: C6 My Orders, newest first, paged. The app polls page 1 every 15 s."""
    rows, total = await service.customer_orders(db, customer, page)
    return ok(rows, page_meta(request, page, total))


@router.get("/orders/restaurant-orders/")
async def restaurant_orders(
    request: Request,
    page: Page = Depends(page_params),
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#29: R7 incoming orders of the caller's restaurant, newest first, with the customer's
    name and phone (visible to the restaurant by design)."""
    rows, total = await service.restaurant_orders(db, owner, page)
    return ok(rows, page_meta(request, page, total))


@router.patch("/orders/{order_id}/status/")
async def set_status(
    order_id: UUID,
    body: OrderStatusPatch,
    owner: User = Depends(owner_only),
    db: AsyncSession = Depends(get_db),
):
    """#30: accept (with prep time), start preparing, mark ready, or reject."""
    return ok(await service.set_status(db, owner, order_id, body))


@router.get("/orders/admin/all/")
async def admin_orders(
    request: Request,
    status: OrderStatusName | None = None,
    page: Page = Depends(page_params),
    _: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#52: A8 every order, newest first, `?status=` to filter. Read-only."""
    rows, total = await service.admin_orders(db, status, page)
    return ok(rows, page_meta(request, page, total))


# Declared last so /orders/{order_id}/ never shadows /orders/restaurant-orders/ or /orders/admin/all/.
@router.get("/orders/{order_id}/")
async def order_detail(
    order_id: UUID, customer: User = Depends(customer_only), db: AsyncSession = Depends(get_db)
):
    """#26: C14 Order Detail with the status timeline. Polled every 15 s while active."""
    return ok(await service.customer_order(db, customer, order_id))


@router.get("/orders/{order_id}/tracking/")
async def order_tracking(
    order_id: UUID, user: User = Depends(tracker_only), db: AsyncSession = Depends(get_db)
):
    """#71: C14 / D10 tracking map: restaurant, drop-off and the rider's latest point (only while
    out for delivery). The order's customer or its assigned rider; anyone else 404. Polled."""
    return ok(await service.tracking(db, user, order_id))


@router.get("/orders/{order_id}/messages/")
async def order_messages(
    order_id: UUID,
    after: UUID | None = None,
    user: User = Depends(tracker_only),
    db: AsyncSession = Depends(get_db),
):
    """#75: C14 / D9 chat between the order's customer and its assigned rider, oldest first.
    `after` = the last message id the app has, so polls return only new ones. Anyone else 404."""
    return ok(await service.chat(db, user, order_id, after))


@router.post(
    "/orders/{order_id}/messages/",
    status_code=201,
    dependencies=[Depends(limit_by_ip("order_message", 30, 60))],
)
async def send_order_message(
    order_id: UUID,
    body: OrderMessageIn,
    user: User = Depends(tracker_only),
    db: AsyncSession = Depends(get_db),
):
    """#76: send a chat message while a rider is assigned and the order isn't finished (else 409)."""
    return ok(await service.send_message(db, user, order_id, body))


@router.post("/orders/{order_id}/cancel/")
async def cancel_order(
    order_id: UUID,
    body: OrderCancelIn | None = None,
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#27: the customer cancels while the order is placed or accepted; later gives 409."""
    return ok(await service.cancel_by_customer(db, customer, order_id, body or OrderCancelIn()))


@router.post("/orders/{order_id}/review/")
async def review_order(
    order_id: UUID,
    body: OrderReviewIn,
    customer: User = Depends(customer_only),
    db: AsyncSession = Depends(get_db),
):
    """#28: rate a delivered order (restaurant stars, optional rider stars, comment)."""
    await service.review(db, customer, order_id, body)
    return ok(None)
