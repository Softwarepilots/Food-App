import json
import re
from uuid import UUID

from redis.asyncio import Redis
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.exceptions import AppError, NotFound
from app.modules.auth.models import User
from app.modules.users import google_geocoding
from app.modules.users.models import Address
from app.modules.users.schemas import AddressIn, AddressPatch, PlaceOut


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


# ---------- #122 reverse geocoding ----------
class GeocodingNotConfigured(AppError):
    status_code, code = 503, "not_configured"


# ~11 m cells: a pin nudged a few metres reuses the answer (Google bills per request).
_GEO_CACHE_TTL = 30 * 24 * 3600


def place_from_google(results: list[dict]) -> PlaceOut | None:
    """Google's results (most specific first) -> one address. A part missing from the first
    result is taken from the next one that has it. The title is the place people call
    home (neighbourhood / sublocality / village), not the road, like Swiggy's pill."""
    if not results:
        return None
    parts: dict[str, str] = {}
    for result in results:
        for comp in result.get("address_components", []):
            for kind in comp.get("types", []):
                parts.setdefault(kind, comp.get("long_name", ""))

    def pick(*kinds: str) -> str | None:
        return next((parts[k] for k in kinds if parts.get(k)), None)

    road = pick("route")
    place = pick("neighborhood", "sublocality_level_2", "sublocality_level_1", "sublocality")
    town = pick("locality")
    district = pick("administrative_area_level_3", "administrative_area_level_2")
    title = place or town or road or district or ""
    # The city line: the town, unless the town is already the title (a village), then the district.
    city = town if town and town != title else (district or town or "")
    pin = re.sub(r"\D", "", pick("postal_code") or "")
    return PlaceOut(
        title=title,
        house_number=pick("street_number", "premise"),
        area=", ".join(x for x in (road, place or (town if title == town else None)) if x),
        city=city,
        state=pick("administrative_area_level_1") or "",
        pincode=pin if len(pin) == 6 else "",
    )


async def reverse_geocode(redis: Redis, lat: float, lng: float) -> PlaceOut | None:
    """#122. Cached in Redis per ~11 m cell for 30 days (a miss included)."""
    if not google_geocoding.configured():
        raise GeocodingNotConfigured("Address lookup isn't set up on the server.")
    key = f"geo:rev:{lat:.4f}:{lng:.4f}"
    cached = await redis.get(key)
    if cached is not None:
        data = json.loads(cached)
        return None if data is None else PlaceOut(**data)
    place = place_from_google(await google_geocoding.reverse(lat, lng))
    await redis.set(key, json.dumps(None if place is None else place.model_dump()), ex=_GEO_CACHE_TTL)
    return place
