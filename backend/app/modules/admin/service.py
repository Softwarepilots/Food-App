from datetime import UTC, datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import Conflict, NotFound
from app.core.responses import Page
from app.modules.admin import repository as repo
from app.modules.admin.models import AdminAuditLog
from app.modules.admin.schemas import DashboardStatsOut, RevenueCountsOut
from app.modules.auth.models import User
from app.modules.auth.repository import revoke_all_refresh_tokens
from app.modules.restaurants import service as restaurants_service

TOP_RESTAURANTS_LIMIT = 10


async def list_users(
    db: AsyncSession, page: Page, role: str | None, search: str | None
) -> tuple[list[User], int]:
    q = select(User)
    if role:
        q = q.where(User.role == role)
    if search:
        # Matches the users_search_trgm_idx expression, so the index is used.
        haystack = User.full_name + " " + func.coalesce(User.email, "") + " " + User.phone_number
        escaped = search.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        q = q.where(haystack.ilike(f"%{escaped}%", escape="\\"))  # bound parameter, not raw SQL
    total = await db.scalar(select(func.count()).select_from(q.subquery()))
    rows = await db.scalars(q.order_by(User.created_at.desc()).offset(page.offset).limit(page.page_size))
    return list(rows), total or 0


async def set_user_status(
    db: AsyncSession, admin: User, user_id: UUID, is_active: bool, ip: str | None
) -> User:
    user = await db.get(User, user_id, with_for_update=True)
    if user is None:
        raise NotFound("User not found.")
    # N1: an admin locking themself out needs another admin to undo it; the
    # protect_last_admin trigger only covers the very last one.
    if user.id == admin.id:
        raise Conflict("You can't change the status of your own account.")
    old = user.is_active
    user.is_active = is_active  # trigger protect_last_admin raises -> 409 via the DBAPIError handler
    if not is_active:
        await revoke_all_refresh_tokens(db, user.id, datetime.now(UTC))
    db.add(
        AdminAuditLog(
            admin_id=admin.id,
            action="user.status",
            entity_type="user",
            entity_id=user.id,
            old_values={"is_active": old},
            new_values={"is_active": is_active},
            ip_address=ip,
        )
    )
    await db.commit()
    await db.refresh(user)
    return user


def _group(row: dict, prefix: str) -> dict:
    # The view's flat columns (users_total, users_customer, ...) -> {"total": .., "customer": ..}.
    return {k.removeprefix(prefix): v for k, v in row.items() if k.startswith(prefix)}


async def dashboard_stats(db: AsyncSession) -> DashboardStatsOut:
    """#44: the platform figures, grouped the way the A4/A1 cards are."""
    row = await repo.dashboard_stats(db)
    # coalesce(sum, 0) gives "0" on a day with no deliveries; money is always 2 places.
    row["orders_today_revenue"] = Decimal(row["orders_today_revenue"]).quantize(Decimal("0.01"))
    total_delivered = Decimal(row.pop("orders_total_delivered_revenue")).quantize(Decimal("0.01"))
    total_commission = Decimal(row.pop("orders_total_commission")).quantize(Decimal("0.01"))
    return DashboardStatsOut(
        users=_group(row, "users_"),
        restaurants=_group(row, "restaurants_"),
        orders=_group(row, "orders_"),
        delivery=_group(row, "delivery_"),
        revenue=RevenueCountsOut(total_delivered=total_delivered, total_commission=total_commission),
        top_restaurants=await restaurants_service.top_restaurants(db, TOP_RESTAURANTS_LIMIT),
    )
