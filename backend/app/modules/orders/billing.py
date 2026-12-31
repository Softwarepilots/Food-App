"""Garuda's bill: GST, distance slabs, restaurant payout and rider pay. Pure functions, no I/O.

Ported from food_backend's orders/billing.py (Dec 2026, fee mode "all_in"): one delivery fee per
distance slab with GST already inside it, flat food GST; since 0018 also a platform fee and a
small-order fee, both with service GST inside, and the Pilot's pay per slab. Everything inside is
integer paise so rounding happens in exactly the places listed below; callers convert at the edges
with `paise()` / `rupees()`. The rates come from billing_settings + delivery_slabs (#108/#109).
"""

import math
from dataclasses import dataclass
from decimal import ROUND_HALF_UP, Decimal

BPS = 10_000  # 100% = 10,000 basis points, so 5% = 500
# Straight-line distance x this ~ road distance. ponytail: an estimate, no maps API (decided Dec 2026).
ROAD_FACTOR = 1.3
_EARTH_M = 6_371_000


class OutOfRange(ValueError):
    """The address is beyond the last delivery slab."""


@dataclass(frozen=True)
class Rates:
    """The admin-editable rates, in paise / basis points / metres."""

    minimum_order: int = 14900
    food_gst_bps: int = 500
    service_gst_bps: int = 1800
    rider_base: int = 2000
    rider_base_distance_m: int = 2000
    rider_per_km: int = 600
    # (up to this many metres, fee including GST), shortest first. The last slab is the area limit.
    slabs: tuple[tuple[int, int], ...] = ((2000, 2500), (4000, 3500), (6000, 4900), (8000, 6500))
    # 0018: (up to this many metres, the Pilot's pay) for slabs that set one; empty = the formula.
    rider_slabs: tuple[tuple[int, int], ...] = ()
    # 0018: every order's platform fee, and the small-order fee when the food total (items) is
    # below small_order_below; both GST inside. 0 = off.
    platform_fee: int = 0
    small_order_fee: int = 0
    small_order_below: int = 0

    @property
    def max_distance_m(self) -> int | None:
        return self.slabs[-1][0] if self.slabs else None


@dataclass(frozen=True)
class Bill:
    """One order's money, in paise. `total` is before rounding; `payable` is what the customer pays."""

    item_total: int
    packing: int
    restaurant_discount: int
    food_taxable: int
    food_gst: int
    delivery_fee_total: int  # the slab fee, GST included
    delivery_fee: int  # before GST
    delivery_gst: int
    platform_coupon: int
    platform_fee_total: int  # GST included: the customer's "Platform fee" line
    platform_fee: int  # before GST
    small_order_fee_total: int  # GST included, 0 unless the food total is under the threshold
    small_order_fee: int  # before GST
    fees_gst: int  # the GST inside both fees
    total: int
    round_off: int
    payable: int
    commission: int
    commission_gst: int
    restaurant_payout: int


def _div(n: int, d: int) -> int:
    """Divide non-negative integers, rounding half up."""
    return (2 * n + d) // (2 * d)


def split_gst(gst: int) -> tuple[int, int]:
    """(CGST, SGST): same-state orders only. The odd paisa goes to SGST."""
    cgst = gst // 2
    return cgst, gst - cgst


def paise(amount: Decimal) -> int:
    return int((amount * 100).quantize(Decimal(1), ROUND_HALF_UP))


def rupees(amount: int) -> Decimal:
    return (Decimal(amount) / 100).quantize(Decimal("0.01"))


def percent_to_bps(percent: Decimal) -> int:
    return int((percent * 100).quantize(Decimal(1), ROUND_HALF_UP))


def straight_distance_m(lat1: float, lng1: float, lat2: float, lng2: float) -> int:
    """Haversine metres, rounded half up."""
    p1, l1, p2, l2 = map(math.radians, (lat1, lng1, lat2, lng2))
    h = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin((l2 - l1) / 2) ** 2
    return math.floor(2 * _EARTH_M * math.asin(math.sqrt(min(h, 1))) + 0.5)


def estimate_distance_m(lat1: float, lng1: float, lat2: float, lng2: float) -> int:
    """Estimated road distance: haversine metres (rounded) x ROAD_FACTOR, rounded half up.
    #13's SQL filter uses the same formula (restaurants/repository.py) so the lists agree."""
    return math.floor(straight_distance_m(lat1, lng1, lat2, lng2) * ROAD_FACTOR + 0.5)


