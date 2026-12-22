import logging

import httpx

from app.core.config import settings

log = logging.getLogger(__name__)

_RESEND_URL = "https://api.resend.com/emails"


async def send_password_reset_email(to: str, code: str) -> bool:
    """Sends the forgot-password code (#77). Returns False when the provider refused or was
    unreachable; the caller still answers 200 so the response never reveals whether the email
    has an account."""
    if settings.resend_api_key is None:
        if settings.is_production:
            raise RuntimeError("RESEND_API_KEY is not configured")
        log.info("DEV password reset code for %s: %s", to, code)
        return True

    minutes = settings.password_reset_ttl_minutes
    text = (
        f"Your Garuda password reset code is {code}.\n\n"
        f"It expires in {minutes} minutes. If you didn't ask to reset your password, ignore this email."
    )
    html = (
        f'<p>Your Garuda password reset code is</p><p style="font-size:28px;font-weight:700;'
        f"letter-spacing:6px\">{code}</p><p>It expires in {minutes} minutes. If you didn't ask to "
        f"reset your password, you can ignore this email.</p>"
    )
    payload = {
        "from": settings.mail_from,
        "to": [to],
        "subject": "Your Garuda password reset code",
        "text": text,
        "html": html,
    }
    headers = {"Authorization": f"Bearer {settings.resend_api_key.get_secret_value()}"}
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.post(_RESEND_URL, json=payload, headers=headers)
    except httpx.HTTPError:
        log.warning("password reset email failed to send", exc_info=True)
        return False
    if resp.status_code >= 300:
        # Body has Resend's reason (e.g. unverified domain); never the code or the key.
        log.warning("password reset email refused: %s %s", resp.status_code, resp.text[:300])
        return False
    return True
