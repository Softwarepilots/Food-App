"""Google Geocoding API client (reverse lookup: map point -> address parts), async httpx, no SDK.

OpenStreetMap misses many Karaikal villages (e.g. Keezhakasakudy) and names the nearest
place it knows instead; Google has them. The key never leaves the server.
"""

import logging

import httpx

from app.core.config import settings
from app.core.exceptions import UpstreamError

logger = logging.getLogger(__name__)

_URL = "https://maps.googleapis.com/maps/api/geocode/json"


def configured() -> bool:
    return settings.google_maps_api_key is not None


async def reverse(lat: float, lng: float) -> list[dict]:
    """Google's `results` for the point, most specific first ([] = nothing there)."""
    if settings.google_maps_api_key is None:
        raise RuntimeError("GOOGLE_MAPS_API_KEY is not configured.")
    params = {
        "latlng": f"{lat:.6f},{lng:.6f}",
        "key": settings.google_maps_api_key.get_secret_value(),
        "language": "en",
        "region": "in",
    }
    async with httpx.AsyncClient(timeout=8.0) as client:
        try:
            resp = await client.get(_URL, params=params)
        except httpx.HTTPError as exc:
            raise UpstreamError("Couldn't look up this location.") from exc
    body = resp.json() if resp.status_code < 500 else {}
    status = body.get("status")
    if status == "ZERO_RESULTS":
        return []
    if resp.status_code >= 400 or status != "OK":
        # REQUEST_DENIED / OVER_QUERY_LIMIT etc.: the app falls back to OpenStreetMap.
        # Google's reason (never the key) so a wrong key restriction shows up in the logs.
        logger.warning(
            "Google geocoding failed: http=%s status=%s error=%s",
            resp.status_code,
            status,
            body.get("error_message"),
        )
        raise UpstreamError("Couldn't look up this location.")
    return body.get("results", [])
