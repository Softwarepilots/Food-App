import json
import logging
from collections import defaultdict
from dataclasses import dataclass
from decimal import Decimal
from typing import Literal
from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import set_actor
from app.core.exceptions import Conflict, NotFound, ValidationFailed
from app.core.responses import Page
from app.modules.auth.models import User
from app.modules.billing import service as billing_service
from app.modules.coupons import service as coupons_service
from app.modules.menu import repository as menu_repo
from app.modules.notifications import push
from app.modules.notifications import service as notifications
from app.modules.orders import billing
from app.modules.orders import repository as repo
from app.modules.orders.schemas import (
    AdminOrderOut,
    BillOut,
    MapPointOut,
    OrderCancelIn,
    OrderChatOut,
    OrderCreateIn,
    OrderItemOut,
    OrderMessageIn,
    OrderMessageOut,
    OrderOut,
    OrderQuoteIn,
    OrderReviewIn,
    OrderReviewOut,
    OrderStatusPatch,
    OrderTrackingOut,
    RiderPointOut,
    StatusStepOut,
)
from app.modules.restaurants import repository as restaurants_repo
from app.modules.users.models import Address
from app.realtime.ws import publish_order_event

log = logging.getLogger(__name__)


def _items_error(message: str) -> ValidationFailed:
    return ValidationFailed(message, {"items": [message]})


# Which money fields each role may see on `Order` (the rest are blanked to null).
Viewer = Literal["customer", "restaurant_owner", "delivery_partner", "admin"]
_PAYOUT_FIELDS = ("restaurant_payout", "commission_amount", "commission_gst")
_FINISHED = ("delivered", "cancelled")


def _for_viewer(row: dict, viewer: Viewer) -> dict:
    if viewer not in ("restaurant_owner", "admin"):
        row = {**row, **dict.fromkeys(_PAYOUT_FIELDS)}
    if viewer not in ("delivery_partner", "admin"):
        row = {**row, "rider_pay": None}
    if viewer not in ("restaurant_owner", "admin") or row.get("status") != "ready_for_pickup":
        # The rider must hear the code from the restaurant, never read it in their own app.
        row = {**row, "pickup_code": None}
    if viewer != "admin" and row.get("status") in _FINISHED:
        # Once an order is over, nobody calls anybody directly: customer, restaurant and Pilot
        # go through Garuda support. The masked number still tells them who it was.
        row = {
            **row,
            "customer_phone": None if viewer == "delivery_partner" else mask_phone(row.get("customer_phone")),
            "delivery_partner_phone": mask_phone(row.get("delivery_partner_phone")),
        }
    return row


def mask_phone(phone: str | None) -> str | None:
    """+916380144457 -> +91 ******4457: country code and last 4 digits only."""
    if not phone or len(phone) < 8:
        return phone and "*" * len(phone)
    return f"{phone[:3]} {'*' * (len(phone) - 7)}{phone[-4:]}"


async def with_items(db: AsyncSession, rows: list[dict], viewer: Viewer) -> list[OrderOut]:
    items: dict[UUID, list[OrderItemOut]] = defaultdict(list)
    if rows:
        for i in await repo.items_of(db, [r["id"] for r in rows]):
            items[i.pop("order_id")].append(OrderItemOut(**i))
    return [
        OrderOut(**_for_viewer(_without_review(r), viewer), review=_review_of(r), items=items[r["id"]])
        for r in rows
    ]


_REVIEW_COLS = {
    "review_rating": "rating",
    "review_delivery_rating": "delivery_rating",
    "review_comment": "comment",
    "review_updated_at": "updated_at",
}


def _without_review(row: dict) -> dict:
    return {k: v for k, v in row.items() if k not in _REVIEW_COLS}


def _review_of(row: dict) -> OrderReviewOut | None:
    # rating is NOT NULL in order_reviews, so a null here means "no review" (the LEFT JOIN missed).
    if row.get("review_rating") is None:
        return None
    return OrderReviewOut(**{field: row[col] for col, field in _REVIEW_COLS.items()})


async def order_out(db: AsyncSession, order_id: UUID, viewer: Viewer) -> OrderOut:
    row = await repo.order_row(db, order_id)
    if row is None:
        raise NotFound("Order not found.")
    return (await with_items(db, [row], viewer))[0]


