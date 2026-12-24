"""Supabase Storage client for the private "documents" bucket (Storage REST API over httpx).

Only the backend talks to Supabase (CLAUDE.md 4.5): it uploads with the service-role/secret key
and hands the apps short-lived signed URLs. Nothing here is ever public.
"""

import logging
from urllib.parse import quote

import httpx

from app.core.config import settings
from app.core.exceptions import AppError

log = logging.getLogger(__name__)

# ponytail: lives in restaurants/ because documents are its only user; move to core/ when menu
# images or rider documents need storage too.


class StorageUnavailable(AppError):
    status_code, code = 503, "storage_unavailable"


def _base() -> str:
    key = settings.supabase_service_role_key
    # An empty SUPABASE_SERVICE_ROLE_KEY= line parses as SecretStr(""), not None.
    if not settings.supabase_url or key is None or not key.get_secret_value():
        log.warning("storage not configured: set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY")
        raise StorageUnavailable("File storage is not configured.")
    return f"{settings.supabase_url.rstrip('/')}/storage/v1"


def _headers() -> dict[str, str]:
    key = settings.supabase_service_role_key.get_secret_value()  # type: ignore[union-attr]
    # New sb_secret_ keys go in `apikey`; the matching Bearer keeps legacy service_role JWTs working too.
    return {"apikey": key, "Authorization": f"Bearer {key}"}


def _object(bucket: str, path: str) -> str:
    return f"{quote(bucket)}/{quote(path)}"


async def upload(path: str, content: bytes, content_type: str) -> None:
    """Store a new object. Never overwrites (x-upsert false): each upload gets a fresh uuid path."""
    bucket = settings.supabase_documents_bucket
    try:
        async with httpx.AsyncClient(timeout=settings.storage_timeout_seconds) as client:
            res = await client.post(
                f"{_base()}/object/{_object(bucket, path)}",
                content=content,
                headers={**_headers(), "Content-Type": content_type, "x-upsert": "false"},
            )
    except httpx.HTTPError as e:
        log.warning("storage upload failed: %s", type(e).__name__)
        raise StorageUnavailable("Could not store the file. Please try again.") from e
    if res.status_code >= 300:
        # Body is Supabase's error JSON (no secrets); status + body is enough to debug.
        log.warning("storage upload refused: %s %s", res.status_code, res.text[:300])
        raise StorageUnavailable("Could not store the file. Please try again.")


async def remove(path: str) -> None:
    """Best effort: a leftover file is harmless, so failures are only logged."""
    bucket = settings.supabase_documents_bucket
    try:
        async with httpx.AsyncClient(timeout=settings.storage_timeout_seconds) as client:
            res = await client.request(
                "DELETE", f"{_base()}/object/{quote(bucket)}", json={"prefixes": [path]}, headers=_headers()
            )
        if res.status_code >= 300:
            log.warning("storage delete refused: %s %s", res.status_code, res.text[:300])
    except (httpx.HTTPError, StorageUnavailable) as e:
        log.warning("storage delete failed for %s: %s", path, type(e).__name__)


async def signed_url(path: str) -> str | None:
    """Short-lived read link (settings.signed_url_seconds). None if Storage can't sign it right now,
    so a list still loads when one link fails."""
    bucket = settings.supabase_documents_bucket
    try:
        async with httpx.AsyncClient(timeout=settings.storage_timeout_seconds) as client:
            res = await client.post(
                f"{_base()}/object/sign/{_object(bucket, path)}",
                json={"expiresIn": settings.signed_url_seconds},
                headers=_headers(),
            )
        if res.status_code >= 300:
            log.warning("storage sign refused: %s %s", res.status_code, res.text[:300])
            return None
        signed = res.json().get("signedURL") or res.json().get("signedUrl")
    except (httpx.HTTPError, ValueError, StorageUnavailable) as e:
        log.warning("storage sign failed: %s", type(e).__name__)
        return None
    if not signed:
        return None
    # Supabase returns a path relative to /storage/v1 (e.g. "/object/sign/documents/...?token=...").
    return signed if signed.startswith("http") else f"{_base()}{signed}"
