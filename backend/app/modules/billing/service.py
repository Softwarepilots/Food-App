from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import ValidationFailed
from app.modules.admin.models import AdminAuditLog
from app.modules.auth.models import User
from app.modules.billing import repository as repo
from app.modules.billing.models import BillingSettings
from app.modules.billing.schemas import BillingSettingsIn, BillingSettingsOut, SlabOut
from app.modules.orders.billing import Rates, paise, percent_to_bps

_MAX_SLABS = 20  # the 0018 sheet has 11
_MIN_SLAB_KM, _MAX_SLAB_KM = Decimal("0.5"), Decimal(50)  # delivery_slabs CHECK: 1 m-50 km


def km(metres: int) -> Decimal:
    """2000 -> Decimal("2.0"), 2250 -> Decimal("2.25"): at least one decimal, no trailing zeros."""
    d = Decimal(metres) / 1000
    one = d.quantize(Decimal("0.1"))
    return one if one == d else d.normalize()


def metres(km_: Decimal) -> int:
    return int((km_ * 1000).quantize(Decimal(1), ROUND_HALF_UP))


async def current_rates(db: AsyncSession) -> Rates:
    """The rates every bill (#24, #107) uses right now, in paise / bps / metres."""
    s = await repo.settings_row(db)
    rows = await repo.slabs(db)
    slabs = tuple((sl.max_distance_m, paise(sl.fee)) for sl in rows)
    rider_slabs = tuple((sl.max_distance_m, paise(sl.rider_pay)) for sl in rows if sl.rider_pay is not None)
    if s is None:  # 0011 seeds the row; this only guards a hand-deleted one
        return Rates(slabs=slabs, rider_slabs=rider_slabs)
    return Rates(
        rider_slabs=rider_slabs,
        platform_fee=paise(s.platform_fee),
        small_order_fee=paise(s.small_order_fee),
        small_order_below=paise(s.small_order_below),
        minimum_order=paise(s.minimum_order),
        food_gst_bps=percent_to_bps(s.food_gst_percent),
        service_gst_bps=percent_to_bps(s.service_gst_percent),
        rider_base=paise(s.rider_base_pay),
        rider_base_distance_m=s.rider_base_distance_m,
        rider_per_km=paise(s.rider_per_km),
        slabs=slabs,
    )


async def _out(db: AsyncSession, s: BillingSettings) -> BillingSettingsOut:
    return BillingSettingsOut(
        minimum_order=s.minimum_order,
        food_gst_percent=s.food_gst_percent,
        service_gst_percent=s.service_gst_percent,
        rider_base_pay=s.rider_base_pay,
        rider_base_distance_km=km(s.rider_base_distance_m),
        rider_per_km=s.rider_per_km,
        rider_cash_limit=s.rider_cash_limit,
        platform_fee=s.platform_fee,
        small_order_fee=s.small_order_fee,
        small_order_below=s.small_order_below,
        slabs=[
            SlabOut(max_distance_km=km(sl.max_distance_m), fee=sl.fee, rider_pay=sl.rider_pay)
            for sl in await repo.slabs(db)
        ],
        updated_at=s.updated_at,
    )


async def _row(db: AsyncSession, *, for_update: bool = False) -> BillingSettings:
    s = await repo.settings_row(db, for_update=for_update)
    if s is None:  # only if someone deleted the seeded row: put the defaults back
        s = BillingSettings(id=1)
        db.add(s)
        await db.flush()
        await db.refresh(s)
    return s


async def get_settings(db: AsyncSession) -> BillingSettingsOut:
    """#108."""
    return await _out(db, await _row(db))


def _slab_errors(body: BillingSettingsIn) -> list[str]:
    errors = []
    if not 1 <= len(body.slabs) <= _MAX_SLABS:
        errors.append(f"Add between 1 and {_MAX_SLABS} distance slabs.")
    for i, sl in enumerate(body.slabs, start=1):
        if not _MIN_SLAB_KM <= sl.max_distance_km <= _MAX_SLAB_KM:
            errors.append(f"Slab {i}: distance must be between 0.5 and 50 km.")
        if sl.fee < 0:
            errors.append(f"Slab {i}: the fee can't be negative.")
        if sl.rider_pay is not None and sl.rider_pay < 0:
            errors.append(f"Slab {i}: the Pilot pay can't be negative.")
    for i, (a, b) in enumerate(zip(body.slabs, body.slabs[1:], strict=False), start=2):
        if metres(b.max_distance_km) <= metres(a.max_distance_km):
            errors.append(f"Slab {i}: each distance must be longer than the one before.")
        if b.fee < a.fee:
            errors.append(f"Slab {i}: a longer distance can't cost less than a shorter one.")
    return errors


async def update_settings(
    db: AsyncSession, admin: User, body: BillingSettingsIn, ip: str | None
) -> BillingSettingsOut:
    """#109: replace the rates and every slab in one transaction, audited. Orders already placed
    keep the rates they were billed with (orders.rates_used)."""
    errors = _slab_errors(body)
    if errors:
        raise ValidationFailed(errors[0], {"slabs": errors})

    s = await _row(db, for_update=True)  # one admin at a time
    before = (await _out(db, s)).model_dump(mode="json", exclude={"updated_at"})
    s.minimum_order = body.minimum_order
    s.food_gst_percent = body.food_gst_percent
    s.service_gst_percent = body.service_gst_percent
    s.rider_base_pay = body.rider_base_pay
    s.rider_base_distance_m = metres(body.rider_base_distance_km)
    s.rider_per_km = body.rider_per_km
    if body.rider_cash_limit is not None:
        s.rider_cash_limit = body.rider_cash_limit
    # Optional so an older admin app still saves (absent = keep the current value).
    for field in ("platform_fee", "small_order_fee", "small_order_below"):
        value = getattr(body, field)
        if value is not None:
            setattr(s, field, value)
    await repo.replace_slabs(db, [(metres(sl.max_distance_km), sl.fee, sl.rider_pay) for sl in body.slabs])
    await db.flush()
    await db.refresh(s)
    after = (await _out(db, s)).model_dump(mode="json", exclude={"updated_at"})
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="billing.settings",
            entity_type="billing_settings",
            entity_id=None,
            old_values=before,
            new_values=after,
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(s)
    return await _out(db, s)