# ---------- pricing (#24 and #107 share it) ----------
class PriceChanged(Conflict):
    """#24 with an `expected_payable` that no longer matches the server's bill."""

    code = "price_changed"


@dataclass
class _Priced:
    address: Address
    lines: list[dict]
    bill: billing.Bill
    bill_out: BillOut
    distance_m: int
    rates_used: dict
    rider_pay: int
    coupon_id: UUID | None


def rupees_text(amount: Decimal) -> str:
    """149 -> "149", 12.5 -> "12.50": whole rupees without ".00"."""
    return f"{amount:.0f}" if amount == amount.to_integral_value() else f"{amount:.2f}"


def _address_error(message: str) -> ValidationFailed:
    return ValidationFailed(message, {"address_id": [message]})


_NO_PIN = "Set this address's location on the map first."
_OUT_OF_AREA = "Sorry, this restaurant doesn't deliver to this address."


async def _price_lines(db: AsyncSession, rid: UUID, body: OrderQuoteIn) -> list[dict]:
    """Every cart line priced from DB rows; refuses unavailable dishes, sizes and extras."""
    food_ids = list({i.food_id for i in body.items})
    foods = {f["id"]: f for f in await repo.foods_for_order(db, rid, food_ids)}
    if len(foods) != len(food_ids):
        raise _items_error("A dish in your cart is no longer on this menu.")
    variants: dict[UUID, dict] = {}
    has_variants: set[UUID] = set()
    for v in await menu_repo.variants_of(db, food_ids):
        variants[v["id"]] = v
        has_variants.add(v["food_id"])
    addons = {a["id"]: a for a in await menu_repo.addons_of(db, food_ids)}

    lines: list[dict] = []
    for item in body.items:
        food = foods[item.food_id]
        if not (food["is_available"] and food["is_in_stock"]):
            raise _items_error(f"{food['name']} isn't available right now.")

        variant = None
        if item.variant_id is not None:
            variant = variants.get(item.variant_id)
            if variant is None or variant["food_id"] != food["id"]:
                raise _items_error(f"That size of {food['name']} no longer exists.")
            if not (variant["is_available"] and variant["is_in_stock"]):
                raise _items_error(f"{food['name']} ({variant['name']}) isn't available right now.")
        elif food["id"] in has_variants:
            # Otherwise a dish with sizes could be ordered at its (possibly lower) base price.
            raise _items_error(f"Choose a size for {food['name']}.")

        chosen = []
        for addon_id, qty in item.addon_quantities.items():
            if qty == 0:
                continue
            addon = addons.get(addon_id)
            if addon is None or addon["food_id"] != food["id"] or not addon["is_available"]:
                raise _items_error(f"An extra for {food['name']} isn't available right now.")
            if qty > addon["max_quantity"]:
                raise _items_error(f"{addon['name']}: at most {addon['max_quantity']} per {food['name']}.")
            chosen.append((addon, qty))

        # unit = (variant price or food_pricing.price_after_discount) + add-ons, per unit.
        base = variant["price"] if variant else food["price_after_discount"]
        unit = base + sum((a["price"] * q for a, q in chosen), Decimal("0"))
        lines.append(
            {
                "food_id": food["id"],
                "variant_id": variant["id"] if variant else None,
                "food_name": food["name"],
                "variant_name": variant["name"] if variant else None,
                "quantity": item.quantity,
                "unit_price": unit,
                "line_total": unit * item.quantity,
                "notes": item.notes or None,
                "addons": chosen,
            }
        )
    return lines


def bill_out(bill: billing.Bill, rates: billing.Rates, distance_m: int, coupon_code: str | None) -> BillOut:
    """The `Bill` JSON (rupee strings) for an integer-paise bill."""
    r = billing.rupees
    food_cgst, food_sgst = billing.split_gst(bill.food_gst)
    delivery_cgst, delivery_sgst = billing.split_gst(bill.delivery_gst)
    return BillOut(
        distance_km=billing.distance_km(distance_m),
        item_total=r(bill.item_total),
        packing_charge=r(bill.packing),
        restaurant_discount=r(bill.restaurant_discount),
        food_taxable=r(bill.food_taxable),
        food_gst=r(bill.food_gst),
        food_cgst=r(food_cgst),
        food_sgst=r(food_sgst),
        food_gst_percent=r(rates.food_gst_bps),  # bps / 100 = percent
        delivery_fee_total=r(bill.delivery_fee_total),
        delivery_fee=r(bill.delivery_fee),
        delivery_gst=r(bill.delivery_gst),
        delivery_cgst=r(delivery_cgst),
        delivery_sgst=r(delivery_sgst),
        service_gst_percent=r(rates.service_gst_bps),
        platform_fee=r(bill.platform_fee_total),
        small_order_fee=r(bill.small_order_fee_total),
        small_order_below=r(rates.small_order_below),
        fees_gst=r(bill.fees_gst),
        platform_discount=r(bill.platform_coupon),
        coupon_code=coupon_code,
        total=r(bill.total),
        round_off=r(bill.round_off),
        payable=r(bill.payable),
    )


