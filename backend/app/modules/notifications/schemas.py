from datetime import datetime
from typing import Any
from uuid import UUID

from pydantic import BaseModel


class NotificationOut(BaseModel):
    """`Notification` in docs/api-db/README.md section 2.11. `is_read` saves the apps a null check."""

    id: UUID
    title: str
    body: str
    notification_type: str  # e.g. order_available, delivery_completed, account_verified, welcome
    data: dict[str, Any]
    read_at: datetime | None
    created_at: datetime
    is_read: bool


class UnreadCountOut(BaseModel):
    count: int


class ReadAllOut(BaseModel):
    updated: int
