from datetime import datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints

Note = Annotated[str, StringConstraints(strip_whitespace=True, max_length=500)]


class OrderItemIn(BaseModel):
    """One cart line. Only ids and quantities: every price is read from the DB."""

    food_id: UUID
    variant_id: UUID | None = None
    quantity: Annotated[int, Field(ge=1, le=20)]  # order_items.quantity CHECK (C-N17)
    # {addon_id: qty per unit}. 0 means "not chosen" (the app may send it); the service drops it.
    addon_quantities: dict[UUID, Annotated[int, Field(ge=0, le=20)]] = Field(default_factory=dict)
    notes: Note | None = None


class OrderCreateIn(BaseModel):
    """#24 place an order. No amounts here on purpose (never trust client totals)."""

    restaurant_id: UUID
    address_id: UUID
    payment_method: Literal["cod", "online"]
    notes: Note | None = None
    coupon_code: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1)] | None = None
    # A retry with the same key returns the first order instead of placing a second one.
    idempotency_key: UUID | None = None
    items: Annotated[list[OrderItemIn], Field(min_length=1, max_length=50)]


class OrderStatusPatch(BaseModel):
    """#30. Only the steps a restaurant may make; out_for_delivery/delivered belong to riders."""

    status: Literal["accepted", "preparing", "ready_for_pickup", "cancelled"]
    prep_time_minutes: Annotated[int, Field(ge=1, le=180)] | None = None  # orders CHECK 1-180
    reason: Note | None = None  # stored as cancellation_reason when rejecting


class OrderCancelIn(BaseModel):
    reason: Note | None = None


class OrderReviewIn(BaseModel):
    """#28. Ranges mirror the order_reviews CHECKs."""

    rating: Annotated[int, Field(ge=1, le=5)]
    delivery_rating: Annotated[int, Field(ge=1, le=5)] | None = None
    comment: Annotated[str, StringConstraints(strip_whitespace=True, max_length=1000)] | None = None


class OrderReviewOut(BaseModel):
    """The order's review (#28), as stored. Null on `Order` until the customer rates it."""

    rating: int
    delivery_rating: int | None
    comment: str | None
    updated_at: datetime


class StatusStepOut(BaseModel):
    to_status: str
    changed_at: datetime


class AdminOrderOut(BaseModel):
    """#52 row: the A8 table columns only (no items, address or phone)."""

    id: UUID
    order_number: str
    restaurant_name: str
    customer_name: str | None
    status: str
    total_amount: Decimal
    created_at: datetime


OrderStatusName = Literal[
    "placed", "accepted", "preparing", "ready_for_pickup", "out_for_delivery", "delivered", "cancelled"
]


class OrderItemOut(BaseModel):
    id: UUID
    food_name: str
    variant_name: str | None
    addon_names: list[str]
    quantity: int
    unit_price: Decimal
    line_total: Decimal
    notes: str | None


class OrderOut(BaseModel):
    """`Order` in docs/api-db/README.md section 2.5."""

    id: UUID
    order_number: str
    restaurant_id: UUID
    restaurant_name: str
    restaurant_image_url: str | None
    items: list[OrderItemOut]
    delivery_address_text: str
    status: str
    payment_status: str
    payment_method: str
    subtotal: Decimal
    delivery_fee: Decimal
    tax_amount: Decimal
    discount_amount: Decimal
    coupon_code: str | None
    total_amount: Decimal
    notes: str | None
    created_at: datetime
    accept_deadline: datetime | None
    estimated_prep_minutes: int | None
    estimated_delivery_at: datetime | None
    delivery_partner_name: str | None
    delivery_partner_phone: str | None
    customer_name: str | None
    customer_phone: str | None
    review: OrderReviewOut | None = None
    # Filled by #26 only (the C14 timeline); lists leave it empty.
    status_history: list[StatusStepOut] = []


class MapPointOut(BaseModel):
    latitude: Decimal
    longitude: Decimal


class RiderPointOut(MapPointOut):
    heading: Decimal | None
    recorded_at: datetime


class OrderTrackingOut(BaseModel):
    """#71 `OrderTracking`: the pins for the C14 / D10 tracking map. `rider` is set only while the
    order is out for delivery and the rider has shared a point; `delivery` is null for orders
    placed before the address had coordinates."""

    order_id: UUID
    status: str
    restaurant: MapPointOut
    delivery: MapPointOut | None
    rider: RiderPointOut | None


ChatText = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]


class OrderMessageIn(BaseModel):
    """#76. Length mirrors the order_messages.body CHECK (1-500 after trimming)."""

    body: ChatText


class OrderMessageOut(BaseModel):
    id: UUID
    sender_role: Literal["customer", "delivery_partner"]
    body: str
    created_at: datetime
    is_mine: bool


class OrderChatOut(BaseModel):
    """#75 `OrderChat`: the customer <-> rider thread of one order. `can_send` is true only while a
    rider is assigned and the order is not finished (ready_for_pickup / out_for_delivery);
    afterwards the history stays readable."""

    order_id: UUID
    status: str
    can_send: bool
    messages: list[OrderMessageOut]
