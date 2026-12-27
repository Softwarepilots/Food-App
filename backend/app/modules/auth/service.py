import json
from datetime import UTC, datetime, timedelta
from typing import Literal

from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.exceptions import NotAuthenticated, NotFound, PermissionDenied, ValidationFailed
from app.core.rate_limit import hit
from app.core.security import (
    create_access_token,
    generate_otp,
    hash_otp,
    hash_password,
    hash_refresh_token,
    new_refresh_token,
    otp_matches,
    verify_password,
)
from app.modules.auth import repository as repo
from app.modules.auth.firebase_admin_client import verify_firebase_id_token
from app.modules.auth.models import OtpRequest, RefreshToken, User
from app.modules.auth.msg91_client import verify_msg91_access_token
from app.modules.auth.schemas import (
    AuthOut,
    ForgotPasswordIn,
    LoginIn,
    MeUpdateIn,
    OtpVerifyIn,
    RegisterIn,
    ResetPasswordIn,
    TokensOut,
    UserOut,
)
from app.modules.notifications import service as notifications
from app.modules.notifications.email import send_password_reset_email
from app.modules.notifications.sms import send_otp_sms


def _now() -> datetime:
    return datetime.now(UTC)


async def _issue_tokens(db: AsyncSession, user: User) -> TokensOut:
    raw, token_hash = new_refresh_token()
    db.add(
        RefreshToken(
            user_id=user.id,
            token_hash=token_hash,
            expires_at=_now() + timedelta(days=settings.refresh_token_days),
        )
    )
    return TokensOut(access=create_access_token(user.id, user.role), refresh=raw)


async def _auth_response(db: AsyncSession, user: User) -> AuthOut:
    tokens = await _issue_tokens(db, user)
    await db.commit()
    await db.refresh(user)
    return AuthOut(user=UserOut.model_validate(user), **tokens.model_dump())


# ---------- customer: phone + OTP ----------
async def request_otp(db: AsyncSession, redis: Redis, phone: str) -> bool:
    # Each SMS costs money: refuse (fail closed) if Redis is down.
    await hit(redis, f"otp:phone:{phone}", 3, 600, fail_open=False)

    user = await repo.user_by_phone(db, phone)
    if user is not None and user.role != "customer":
        raise ValidationFailed(
            "This number belongs to a partner account. Log in with email.",
            {"phone_number": ["Registered to a partner account."]},
        )

    code = generate_otp()
    db.add(
        OtpRequest(
            phone_number=phone,
            code_hash=hash_otp(phone, code),
            expires_at=_now() + timedelta(minutes=settings.otp_ttl_minutes),
        )
    )
    await db.commit()
    await send_otp_sms(phone, code)
    return user is None


async def _consume_otp(db: AsyncSession, redis: Redis, phone: str, code: str) -> None:
    """Checks `code` against the newest live OTP for `phone` and marks it used (not committed).
    Shared by login (#2) and phone change (#8), so both get the same attempt limits."""
    await hit(redis, f"otp-verify:phone:{phone}", 10, 600, fail_open=False)

    otp = await repo.latest_live_otp(db, phone, _now())
    if otp is None:
        raise ValidationFailed(
            "OTP expired. Please request a new one.", {"otp": ["Expired or not requested."]}
        )
    if otp.attempts >= settings.otp_max_attempts:
        raise ValidationFailed(
            "Too many wrong attempts. Please request a new OTP.", {"otp": ["Too many attempts."]}
        )
    if not otp_matches(phone, code, otp.code_hash):
        otp.attempts += 1
        await db.commit()
        raise ValidationFailed("Invalid OTP.", {"otp": ["Invalid OTP."]})

    otp.consumed_at = _now()


async def verify_otp(db: AsyncSession, redis: Redis, body: OtpVerifyIn) -> AuthOut:
    phone = body.phone_number
    await _consume_otp(db, redis, phone, body.otp)
    user = await repo.user_by_phone(db, phone)
    if user is None:
        user = User(role="customer", phone_number=phone, full_name=body.full_name or "")
        db.add(user)
        await db.flush()
    elif user.role != "customer":
        raise PermissionDenied("This number belongs to a partner account.")
    elif not user.is_active:
        raise PermissionDenied("This account has been deactivated.")

    user.is_phone_verified = True
    user.last_login_at = _now()
    return await _auth_response(db, user)


# ---------- phone sign-in: customers, Garuda Pilots and Garuda Partners (Firebase or MSG91) ----------
PhoneRole = Literal["customer", "delivery_partner", "restaurant_owner"]
# Partner apps: an unknown number must register first (404), and a new account gets a welcome.
_PARTNER_APP_NAMES = {"delivery_partner": "Garuda Pilot", "restaurant_owner": "Garuda Partner"}


