from uuid import UUID

from fastapi import APIRouter, Depends, Query
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_db, get_redis, require_role
from app.core.rate_limit import limit_by_ip
from app.core.responses import ok
from app.modules.auth.models import User
from app.modules.users import service
from app.modules.users.schemas import AddressIn, AddressOut, AddressPatch

# The apps call these under /auth/addresses/ (API doc 2.2, endpoints 9-12).
router = APIRouter(prefix="/auth/addresses", tags=["addresses"])
customer = require_role("customer")


@router.get("/geocode/", dependencies=[Depends(limit_by_ip("geocode", 120, 3600))])
async def reverse_geocode(
    lat: float = Query(ge=-90, le=90),
    lng: float = Query(ge=-180, le=180),
    _: User = Depends(customer),
    redis: Redis = Depends(get_redis),
):
    """#122: the address at a map point (Google Geocoding), for Home's location pill and the
    Add Address pin. `null` = nothing there. Not set up on the server: 503 `not_configured`
    (the app then asks OpenStreetMap). Rate-limited per IP: each miss costs a Google call."""
    return ok(await service.reverse_geocode(redis, lat, lng))


@router.get("/")
async def list_addresses(user: User = Depends(customer), db: AsyncSession = Depends(get_db)):
    return ok([AddressOut.model_validate(a) for a in await service.list_addresses(db, user)])


@router.post("/", status_code=201)
async def create_address(body: AddressIn, user: User = Depends(customer), db: AsyncSession = Depends(get_db)):
    return ok(AddressOut.model_validate(await service.create_address(db, user, body)))


@router.patch("/{address_id}/")
async def update_address(
    address_id: UUID, body: AddressPatch, user: User = Depends(customer), db: AsyncSession = Depends(get_db)
):
    return ok(AddressOut.model_validate(await service.update_address(db, user, address_id, body)))


@router.delete("/{address_id}/")
async def delete_address(
    address_id: UUID, user: User = Depends(customer), db: AsyncSession = Depends(get_db)
):
    await service.delete_address(db, user, address_id)
    return ok(None)
