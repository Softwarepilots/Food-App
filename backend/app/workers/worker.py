"""Background worker. Run:  arq app.workers.worker.WorkerSettings

Enqueue from the API:
    from arq import create_pool
    pool = await create_pool(WorkerSettings.redis_settings)
    await pool.enqueue_job("send_push", user_id, title, body)
"""

from arq import cron
from arq.connections import RedisSettings

from app.core.config import settings
from app.core.logging import setup_logging
from app.workers.tasks import make_payout_statements, purge_expired_auth_rows, release_idle_riders, send_push


async def startup(ctx: dict) -> None:
    setup_logging(json_logs=settings.is_production)


class WorkerSettings:
    redis_settings = RedisSettings.from_dsn(settings.redis_url)
    functions = [send_push]
    cron_jobs = [
        cron(purge_expired_auth_rows, minute=5),  # hourly at :05
        # Monday 01:00 UTC = 06:30 Asia/Kolkata: last week's payout statements (#116 does it on demand).
        cron(make_payout_statements, weekday="mon", hour=1, minute=0),
        # Every minute: Pilots who accepted but didn't move lose the order to a nearby Pilot (0017).
        cron(release_idle_riders, second=0),
    ]
    on_startup = startup
    max_tries = 3