async def _price(db: AsyncSession, customer: User, body: OrderQuoteIn, *, consume: bool) -> _Priced:
    """The whole bill from DB rows (app/modules/orders/billing.py). `consume=True` (#24) locks and
    uses the coupon in this transaction; `consume=False` (#107) only reads."""
    rid = body.restaurant_id
    if not await restaurants_repo.is_listed(db, rid):
        raise NotFound("Restaurant not found.")
    # Approved + active + accepting orders + inside today's hours (IST), all in the DB function.
    if not await restaurants_repo.is_open_now(db, rid):
        raise Conflict("This restaurant isn't taking orders right now.")
    restaurant = await restaurants_repo.by_id(db, rid)

    address = await repo.address_of(db, customer.id, body.address_id)
    if address is None:
        raise NotFound("Address not found.")
    if address.latitude is None or address.longitude is None:
        raise _address_error(_NO_PIN)

    rates = await billing_service.current_rates(db)
    distance_m = billing.estimate_distance_m(
        float(restaurant.latitude),
        float(restaurant.longitude),
        float(address.latitude),
        float(address.longitude),
    )
    limit = billing.delivery_limit_m(rates, restaurant.delivery_radius_km)
    if limit is None or distance_m > limit:
        raise _address_error(_OUT_OF_AREA)

    lines = await _price_lines(db, rid, body)
    item_total = sum((line["line_total"] for line in lines), Decimal("0"))
    minimum = billing.rupees(rates.minimum_order)
    if item_total < minimum:
        raise _items_error(
            f"Minimum order is ₹{rupees_text(minimum)}. Add ₹{rupees_text(minimum - item_total)} more."
        )

    restaurant_discount = platform_coupon = 0
    coupon = None
    if body.coupon_code:
        coupon, discount = await coupons_service.validate(
            db, code=body.coupon_code, subtotal=item_total, restaurant_id=rid, consume=consume
        )
        # The restaurant's own offer comes off its food before GST; Garuda's comes off the total.
        if coupon.restaurant_id is not None:
            restaurant_discount = billing.paise(discount)
        else:
            platform_coupon = billing.paise(discount)

    try:
        bill = billing.calculate_bill(
            [(billing.paise(line["unit_price"]), line["quantity"]) for line in lines],
            rates,
            distance_m=distance_m,
            commission_bps=billing.percent_to_bps(restaurant.commission_rate_percent),
            packing=billing.paise(restaurant.packing_charge),
            restaurant_discount=restaurant_discount,
            platform_coupon=platform_coupon,
        )
    except billing.OutOfRange as e:  # the limit check above already covers it
        raise _address_error(_OUT_OF_AREA) from e

    r = billing.rupees
    out = bill_out(bill, rates, distance_m, coupon.code if coupon else None)
    radius = restaurant.delivery_radius_km
    rates_used = {
        "minimum_order": str(minimum),
        "food_gst_percent": str(out.food_gst_percent),
        "service_gst_percent": str(out.service_gst_percent),
        "commission_rate_percent": str(restaurant.commission_rate_percent),
        "packing_charge": str(restaurant.packing_charge),
        "rider_base_pay": str(r(rates.rider_base)),
        "rider_base_distance_m": rates.rider_base_distance_m,
        "rider_per_km": str(r(rates.rider_per_km)),
        "platform_fee": str(r(rates.platform_fee)),
        "small_order_fee": str(r(rates.small_order_fee)),
        "small_order_below": str(r(rates.small_order_below)),
        "delivery_radius_km": None if radius is None else str(radius),
        "slabs": [{"max_distance_m": m, "fee": str(r(fee))} for m, fee in rates.slabs],
        "rider_slabs": [{"max_distance_m": m, "rider_pay": str(r(pay))} for m, pay in rates.rider_slabs],
    }
    return _Priced(
        address=address,
        lines=lines,
        bill=bill,
        bill_out=out,
        distance_m=distance_m,
        rates_used=rates_used,
        rider_pay=billing.rider_pay(distance_m, rates),
        coupon_id=coupon.id if coupon else None,
    )


