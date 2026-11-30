from redis.asyncio import Redis
from redis.asyncio.retry import Retry
from redis.backoff import NoBackoff

from app.core.config import settings

# One pool for the whole process. Created lazily by redis-py; closed on app shutdown.
# Short timeouts and no retries: every request touches Redis (rate limiter), so an unreachable
# Redis must fail in about a second (and the limiter fails open), not stall each request for seconds.
redis_client: Redis = Redis.from_url(
    settings.redis_url,
    decode_responses=True,
    socket_connect_timeout=1,
    socket_timeout=2,
    retry=Retry(NoBackoff(), retries=0),
)


async def get_redis() -> Redis:
    return redis_client
