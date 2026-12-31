import logging

from sqlalchemy import text

from app.core.database import SessionLocal
from app.modules.riders import service as riders_service
from app.modules.wallet import service as wallet_service

log = logging.getLogger(__name__)


async def send_push(ctx: dict, user_id: str, title: str, body: str, data: dict | None = None) -> None:
    # ponytail: unused. Push is sent by modules/notifications/push.py after each commit.
    log.info("push to %s: %s", user_id, title)


async def purge_expired_auth_rows(ctx: dict) -> None:
    """Keep otp_requests / refresh_tokens small. Runs hourly."""
    async with SessionLocal() as db:
        await db.execute(text("DELETE FROM otp_requests WHERE expires_at < now() - interval '1 day'"))
        await db.execute(
            text("""
            DELETE FROM refresh_tokens
            WHERE expires_at < now() OR revoked_at < now() - interval '7 days'
        """)
        )
        await db.commit()


async def make_payout_statements(ctx: dict) -> int:
    """Weekly: one statement per partner owed money for last week (safe to run twice)."""
    async with SessionLocal() as db:
        return await wallet_service.run_statement_job(db)


async def release_idle_riders(ctx: dict) -> int:
    """Every minute (0017): a Pilot who accepted but didn't move goes; the order returns to nearby Pilots."""
    async with SessionLocal() as db:
        return await riders_service.release_idle_riders(db)


# Next: expire_unaccepted_order(ctx, order_id) enqueued with _defer_by=accept deadline
# when an order is placed; it cancels the order if it's still 'placed'.
