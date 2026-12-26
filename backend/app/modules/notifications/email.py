import asyncio
import logging
import smtplib
from email.message import EmailMessage

import httpx

from app.core.config import settings

log = logging.getLogger(__name__)

_RESEND_URL = "https://api.resend.com/emails"


async def send_password_reset_email(to: str, code: str) -> bool:
    """Sends the forgot-password code (#77). Returns False when the provider refused or was
    unreachable; the caller still answers 200 so the response never reveals whether the email
    has an account."""
    return await _send_code(
        to,
        code,
        kind="password reset",
        ttl=settings.password_reset_ttl_minutes,
        ignore="If you didn't ask to reset your password, ignore this email.",
    )


async def send_verification_email(to: str, code: str) -> bool:
    """Sends the code that proves a restaurant owner really reads this inbox (#121, #4)."""
    return await _send_code(
        to,
        code,
        kind="email verification",
        ttl=settings.password_reset_ttl_minutes,
        ignore="If you didn't ask for it, ignore this email.",
    )


def _send_smtp(to: str, subject: str, text: str) -> None:
    msg = EmailMessage()
    msg["From"] = f"Garuda <{settings.smtp_user}>"
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(text)
    with smtplib.SMTP_SSL("smtp.gmail.com", 465, timeout=10) as smtp:
        smtp.login(settings.smtp_user, settings.smtp_password.get_secret_value())
        smtp.send_message(msg)


async def _send_code(to: str, code: str, *, kind: str, ttl: int, ignore: str) -> bool:
    subject = f"Your Garuda {kind} code"
    text = f"Your Garuda {kind} code is {code}.\n\nIt expires in {ttl} minutes. {ignore}"

    # An empty SMTP_PASSWORD= line in .env means "not configured".
    if settings.smtp_user and settings.smtp_password and settings.smtp_password.get_secret_value():
        try:
            # smtplib blocks, so it runs off the event loop.
            await asyncio.to_thread(_send_smtp, to, subject, text)
        except (smtplib.SMTPException, OSError):
            log.warning("%s email failed to send", kind, exc_info=True)
            return False
        return True

    if settings.resend_api_key is None or not settings.resend_api_key.get_secret_value():
        if settings.is_production:
            log.error("no email provider configured (SMTP_USER/SMTP_PASSWORD or RESEND_API_KEY)")
            return False
        log.info("DEV %s code for %s: %s", kind, to, code)
        return True

    payload = {"from": settings.mail_from, "to": [to], "subject": subject, "text": text}
    headers = {"Authorization": f"Bearer {settings.resend_api_key.get_secret_value()}"}
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.post(_RESEND_URL, json=payload, headers=headers)
    except httpx.HTTPError:
        log.warning("%s email failed to send", kind, exc_info=True)
        return False
    if resp.status_code >= 300:
        # Body has Resend's reason (e.g. unverified domain); never the code or the key.
        log.warning("%s email refused: %s %s", kind, resp.status_code, resp.text[:300])
        return False
    return True