async def quote(db: AsyncSession, customer: User, body: OrderQuoteIn) -> BillOut:
    """#107: the bill #24 would charge for this cart right now. Read-only."""
    return (await _price(db, customer, body, consume=False)).bill_out


async def place_order(db: AsyncSession, customer: User, body: OrderCreateIn) -> tuple[OrderOut, bool]:
    """#24 in one transaction. Every amount is computed here from DB rows (the same pricing as
    #107); the app sends only ids and quantities. Returns (order, created): created is False when
    an idempotent retry matched."""
    if body.idempotency_key:
        existing = await repo.id_by_idempotency_key(db, customer.id, body.idempotency_key)
        if existing:
            return await order_out(db, existing, "customer"), False

    p = await _price(db, customer, body, consume=True)
    b, r = p.bill, billing.rupees
    if body.expected_payable is not None and body.expected_payable != r(b.payable):
        # Raising ends the request without a commit, so the coupon use above is rolled back too.
        raise PriceChanged("The price has changed. Please check the new bill.")

    address = p.address
    line2 = f", {address.address_line2}" if address.address_line2 else ""
    address_text = f"{address.address_line1}{line2}, {address.city}, {address.state} {address.pincode}"
    await set_actor(db, customer.id)  # the status trigger records who placed it
    order_id = await repo.insert_order(
        db,
        {
            "customer_id": customer.id,
            "restaurant_id": body.restaurant_id,
            "delivery_address_id": address.id,
            "delivery_address_text": address_text,
            "delivery_latitude": address.latitude,
            "delivery_longitude": address.longitude,
            "payment_method": body.payment_method,
            # Column meanings since 0011: subtotal = item total, delivery_fee = before GST,
            # tax = food + delivery (+ fee) GST, discount = restaurant offer + Garuda coupon,
            # total = payable; 0018 extra_fees = platform + small-order fee before GST.
            "subtotal": r(b.item_total),
            "packing_charge": r(b.packing),
            "delivery_fee": r(b.delivery_fee),
            "extra_fees": r(b.platform_fee + b.small_order_fee),
            "tax_amount": r(b.food_gst + b.delivery_gst + b.fees_gst),
            "discount_amount": r(b.restaurant_discount + b.platform_coupon),
            "round_off": r(b.round_off),
            "coupon_id": p.coupon_id,
            "total_amount": r(b.payable),  # = orders_total_matches (0011)
            "notes": body.notes or None,
            # ponytail: two concurrent retries with one key -> the loser hits the unique index (400).
            "idempotency_key": body.idempotency_key,
            "distance_m": p.distance_m,
            "bill": json.dumps(p.bill_out.model_dump(mode="json")),
            "rates_used": json.dumps(p.rates_used),
            "commission_amount": r(b.commission),
            "commission_gst": r(b.commission_gst),
            "restaurant_payout": r(b.restaurant_payout),
            "rider_pay": r(p.rider_pay),
        },
    )
    for line in p.lines:
        chosen = line.pop("addons")
        item_id = await repo.insert_item(db, {**line, "order_id": order_id})
        for addon, qty in chosen:
            await repo.insert_item_addon(
                db,
                {
                    "order_item_id": item_id,
                    "addon_id": addon["id"],
                    "addon_name": addon["name"],
                    "unit_price": addon["price"],
                    "quantity": qty,
                },
            )
    if body.payment_method == "cod":
        # An online order stays hidden from the restaurant until it's paid; it is told then (#68/#69).
        await notifications.notify_order_received(db, order_id)
    await db.commit()
    # No publish_order_event here: nobody can be subscribed to an order that didn't exist.
    # The restaurant app finds new orders through #29.
    return await order_out(db, order_id, "customer"), True


async def publish_status(order_id: UUID, status: str, *, tell_customer: bool = True) -> None:
    # Call after commit, never before: watchers must not see an uncommitted status.
    # Also pushes the news to the customer's phone (skipped for the customer's own cancel).
    if tell_customer:
        push.order_status_to_customer(order_id, status)
    try:
        await publish_order_event(order_id, {"type": "status", "status": status})
    except Exception:  # Redis down: the change is saved; apps still see it on their next poll.
        log.warning("order event publish failed", exc_info=True)


