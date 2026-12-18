from uuid import UUID

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import NotFound
from app.modules.auth.models import User
from app.modules.users.models import Address
from app.modules.users.schemas import AddressIn, AddressPatch


async def _clear_default(db: AsyncSession, user_id: UUID) -> None:
    # Must run before setting a new default: a partial unique index allows one default per user.
    await db.execute(
        update(Address).where(Address.user_id == user_id, Address.is_default).values(is_default=False)
    )
    await db.flush()


async def _owned(db: AsyncSession, user: User, address_id: UUID) -> Address:
    # Filtering by user_id means another user's id returns 404, never leaks existence.
    addr = await db.scalar(select(Address).where(Address.id == address_id, Address.user_id == user.id))
    if addr is None:
        raise NotFound("Address not found.")
    return addr


async def list_addresses(db: AsyncSession, user: User) -> list[Address]:
    rows = await db.scalars(
        select(Address)
        .where(Address.user_id == user.id)
        .order_by(Address.is_default.desc(), Address.created_at.desc())
    )
    return list(rows)


async def create_address(db: AsyncSession, user: User, body: AddressIn) -> Address:
    count = await db.scalar(select(func.count()).select_from(Address).where(Address.user_id == user.id))
    make_default = body.is_default or count == 0  # first address is the default
    if make_default:
        await _clear_default(db, user.id)
    addr = Address(user_id=user.id, **body.model_dump(exclude={"is_default"}), is_default=make_default)
    db.add(addr)
    await db.commit()
    await db.refresh(addr)
    return addr


async def update_address(db: AsyncSession, user: User, address_id: UUID, body: AddressPatch) -> Address:
    addr = await _owned(db, user, address_id)
    changes = body.model_dump(exclude_unset=True)
    if changes.pop("is_default", None):
        await _clear_default(db, user.id)
        addr.is_default = True
    for field, value in changes.items():
        setattr(addr, field, value)
    await db.commit()
    await db.refresh(addr)
    return addr


async def delete_address(db: AsyncSession, user: User, address_id: UUID) -> None:
    addr = await _owned(db, user, address_id)
    await db.delete(addr)
    await db.commit()
