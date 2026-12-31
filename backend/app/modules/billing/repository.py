from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.billing.models import BillingSettings, DeliverySlab


async def settings_row(db: AsyncSession, *, for_update: bool = False) -> BillingSettings | None:
    q = select(BillingSettings).where(BillingSettings.id == 1)
    return await db.scalar(q.with_for_update() if for_update else q)


async def slabs(db: AsyncSession) -> list[DeliverySlab]:
    return list(await db.scalars(select(DeliverySlab).order_by(DeliverySlab.max_distance_m)))


async def replace_slabs(db: AsyncSession, rows: list[tuple[int, object, object]]) -> None:
    """Delete every slab and insert `rows` ((max_distance_m, fee, rider_pay)), in the caller's
    transaction."""
    await db.execute(delete(DeliverySlab))
    db.add_all(DeliverySlab(max_distance_m=m, fee=fee, rider_pay=pay) for m, fee, pay in rows)
    await db.flush()
