from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.rate_limit import client_ip
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.gigs import service
from app.modules.gigs.schemas import ShiftCreateIn

router = APIRouter(tags=["gigs"])
rider_only = require_role("delivery_partner")
admin_only = require_role("admin")


@router.get("/delivery/shifts/")
async def upcoming(
    request: Request,
    page: Page = Depends(page_params),
    rider: User = Depends(rider_only),
    db: AsyncSession = Depends(get_db),
):
    """P1: D7 slots that haven't ended, soonest first, with `is_booked_by_me`."""
    rows, total = await service.upcoming(db, rider, page)
    return ok(rows, page_meta(request, page, total))


@router.get("/delivery/shifts/mine/")
async def mine(rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """P2: the rider's upcoming booked slots."""
    return ok(await service.mine(db, rider))


@router.post("/delivery/shifts/{shift_id}/book/")
async def book(shift_id: UUID, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """P3: book one slot. Full or already booked -> 409; unverified -> 403."""
    return ok(await service.book(db, rider, shift_id))


@router.post("/delivery/shifts/{shift_id}/cancel/")
async def cancel(shift_id: UUID, rider: User = Depends(rider_only), db: AsyncSession = Depends(get_db)):
    """P4: cancel a booking before the slot starts."""
    return ok(await service.cancel(db, rider, shift_id))


@router.get("/delivery/admin/shifts/")
async def admin_list(
    request: Request,
    page: Page = Depends(page_params),
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#73: gig slots that haven't ended, soonest first."""
    rows, total = await service.admin_list(db, admin, page)
    return ok(rows, page_meta(request, page, total))


@router.post("/delivery/admin/shifts/", status_code=201)
async def admin_create(
    body: ShiftCreateIn,
    request: Request,
    admin: User = Depends(admin_only),
    db: AsyncSession = Depends(get_db),
):
    """#74: open a gig slot riders can book. Same city + date + start time -> 409."""
    return ok(await service.create(db, admin, body, client_ip(request)))
