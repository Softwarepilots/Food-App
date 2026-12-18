import logging

from app.core.config import settings

log = logging.getLogger(__name__)


async def send_otp_sms(phone_number: str, code: str) -> None:
    # ponytail: no SMS provider wired yet. Plug MSG91/Twilio here; keep the signature.
    if settings.is_production:
        raise RuntimeError("SMS provider not configured")
    log.info("DEV OTP for %s: %s", phone_number, code)