# Which terms each app shows on its agreement card (terms_acceptances.document).
_TERMS_DOCUMENT: dict[str, str] = {
    "customer": "customer_terms",
    "delivery_partner": "pilot_terms",
    "restaurant_owner": "partner_terms",
}


async def _phone_sign_in(
    db: AsyncSession,
    phone: str,
    full_name: str | None,
    role: PhoneRole = "customer",
    gender: str | None = None,
    terms_version: str | None = None,
    ip_address: str | None = None,
) -> AuthOut:
    """Shared by every phone-verification provider: the SMS send+verify step is already done
    client-side by the time this runs, so this only signs in / creates the `users` row.
    `role` is the app asking: the customer app, Garuda Pilot (riders, migration 0008) or
    Garuda Partner (restaurant owners, migration 0009)."""
    user = await repo.user_by_phone(db, phone)
    if user is None:
        if role in _PARTNER_APP_NAMES:
            if not full_name:
                # The partner apps key on 404 not_found to offer "Register here".
                raise NotFound(
                    f"No {_PARTNER_APP_NAMES[role]} account for this number. Please register first."
                )
            user = User(role=role, phone_number=phone, full_name=full_name, gender=gender)
            db.add(user)
            await db.flush()
            if role == "delivery_partner":
                notifications.notify_pilot_welcome(db, user.id)
            else:
                notifications.notify_partner_welcome(db, user.id)
        else:
            user = User(role="customer", phone_number=phone, full_name=full_name or "", gender=gender)
            db.add(user)
            await db.flush()
    elif user.role != role:
        if role == "customer":
            raise PermissionDenied("This number belongs to a partner account.")
        raise PermissionDenied("This number is registered with a different Garuda account.")
    elif not user.is_active:
        raise PermissionDenied("This account has been deactivated.")
    elif gender is not None and user.gender is None:
        user.gender = gender

    user.is_phone_verified = True
    user.last_login_at = _now()
    if terms_version is not None:
        # Same transaction as the sign-in: no account without its consent record.
        await repo.add_terms_acceptance(db, user.id, _TERMS_DOCUMENT[role], terms_version, ip_address)
    return await _auth_response(db, user)


async def firebase_login(
    db: AsyncSession,
    id_token: str,
    full_name: str | None,
    role: PhoneRole = "customer",
    gender: str | None = None,
    terms_version: str | None = None,
    ip_address: str | None = None,
) -> AuthOut:
    """Verifies a Firebase ID token (SMS send+verify already done client-side by the Firebase
    SDK) and signs the customer, Pilot or Partner in, creating the `users` row on first login."""
    claims = verify_firebase_id_token(id_token)
    phone = claims.get("phone_number")
    if not phone:
        raise ValidationFailed(
            "This sign-in token has no verified phone number.",
            {"id_token": ["Missing phone_number claim."]},
        )
    return await _phone_sign_in(db, phone, full_name, role, gender, terms_version, ip_address)


async def msg91_login(db: AsyncSession, access_token: str, full_name: str | None) -> AuthOut:
    """Verifies an MSG91 OTP Widget access-token (SMS send+verify already done client-side
    by the widget SDK) and signs the customer in, creating the `users` row on first login."""
    phone = await verify_msg91_access_token(access_token)
    return await _phone_sign_in(db, phone, full_name)


# ---------- partners / admin: email + password ----------
async def register(db: AsyncSession, body: RegisterIn) -> AuthOut:
    errors: dict[str, list[str]] = {}
    if await repo.user_by_email(db, body.email):
        errors["email"] = ["Already in use."]
    if await repo.user_by_phone(db, body.phone_number):
        errors["phone_number"] = ["Already in use."]
    if errors:
        raise ValidationFailed("Email or phone number already in use.", errors)

    user = User(
        role=body.role,
        email=body.email,
        phone_number=body.phone_number,
        full_name=body.full_name,
        password_hash=hash_password(body.password),
        last_login_at=_now(),
    )
    db.add(user)
    await db.flush()  # a concurrent duplicate fails here -> IntegrityError -> 400 validation_error
    return await _auth_response(db, user)


async def login(db: AsyncSession, redis: Redis, body: LoginIn) -> AuthOut:
    await hit(redis, f"login:email:{body.email.lower()}", 5, 900)

    user = await repo.user_by_email(db, body.email)
    # Same message and same timing whether the email exists or not.
    password_ok = verify_password(body.password, user.password_hash if user else None)
    if user is None or not password_ok:
        raise NotAuthenticated("Invalid email or password.")
    if not user.is_active:
        raise PermissionDenied("This account has been deactivated.")
    # Checked only after the password, so a wrong password still gets the same 401 and
    # this reveals nothing to someone who doesn't already hold the credentials.
    if body.role is not None and user.role != body.role:
        raise PermissionDenied("This account does not have access to this app.")

    user.last_login_at = _now()
    return await _auth_response(db, user)


