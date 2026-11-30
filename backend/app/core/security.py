import hashlib
import hmac
import secrets
from datetime import UTC, datetime, timedelta
from uuid import UUID

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

from app.core.config import settings
from app.core.exceptions import NotAuthenticated, TokenExpired

_hasher = PasswordHasher()  # argon2id with library defaults
# Verified when the email doesn't exist, so "no such user" and "wrong password" take the same time.
_DUMMY_HASH = _hasher.hash("dummy-password-for-timing")


def _secret() -> bytes:
    return settings.jwt_secret.get_secret_value().encode()


# ---------- passwords ----------
def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password: str, password_hash: str | None) -> bool:
    try:
        return _hasher.verify(password_hash or _DUMMY_HASH, password) and password_hash is not None
    except (VerificationError, InvalidHashError):
        return False


# ---------- OTP ----------
def generate_otp() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def hash_otp(phone_number: str, code: str) -> str:
    # Keyed hash: a leaked otp_requests table can't be brute-forced offline without the secret.
    return hmac.new(_secret(), f"{phone_number}:{code}".encode(), hashlib.sha256).hexdigest()


def otp_matches(phone_number: str, code: str, code_hash: str) -> bool:
    return hmac.compare_digest(hash_otp(phone_number, code), code_hash)


# ---------- tokens ----------
def create_access_token(user_id: UUID, role: str) -> str:
    now = datetime.now(UTC)
    payload = {
        "sub": str(user_id),
        "role": role,
        "type": "access",
        "iat": now,
        "exp": now + timedelta(minutes=settings.access_token_minutes),
    }
    return jwt.encode(payload, _secret(), algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> dict:
    try:
        payload = jwt.decode(
            token,
            _secret(),
            algorithms=[settings.jwt_algorithm],
            options={"require": ["sub", "exp", "type"]},
        )
    except jwt.ExpiredSignatureError as e:
        raise TokenExpired("Access token expired.") from e
    except jwt.PyJWTError as e:
        raise NotAuthenticated("Invalid access token.") from e
    if payload.get("type") != "access":
        raise NotAuthenticated("Invalid access token.")
    return payload


def new_refresh_token() -> tuple[str, str]:
    """Opaque random token for the client; only its SHA-256 is stored (refresh_tokens.token_hash)."""
    raw = secrets.token_urlsafe(48)
    return raw, hash_refresh_token(raw)


def hash_refresh_token(raw: str) -> str:
    return hashlib.sha256(raw.encode()).hexdigest()
