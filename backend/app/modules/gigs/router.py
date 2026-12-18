from uuid import UUID

from fastapi import APIRouter, Depends, Request
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, require_role
from app.core.responses import Page, ok, page_meta, page_params
from app.modules.auth.models import User
from app.modules.gigs import service

router = APIRouter(tags=["gigs"])
rider_only = require_role("delivery_partner")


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
