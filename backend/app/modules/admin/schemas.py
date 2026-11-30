from datetime import datetime
from decimal import Decimal
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class AdminUserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    full_name: str
    email: str | None
    phone_number: str
    role: str
    is_active: bool
    created_at: datetime


class UserStatusIn(BaseModel):
    is_active: bool


# ---------- A4 dashboard (#44) ----------
class UserCountsOut(BaseModel):
    total: int
    customer: int
    restaurant_owner: int
    delivery_partner: int
    admin: int


class RestaurantCountsOut(BaseModel):
    total: int
    pending: int
    approved: int
    rejected: int


class OrderCountsOut(BaseModel):
    active: int
    today_count: int
    today_revenue: Decimal  # delivered today (Asia/Kolkata)
    total: int


class DeliveryCountsOut(BaseModel):
    online: int  # status <> offline (on_delivery counts as working)
    unverified: int
    total: int


class DashboardStatsOut(BaseModel):
    users: UserCountsOut
    restaurants: RestaurantCountsOut
    orders: OrderCountsOut
    delivery: DeliveryCountsOut
