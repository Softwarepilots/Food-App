from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_current_user, get_db
from app.core.rate_limit import limit_by_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.notifications import service
from app.modules.notifications.schemas import DeviceIn

router = APIRouter(tags=["notifications"])


@router.post("/notifications/devices/", dependencies=[Depends(limit_by_ip("push-device", 60, 3600))])
async def register_device(
    body: DeviceIn, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    """#123: save this phone's FCM token for push. Signing out deletes the token on the phone,
    so FCM rejects it next time and the server marks it inactive."""
    await service.register_device(db, user, body)
    return ok(None)


@router.get("/notifications/")
async def list_notifications(
    request: Request,
    page: Page = Depends(page_params),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """#94: the caller's notifications, newest first."""
    rows, total = await service.list_mine(db, user, page)
    return ok(rows, page_meta(request, page, total))


@router.get("/notifications/unread-count/")
async def unread_count(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """#95: the bell badge."""
    return ok(await service.unread_count(db, user))


@router.post("/notifications/read-all/")
async def read_all(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """#97: mark every unread one read. Returns how many changed."""
    return ok(await service.mark_all_read(db, user))


@router.post("/notifications/{notification_id}/read/")
async def read_one(
    notification_id: UUID, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    """#96: mark one read. Someone else's: 404."""
    return ok(await service.mark_read(db, user, notification_id))
