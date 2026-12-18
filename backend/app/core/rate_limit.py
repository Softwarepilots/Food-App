import logging

from fastapi import Depends, Request
from redis.asyncio import Redis
from redis.exceptions import RedisError

from app.core.exceptions import Throttled
from app.core.redis import get_redis

log = logging.getLogger(__name__)


async def hit(redis: Redis, key: str, limit: int, window_s: int, *, fail_open: bool = True) -> None:
    """Fixed-window counter. Raises Throttled when `key` exceeds `limit` hits per `window_s`.

    fail_open=False for endpoints that cost money (OTP SMS): if Redis is down, refuse.
    """
    # ponytail: fixed window allows up to 2x burst at window edges; switch to sliding window if abused.
    try:
        async with redis.pipeline(transaction=True) as pipe:
            pipe.incr(f"rl:{key}")
            pipe.expire(f"rl:{key}", window_s, nx=True)
            pipe.ttl(f"rl:{key}")
            count, _, ttl = await pipe.execute()
    except RedisError:
        if fail_open:
            log.warning("rate limiter unavailable, allowing request", extra={"key": key})
            return
        raise Throttled("Service busy, try again shortly.", retry_after=30) from None
    if count > limit:
        raise Throttled("Too many requests. Please try again later.", retry_after=max(ttl, 1))


def client_ip(request: Request) -> str:
    # Uvicorn/gunicorn run with --proxy-headers behind nginx, so this is the real client IP.
    return request.client.host if request.client else "unknown"


def limit_by_ip(name: str, limit: int, window_s: int):
    """Route dependency: `dependencies=[Depends(limit_by_ip("login", 10, 60))]`."""

    async def _dep(request: Request, redis: Redis = Depends(get_redis)) -> None:
        await hit(redis, f"{name}:ip:{client_ip(request)}", limit, window_s)

    return _dep