async def customer_order(db: AsyncSession, customer: User, order_id: UUID) -> OrderOut:
    """#26: one of the caller's orders plus its status timeline. Anyone else's id gives 404."""
    if not await repo.owns(db, customer.id, order_id):
        raise NotFound("Order not found.")
    order = await order_out(db, order_id, "customer")
    order.status_history = [StatusStepOut(**h) for h in await repo.status_history(db, order_id)]
    return order


async def tracking(db: AsyncSession, user: User, order_id: UUID) -> OrderTrackingOut:
    """#71: map pins for the order's customer (C14) or its assigned rider (D10); anyone else 404."""
    row = await repo.tracking_row(db, order_id, user.id, user.role)
    if row is None:
        raise NotFound("Order not found.")
    delivery = None
    if row["delivery_latitude"] is not None and row["delivery_longitude"] is not None:
        delivery = MapPointOut(latitude=row["delivery_latitude"], longitude=row["delivery_longitude"])
    rider = None
    if row["rider_recorded_at"] is not None:
        rider = RiderPointOut(
            latitude=row["rider_latitude"],
            longitude=row["rider_longitude"],
            heading=row["rider_heading"],
            recorded_at=row["rider_recorded_at"],
        )
    return OrderTrackingOut(
        order_id=row["order_id"],
        status=row["status"],
        restaurant=MapPointOut(latitude=row["restaurant_latitude"], longitude=row["restaurant_longitude"]),
        delivery=delivery,
        rider=rider,
    )


async def cancel_by_customer(
    db: AsyncSession, customer: User, order_id: UUID, body: OrderCancelIn
) -> OrderOut:
    """#27: only while placed or accepted (customer rule; later stages are admin-only)."""
    current = await repo.customer_status_for_update(db, customer.id, order_id)
    if current is None:
        raise NotFound("Order not found.")
    if current not in ("placed", "accepted"):
        raise Conflict(f"This order is already {current.replace('_', ' ')} and can't be cancelled.")
    await set_actor(db, customer.id)  # the trigger stamps cancelled_by/cancelled_at and logs history
    await repo.set_status(db, order_id, "cancelled", None, body.reason or None)
    await notifications.notify_order_cancelled(db, order_id)
    # ponytail: no payment_refunds row yet — cancelling a paid online order doesn't refund it
    # (Razorpay refunds are a follow-up; most cancellations happen before payment anyway).
    await db.commit()
    await publish_status(order_id, "cancelled", tell_customer=False)
    return await customer_order(db, customer, order_id)


async def review(db: AsyncSession, customer: User, order_id: UUID, body: OrderReviewIn) -> None:
    """#28: rate a delivered order; resubmitting updates the same review. The restaurant's and
    the rider's averages are recomputed in the same transaction."""
    if not await repo.owns(db, customer.id, order_id):
        raise NotFound("Order not found.")
    row = await repo.order_row(db, order_id)
    if row["status"] != "delivered":
        raise Conflict("You can rate an order once it's delivered.")
    # No rider on the order -> there is no delivery to rate.
    delivery_rating = body.delivery_rating if row["delivery_partner_name"] is not None else None
    await repo.upsert_review(db, order_id, customer.id, body.rating, delivery_rating, body.comment or None)
    await repo.refresh_ratings(db, order_id)
    await db.commit()


async def admin_orders(db: AsyncSession, status: str | None, page: Page) -> tuple[list[AdminOrderOut], int]:
    """#52: read-only list for admins (A8)."""
    rows, total = await repo.admin_orders(db, status, page.offset, page.page_size)
    return [AdminOrderOut(**r) for r in rows], total


async def customer_orders(db: AsyncSession, customer: User, page: Page) -> tuple[list[OrderOut], int]:
    """#25: only the caller's own orders, with item lines and the rider's name and phone."""
    rows, total = await repo.customer_orders(db, customer.id, page.offset, page.page_size)
    return await with_items(db, rows, "customer"), total


# ---------- restaurant side (R7) ----------
# Which status each restaurant move may start from. Cancelling after "preparing" is admin-only.
_RESTAURANT_FROM = {
    "accepted": {"placed"},
    "preparing": {"accepted"},
    "ready_for_pickup": {"preparing"},
    "cancelled": {"placed", "accepted"},
}


