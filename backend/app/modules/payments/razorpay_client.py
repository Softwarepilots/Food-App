"""Thin wrapper over the Razorpay Orders API + signature verification.

key_id is not secret (it ships to the Flutter app for Checkout), but key_secret and
webhook_secret never leave the server.
"""

import hmac
import logging
from decimal import Decimal
from hashlib import sha256

import httpx

from app.core.config import settings
from app.core.exceptions import AppError

log = logging.getLogger(__name__)

_BASE_URL = "https://api.razorpay.com/v1"


class UpstreamError(AppError):
    status_code, code = 502, "upstream_error"


async def create_order(*, amount: Decimal, receipt: str) -> dict:
    """Creates a Razorpay order sized in paise. `amount` is a Decimal rupee amount."""
    key_id = settings.razorpay_key_id
    key_secret = settings.razorpay_key_secret
    if not key_id or not key_secret:
        raise UpstreamError("Payments aren't configured yet.")

    paise = int((amount * 100).to_integral_value())
    try:
        async with httpx.AsyncClient(timeout=15) as client:
            resp = await client.post(
                f"{_BASE_URL}/orders",
                json={"amount": paise, "currency": "INR", "receipt": receipt},
                auth=(key_id, key_secret.get_secret_value()),
            )
    except httpx.HTTPError as e:
        log.warning("razorpay create_order network error", exc_info=True)
        raise UpstreamError("Couldn't reach the payment gateway. Please try again.") from e

    if resp.status_code >= 400:
        log.warning("razorpay create_order failed: %s %s", resp.status_code, resp.text)
        raise UpstreamError("The payment gateway rejected this order. Please try again.")
    return resp.json()


def verify_payment_signature(
    *, razorpay_order_id: str, razorpay_payment_id: str, razorpay_signature: str
) -> bool:
    """HMAC-SHA256 of "order_id|payment_id" keyed by key_secret (Razorpay Checkout docs)."""
    key_secret = settings.razorpay_key_secret
    if not key_secret:
        return False
    payload = f"{razorpay_order_id}|{razorpay_payment_id}".encode()
    expected = hmac.new(key_secret.get_secret_value().encode(), payload, sha256).hexdigest()
    return hmac.compare_digest(expected, razorpay_signature)


def verify_webhook_signature(*, raw_body: bytes, signature: str) -> bool:
    """HMAC-SHA256 of the raw request body keyed by the webhook secret."""
    webhook_secret = settings.razorpay_webhook_secret
    if not webhook_secret:
        return False
    expected = hmac.new(webhook_secret.get_secret_value().encode(), raw_body, sha256).hexdigest()
    return hmac.compare_digest(expected, signature)
