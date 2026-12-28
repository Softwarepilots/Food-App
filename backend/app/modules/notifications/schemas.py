from datetime import datetime
from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, Field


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


class DeviceIn(BaseModel):
    """#123. `platform` matches the user_device_tokens CHECK."""

    token: str = Field(min_length=20, max_length=4096)
    platform: Literal["android", "ios", "web"]
