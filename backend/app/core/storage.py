import asyncio
import logging

import httpx

from app.core.config import settings
from app.core.exceptions import UpstreamError, ValidationFailed

log = logging.getLogger(__name__)

MAX_UPLOAD_BYTES = 5 * 1024 * 1024
ALLOWED_CONTENT_TYPES = {"image/png", "image/jpeg", "image/webp", "image/gif"}

_bucket_ready: set[str] = set()
_bucket_lock = asyncio.Lock()


def _require_config() -> tuple[str, str]:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise UpstreamError("Image uploads are not configured on this server.")
    return settings.supabase_url, settings.supabase_service_role_key.get_secret_value()


async def _ensure_bucket(bucket: str) -> None:
    if bucket in _bucket_ready:
        return
    async with _bucket_lock:
        if bucket in _bucket_ready:
            return
        base_url, key = _require_config()
        headers = {"Authorization": f"Bearer {key}", "apikey": key}
        async with httpx.AsyncClient(base_url=base_url, timeout=10) as client:
            try:
                res = await client.post(
                    "/storage/v1/bucket",
                    json={"id": bucket, "name": bucket, "public": True},
                    headers=headers,
                )
            except httpx.HTTPError as e:
                raise UpstreamError("Could not reach image storage.") from e
            # Supabase returns 400 "Duplicate" when the bucket already exists — that's fine.
            if res.status_code not in (200, 201) and "duplicate" not in res.text.lower():
                log.warning("bucket create failed", extra={"bucket": bucket, "body": res.text})
                raise UpstreamError("Could not prepare image storage.")
        _bucket_ready.add(bucket)


async def upload_image(bucket: str, path: str, content: bytes, content_type: str) -> str:
    """Uploads `content` to a public Supabase Storage bucket and returns its public URL."""
    if content_type not in ALLOWED_CONTENT_TYPES:
        raise ValidationFailed("Only PNG, JPEG, WEBP or GIF images are allowed.")
    if len(content) > MAX_UPLOAD_BYTES:
        raise ValidationFailed("Image must be 5 MB or smaller.")

    await _ensure_bucket(bucket)
    base_url, key = _require_config()
    headers = {"Authorization": f"Bearer {key}", "apikey": key, "Content-Type": content_type}
    async with httpx.AsyncClient(base_url=base_url, timeout=20) as client:
        try:
            res = await client.post(
                f"/storage/v1/object/{bucket}/{path}",
                content=content,
                headers={**headers, "x-upsert": "true"},
            )
        except httpx.HTTPError as e:
            raise UpstreamError("Could not reach image storage.") from e
    if res.status_code not in (200, 201):
        log.warning("image upload failed", extra={"bucket": bucket, "path": path, "body": res.text})
        raise UpstreamError("Image upload failed. Please try again.")
    return f"{base_url}/storage/v1/object/public/{bucket}/{path}"