def delivery_limit_m(rates: Rates, radius_km: Decimal | None) -> int | None:
    """How far the restaurant delivers: the last slab, or its own radius (#106) when shorter."""
    limit = rates.max_distance_m
    if radius_km is not None:
        radius_m = int(radius_km * 1000)
        limit = radius_m if limit is None else min(limit, radius_m)
    return limit


def slab_fee(distance_m: int, rates: Rates) -> int:
    for limit, fee in rates.slabs:
        if distance_m <= limit:
            return fee
    raise OutOfRange("Address is outside the delivery area")


def rider_pay(distance_m: int, rates: Rates) -> int:
    """One trip: the Pilot's pay for the slab the distance falls in (0018 rate card); without
    slab pay (or past the last one), base pay for the first rider_base_distance_m, then
    rider_per_km per km after."""
    if distance_m < 0:
        raise ValueError("Invalid trip")
    for limit, pay in rates.rider_slabs:
        if distance_m <= limit:
            return pay
    extra = _div(max(distance_m - rates.rider_base_distance_m, 0) * rates.rider_per_km, 1000)
    return rates.rider_base + extra


def calculate_bill(
    items: list[tuple[int, int]],
    rates: Rates,
    *,
    distance_m: int,
    commission_bps: int,
    packing: int = 0,
    restaurant_discount: int = 0,
    platform_coupon: int = 0,
) -> Bill:
    """items: (unit price in paise, quantity), prices read from the DB.
    restaurant_discount: the restaurant's own offer, before GST, lowers its payout.
    platform_coupon: Garuda's coupon, taken off after GST; the restaurant's payout is unaffected."""
    if not items or any(p < 0 or q < 1 for p, q in items):
        raise ValueError("Items need a valid price and quantity")
    if min(packing, restaurant_discount, platform_coupon, commission_bps) < 0:
        raise ValueError("Amounts cannot be negative")
    if distance_m < 0:
        raise ValueError("Distance cannot be negative")
    gross = slab_fee(distance_m, rates)  # also enforces the area limit

    item_total = sum(p * q for p, q in items)
    discount = min(restaurant_discount, item_total + packing)
    food_taxable = item_total + packing - discount
    food_gst = _div(food_taxable * rates.food_gst_bps, BPS)

    delivery = _div(gross * BPS, BPS + rates.service_gst_bps)
    delivery_gst = gross - delivery

    platform_gross = rates.platform_fee
    small_gross = rates.small_order_fee if item_total < rates.small_order_below else 0
    platform_pre = _div(platform_gross * BPS, BPS + rates.service_gst_bps)
    small_pre = _div(small_gross * BPS, BPS + rates.service_gst_bps)
    fees_gst = platform_gross + small_gross - platform_pre - small_pre

    before_coupon = food_taxable + food_gst + delivery + delivery_gst + platform_gross + small_gross
    coupon = min(platform_coupon, before_coupon)
    total = before_coupon - coupon
    payable = _div(total, 100) * 100  # nearest whole rupee, half up

    commission = _div(food_taxable * commission_bps, BPS)
    commission_gst = _div(commission * rates.service_gst_bps, BPS)
    return Bill(
        item_total=item_total,
        packing=packing,
        restaurant_discount=discount,
        food_taxable=food_taxable,
        food_gst=food_gst,
        delivery_fee_total=gross,
        delivery_fee=delivery,
        delivery_gst=delivery_gst,
        platform_coupon=coupon,
        platform_fee_total=platform_gross,
        platform_fee=platform_pre,
        small_order_fee_total=small_gross,
        small_order_fee=small_pre,
        fees_gst=fees_gst,
        total=total,
        round_off=payable - total,
        payable=payable,
        commission=commission,
        commission_gst=commission_gst,
        restaurant_payout=food_taxable - commission - commission_gst,
    )


def distance_km(distance_m: int) -> Decimal:
    """3412 -> Decimal("3.4") (one decimal, half up) for the bill."""
    return (Decimal(distance_m) / 1000).quantize(Decimal("0.1"), ROUND_HALF_UP)
