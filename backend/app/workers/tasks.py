import logging

from sqlalchemy import text

from app.core.database import SessionLocal

log = logging.getLogger(__name__)


async def send_push(ctx: dict, user_id: str, title: str, body: str, data: dict | None = None) -> None:
    # ponytail: FCM not wired yet. Read user_device_tokens, call FCM HTTP v1, deactivate dead tokens.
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


# Next: expire_unaccepted_order(ctx, order_id) enqueued with _defer_by=accept deadline
# when an order is placed; it cancels the order if it's still 'placed'.
