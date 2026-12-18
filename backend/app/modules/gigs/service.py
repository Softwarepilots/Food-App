from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import Conflict, NotFound, PermissionDenied
from app.core.responses import Page
from app.modules.auth.models import User
from app.modules.gigs import repository as repo
from app.modules.gigs.schemas import ShiftOut
from app.modules.riders import repository as riders_repo

# booked_count is never written here: the shift_bookings trigger owns it.


async def _partner(db: AsyncSession, rider: User) -> dict:
    p = await riders_repo.partner_of(db, rider.id)
    if p is None:
        raise NotFound("You haven't set up your rider profile yet.")
    return p


def _out(row: dict) -> ShiftOut:
    return ShiftOut(**{k: v for k, v in row.items() if k != "has_started"})


async def upcoming(db: AsyncSession, rider: User, page: Page) -> tuple[list[ShiftOut], int]:
    """P1."""
    await _partner(db, rider)
    rows, total = await repo.upcoming(db, rider.id, page.offset, page.page_size)
    return [_out(r) for r in rows], total


async def mine(db: AsyncSession, rider: User) -> list[ShiftOut]:
    """P2."""
    await _partner(db, rider)
    return [_out(r) for r in await repo.mine(db, rider.id)]


async def book(db: AsyncSession, rider: User, shift_id: UUID) -> ShiftOut:
    """P3. Only verified riders can work, so only they can book."""
    if not (await _partner(db, rider))["is_verified"]:
        raise PermissionDenied("An admin must verify your profile before you can book gigs.")
    shift = await repo.one(db, rider.id, shift_id)
    if shift is None:
        raise NotFound("Gig not found.")
    if shift["has_started"]:
        raise Conflict("This gig has already started.")
    if shift["is_booked_by_me"]:
        raise Conflict("You've already booked this gig.")
    if shift["is_full"]:
        raise Conflict("This gig is full.")  # the trigger still guards the race for the last place
    # ponytail: two taps at once -> the loser hits shift_bookings_one_active (400, not 409).
    await repo.book(db, rider.id, shift_id)  # full -> trigger P0001 -> 409
    await db.commit()
    return _out(await repo.one(db, rider.id, shift_id))


async def cancel(db: AsyncSession, rider: User, shift_id: UUID) -> ShiftOut:
    """P4. Only before the slot starts; the freed place goes back on the board."""
    await _partner(db, rider)
    shift = await repo.one(db, rider.id, shift_id)
    if shift is None:
        raise NotFound("Gig not found.")
    if shift["has_started"]:
        raise Conflict("This gig has already started and can't be cancelled.")
    if not await repo.cancel(db, rider.id, shift_id):
        raise NotFound("You haven't booked this gig.")
    await db.commit()
    return _out(await repo.one(db, rider.id, shift_id))