async def _my_restaurant_id(db: AsyncSession, owner: User) -> UUID | None:
    r = await restaurants_repo.by_owner(db, owner.id)
    return r.id if r else None


async def restaurant_orders(db: AsyncSession, owner: User, page: Page) -> tuple[list[OrderOut], int]:
    """#29: the caller's restaurant only. No restaurant yet -> an empty list."""
    rid = await _my_restaurant_id(db, owner)
    if rid is None:
        return [], 0
    rows, total = await repo.restaurant_orders(db, rid, page.offset, page.page_size)
    return await with_items(db, rows, "restaurant_owner"), total


async def set_status(db: AsyncSession, owner: User, order_id: UUID, body: OrderStatusPatch) -> OrderOut:
    """#30. The API decides WHO may make each step; the DB trigger enforces the order of steps."""
    if body.status == "accepted" and body.prep_time_minutes is None:
        # Mirrors orders_accepted_has_prep_time, as a field error instead of a DB 400.
        msg = "Choose a preparation time to accept."
        raise ValidationFailed(msg, {"prep_time_minutes": [msg]})
    rid = await _my_restaurant_id(db, owner)
    current = await repo.status_for_update(db, rid, order_id) if rid else None
    if current is None:
        raise NotFound("Order not found.")  # 404, never 403: another restaurant's order looks missing
    if current not in _RESTAURANT_FROM[body.status]:
        # e.g. the customer cancelled while the owner was choosing a prep time.
        raise Conflict(f"This order is {current.replace('_', ' ')} and can't be moved to that step.")

    await set_actor(db, owner.id)
    await repo.set_status(
        db,
        order_id,
        body.status,
        body.prep_time_minutes if body.status == "accepted" else None,
        body.reason if body.status == "cancelled" else None,
    )
    if body.status == "ready_for_pickup":
        # Same transaction: the riders' "New order available" rows exist only if the step did.
        await notifications.notify_order_available(db, order_id)
    await db.commit()
    await publish_status(order_id, body.status)
    return await order_out(db, order_id, "restaurant_owner")


# Chat (#75 / #76) is open while a rider is assigned and the order is still on its way.
_CHAT_OPEN = ("ready_for_pickup", "out_for_delivery")
# A delivery chat is short; this caps one response (the polling cursor fetches the rest).
_CHAT_LIMIT = 200


def _chat_open(order: dict) -> bool:
    return order["delivery_partner_id"] is not None and order["status"] in _CHAT_OPEN


def _message_out(row: dict, me: UUID) -> OrderMessageOut:
    return OrderMessageOut(
        id=row["id"],
        sender_role=row["sender_role"],
        body=row["body"],
        created_at=row["created_at"],
        is_mine=row["sender_id"] == me,
    )


async def _chat_order(db: AsyncSession, user: User, order_id: UUID) -> dict:
    order = await repo.chat_order(db, order_id, user.id, user.role)
    if order is None:
        raise NotFound("Order not found.")
    return order


async def chat(db: AsyncSession, user: User, order_id: UUID, after: UUID | None) -> OrderChatOut:
    """#75: the order's customer or its assigned rider reads the thread; anyone else 404."""
    order = await _chat_order(db, user, order_id)
    rows = await repo.messages(db, order_id, after, _CHAT_LIMIT)
    return OrderChatOut(
        order_id=order_id,
        status=order["status"],
        can_send=_chat_open(order),
        messages=[_message_out(r, user.id) for r in rows],
    )


async def send_message(db: AsyncSession, user: User, order_id: UUID, body: OrderMessageIn) -> OrderMessageOut:
    """#76: only while the chat is open (rider assigned, not yet delivered or cancelled)."""
    order = await _chat_order(db, user, order_id)
    if not _chat_open(order):
        if order["delivery_partner_id"] is None:
            raise Conflict("Chat opens once a delivery partner picks up this order.")
        raise Conflict("This order is finished, so the chat is closed.")
    row = await repo.insert_message(db, order_id, user.id, user.role, body.body)
    await db.commit()
    out = _message_out(row, user.id)
    try:  # after commit; the apps poll #75, the event is for future WebSocket clients
        await publish_order_event(order_id, {"type": "chat_message", "id": str(out.id)})
    except Exception:
        log.warning("chat event publish failed", exc_info=True)
    return out