# ---------- forgot password (partners + admins) ----------
def _reset_key(user_id) -> str:
    return f"pwreset:{user_id}"


def _reset_subject(email: str) -> str:
    # The code hash is keyed on the email, so a code for one account never matches another.
    return f"pwreset:{email.lower()}"


def _can_reset(user: User | None, role: str | None) -> bool:
    return (
        user is not None
        and user.is_active
        and user.role != "customer"
        and user.password_hash is not None
        and (role is None or user.role == role)
    )


async def forgot_password(db: AsyncSession, redis: Redis, body: ForgotPasswordIn) -> None:
    """#77: emails a 6-digit code when the email belongs to an active partner/admin account
    for this app. Always the same answer, so it can't be used to find out who has an account."""
    email = body.email.lower()
    # Each email costs money and lands in someone's inbox: fail closed if Redis is down.
    await hit(redis, f"pwreset:email:{email}", 3, 900, fail_open=False)

    user = await repo.user_by_email(db, email)
    if not _can_reset(user, body.role):
        return
    code = generate_otp()
    record = json.dumps({"h": hash_otp(_reset_subject(email), code), "a": 0})
    # A new request replaces any earlier code (and its attempt count).
    await redis.set(_reset_key(user.id), record, ex=settings.password_reset_ttl_minutes * 60)
    await send_password_reset_email(email, code)


async def reset_password(db: AsyncSession, redis: Redis, body: ResetPasswordIn) -> None:
    """#78: checks the emailed code, sets the new password and signs the account out everywhere
    (every refresh token revoked), so whoever knew the old password loses access."""
    email = body.email.lower()
    await hit(redis, f"pwreset-verify:email:{email}", 10, 900, fail_open=False)

    user = await repo.user_by_email(db, email)
    expired = ValidationFailed(
        "This code has expired. Please request a new one.", {"code": ["Expired or not requested."]}
    )
    if not _can_reset(user, body.role):
        raise expired
    key = _reset_key(user.id)
    raw = await redis.get(key)
    if raw is None:
        raise expired
    record = json.loads(raw)
    if record["a"] >= settings.password_reset_max_attempts:
        await redis.delete(key)
        raise ValidationFailed(
            "Too many wrong attempts. Please request a new code.", {"code": ["Too many attempts."]}
        )
    if not otp_matches(_reset_subject(email), body.code, record["h"]):
        record["a"] += 1
        await redis.set(key, json.dumps(record), keepttl=True)
        raise ValidationFailed("Invalid code.", {"code": ["Invalid code."]})

    user.password_hash = hash_password(body.new_password)
    await repo.revoke_all_refresh_tokens(db, user.id, _now())
    await db.commit()
    await redis.delete(key)  # one use only


# ---------- tokens ----------
async def refresh(db: AsyncSession, raw: str) -> TokensOut:
    row = await repo.refresh_token_by_hash(db, hash_refresh_token(raw))
    if row is None:
        raise NotAuthenticated("Invalid refresh token.")
    now = _now()
    if row.revoked_at is not None:
        # A rotated-out token came back: it was stolen or replayed. Kill every session for the user.
        await repo.revoke_all_refresh_tokens(db, row.user_id, now)
        await db.commit()
        raise NotAuthenticated("Session expired. Please log in again.")
    if row.expires_at <= now:
        raise NotAuthenticated("Session expired. Please log in again.")

    user = await db.get(User, row.user_id)
    if user is None or not user.is_active:
        raise NotAuthenticated("Session expired. Please log in again.")

    row.revoked_at = now  # rotation: each refresh token works exactly once
    tokens = await _issue_tokens(db, user)
    await db.commit()
    return tokens


async def logout(db: AsyncSession, user: User, raw: str) -> None:
    row = await repo.refresh_token_by_hash(db, hash_refresh_token(raw))
    if row is not None and row.user_id == user.id and row.revoked_at is None:
        row.revoked_at = _now()
        await db.commit()


async def update_me(db: AsyncSession, redis: Redis, user: User, body: MeUpdateIn) -> User:
    new_phone = body.phone_number
    if new_phone is not None and new_phone != user.phone_number:
        # The phone number is the customer's login: moving the account to another number
        # needs proof the caller holds that number (the OTP #1 sent to it). N14.
        if body.otp is None:
            raise ValidationFailed(
                "Enter the OTP sent to your new number.", {"otp": ["Required to change the phone number."]}
            )
        if await repo.user_by_phone(db, new_phone) is not None:
            raise ValidationFailed(
                "This phone number is already in use.", {"phone_number": ["Already in use."]}
            )
        await _consume_otp(db, redis, new_phone, body.otp)
        user.phone_number = new_phone
        user.is_phone_verified = True
    if body.full_name is not None:
        user.full_name = body.full_name
    if body.gender is not None:
        user.gender = body.gender
    await db.commit()
    await db.refresh(user)
    return user
