import base64
import hashlib
import hmac
from decimal import Decimal

import httpx

from app.core.config import settings
from app.core.exceptions import UpstreamError

_API_BASE = "https://api.razorpay.com/v1"


def _auth_header() -> str:
    if not settings.razorpay_key_id or not settings.razorpay_key_secret:
        raise RuntimeError("RAZORPAY_KEY_ID/RAZORPAY_KEY_SECRET are not configured.")
    secret = settings.razorpay_key_secret.get_secret_value()
    token = base64.b64encode(f"{settings.razorpay_key_id}:{secret}".encode()).decode()
    return f"Basic {token}"


async def create_order(*, amount: Decimal, receipt: str) -> dict:
    """Creates a Razorpay order for `amount` rupees (Razorpay wants paise) and returns its
    raw order object (`id`, `amount`, `currency`, ...)."""
    paise = int((amount * 100).to_integral_value())
    async with httpx.AsyncClient(timeout=10.0) as client:
        try:
            resp = await client.post(
                f"{_API_BASE}/orders",
                headers={"Authorization": _auth_header()},
                json={"amount": paise, "currency": "INR", "receipt": receipt, "payment_capture": 1},
            )
        except httpx.HTTPError as exc:
            raise UpstreamError("Could not start the payment. Please try again.") from exc
    if resp.status_code >= 400:
        raise UpstreamError("Could not start the payment. Please try again.")
    return resp.json()


def verify_payment_signature(
    *, razorpay_order_id: str, razorpay_payment_id: str, razorpay_signature: str
) -> bool:
    """HMAC-SHA256(order_id|payment_id, key_secret) == signature — Razorpay's documented
    client-callback check. This is what makes it safe to trust the app's success callback:
    we never mark an order paid on a bare 'success' flag, only on a signature that verifies."""
    if not settings.razorpay_key_secret:
        return False
    secret = settings.razorpay_key_secret.get_secret_value()
    body = f"{razorpay_order_id}|{razorpay_payment_id}".encode()
    expected = hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, razorpay_signature)


def verify_webhook_signature(*, raw_body: bytes, signature: str) -> bool:
    """HMAC-SHA256(raw request body, webhook secret) == the X-Razorpay-Signature header."""
    if not settings.razorpay_webhook_secret:
        return False
    secret = settings.razorpay_webhook_secret.get_secret_value()
    expected = hmac.new(secret.encode(), raw_body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, signature)
