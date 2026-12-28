"""#122 reverse geocoding: Google's reply -> address parts, the Redis cache, and its guards."""

import pytest

from app.modules.users import service
from app.modules.users.service import GeocodingNotConfigured, place_from_google


def _comp(name: str, *types: str) -> dict:
    return {"long_name": name, "short_name": name, "types": list(types)}


# Shaped like Google's reply for a village pin: a plus-code result first (no locality), then
# the road, then the village as a locality.
VILLAGE = [
    {"types": ["plus_code"], "address_components": [_comp("XRQ8+2M", "plus_code")]},
    {
        "types": ["route"],
        "address_components": [
            _comp("Kovil Street", "route"),
            _comp("Keezhakasakudy", "locality", "political"),
            _comp("Karaikal", "administrative_area_level_3", "political"),
            _comp("Puducherry", "administrative_area_level_1", "political"),
            _comp("609 604", "postal_code"),
        ],
    },
]

TOWN = [
    {
        "types": ["street_address"],
        "address_components": [
            _comp("12", "street_number"),
            _comp("Bharathiar Road", "route"),
            _comp("Nehru Nagar", "sublocality_level_1", "sublocality", "political"),
            _comp("Karaikal", "locality", "political"),
            _comp("Puducherry", "administrative_area_level_1", "political"),
            _comp("609605", "postal_code"),
        ],
    }
]


def test_village_is_the_title_and_the_district_the_city():
    p = place_from_google(VILLAGE)
    assert p is not None
    assert (p.title, p.area, p.city, p.state, p.pincode) == (
        "Keezhakasakudy",
        "Kovil Street, Keezhakasakudy",
        "Karaikal",
        "Puducherry",
        "609604",
    )
    assert p.house_number is None


def test_town_neighbourhood_is_the_title():
    p = place_from_google(TOWN)
    assert p is not None
    assert (p.title, p.house_number, p.area, p.city, p.pincode) == (
        "Nehru Nagar",
        "12",
        "Bharathiar Road, Nehru Nagar",
        "Karaikal",
        "609605",
    )


def test_nothing_there():
    assert place_from_google([]) is None


class _FakeRedis:
    def __init__(self):
        self.store: dict[str, str] = {}

    async def get(self, key):
        return self.store.get(key)

    async def set(self, key, value, ex=None):
        self.store[key] = value


async def test_reverse_geocode_caches_per_cell(monkeypatch):
    calls = []

    async def fake_reverse(lat, lng):
        calls.append((lat, lng))
        return VILLAGE

    monkeypatch.setattr(service.google_geocoding, "configured", lambda: True)
    monkeypatch.setattr(service.google_geocoding, "reverse", fake_reverse)
    redis = _FakeRedis()
    first = await service.reverse_geocode(redis, 10.90001, 79.80001)
    again = await service.reverse_geocode(redis, 10.90003, 79.80002)  # same ~11 m cell
    assert first == again and first is not None and first.title == "Keezhakasakudy"
    assert len(calls) == 1


async def test_reverse_geocode_without_a_key(monkeypatch):
    monkeypatch.setattr(service.google_geocoding, "configured", lambda: False)
    with pytest.raises(GeocodingNotConfigured):
        await service.reverse_geocode(_FakeRedis(), 10.9, 79.8)


async def test_geocode_needs_a_customer_token(client):
    assert (await client.get("/api/v1/auth/addresses/geocode/?lat=10.9&lng=79.8")).status_code == 401
