import re

import httpx

from app.core.config import settings
from app.core.exceptions import NotAuthenticated

_VERIFY_URL = "https://control.msg91.com/api/v5/widget/verifyAccessToken"
# MSG91 doesn't publish a response schema for this endpoint; real integrations report the
# verified number turning up in different places depending on account/widget config. Only
# ever trust a candidate that is itself a well-formed Indian mobile number, and fail closed
# on anything else rather than guessing.
_INDIAN_MOBILE = re.compile(r"^91[6-9][0-9]{9}$")


def _verified_mobile(body: dict) -> str | None:
    data = body.get("data") if isinstance(body.get("data"), dict) else {}
    for value in (
        data.get("identifier"),
        data.get("mobile"),
        body.get("identifier"),
        body.get("mobile"),
        body.get("message"),
    ):
        if isinstance(value, str) and _INDIAN_MOBILE.fullmatch(value.strip()):
            return value.strip()
    return None


async def verify_msg91_access_token(access_token: str) -> str:
    """Verifies an MSG91 OTP Widget access-token server-side (SMS send+verify already done
    client-side) and returns the verified phone number in E.164 form. Raises NotAuthenticated
    for any invalid, expired or unrecognised response."""
    if not settings.msg91_auth_key:
        raise RuntimeError("MSG91_AUTH_KEY is not configured; cannot verify MSG91 tokens.")

    async with httpx.AsyncClient(timeout=5.0) as client:
        try:
            resp = await client.post(
                _VERIFY_URL,
                json={"authkey": settings.msg91_auth_key, "access-token": access_token},
            )
        except httpx.HTTPError as exc:
            raise NotAuthenticated("Could not verify sign-in token.") from exc

    if resp.status_code != 200:
        raise NotAuthenticated("Could not verify sign-in token.")

    body = resp.json()
    if not isinstance(body, dict) or str(body.get("type", "")).lower() != "success":
        raise NotAuthenticated("Invalid or expired sign-in token.")

    mobile = _verified_mobile(body)
    if mobile is None:
        raise NotAuthenticated("This sign-in token has no verified phone number.")
    return f"+{mobile}"
