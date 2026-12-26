from fastapi import APIRouter, Depends
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_current_user, get_db, get_redis
from app.core.rate_limit import limit_by_ip
from app.core.responses import ok
from app.modules.auth import service
from app.modules.auth.models import User
from app.modules.auth.schemas import (
    EmailCodeCheckIn,
    EmailCodeIn,
    FirebaseAuthIn,
    ForgotPasswordIn,
    LoginIn,
    MeUpdateIn,
    Msg91AuthIn,
    OtpRequestIn,
    OtpRequestOut,
    OtpVerifyIn,
    RefreshIn,
    RegisterIn,
    ResetPasswordIn,
    UserOut,
)

router = APIRouter(prefix="/auth", tags=["auth"])


# Still used by #8 (PATCH /auth/me/ phone-number change): the app sends a code to the
# *new* number here, then proves it by passing `otp` to update_me. Not used for login any
# more — the customer app logs in via /auth/firebase/ instead (full replacement, Dec 2026).
@router.post("/otp/request/", dependencies=[Depends(limit_by_ip("otp", 10, 3600))])
async def otp_request(
    body: OtpRequestIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    is_new = await service.request_otp(db, redis, body.phone_number)
    return ok(OtpRequestOut(is_new_user=is_new))


# ponytail: superseded by /auth/firebase/ for customer login (full replacement, Dec 2026);
# update_me (#8) validates its phone-change OTP inline via _consume_otp, not this endpoint,
# so nothing in any current app build calls /otp/verify/ any more. Left in place rather than
# deleted per CLAUDE.md (never drop an endpoint/table without approval).
@router.post("/otp/verify/", dependencies=[Depends(limit_by_ip("otp-verify", 30, 3600))])
async def otp_verify(
    body: OtpVerifyIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    return ok(await service.verify_otp(db, redis, body))


@router.post("/firebase/", dependencies=[Depends(limit_by_ip("firebase-auth", 30, 3600))])
async def firebase_auth(
    body: FirebaseAuthIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    """#66 customer, Garuda Pilot and Garuda Partner login/registration: verifies a Firebase Phone
    Auth ID token (SMS send+verify already done client-side) and issues Garuda's own tokens.
    `role` = "delivery_partner" (Pilot) or "restaurant_owner" (Partner): unknown number without
    `full_name` -> 404."""
    return ok(await service.firebase_login(db, redis, body))


@router.post("/msg91/", dependencies=[Depends(limit_by_ip("msg91-auth", 30, 3600))])
async def msg91_auth(body: Msg91AuthIn, db: AsyncSession = Depends(get_db)):
    """Customer login/registration: verifies an MSG91 OTP Widget access-token (SMS
    send+verify already done client-side) and issues Garuda's own tokens."""
    return ok(await service.msg91_login(db, body.access_token, body.full_name))


@router.post("/register/", status_code=201, dependencies=[Depends(limit_by_ip("register", 5, 3600))])
async def register(body: RegisterIn, db: AsyncSession = Depends(get_db)):
    return ok(await service.register(db, body))


@router.post("/login/", dependencies=[Depends(limit_by_ip("login", 10, 60))])
async def login(body: LoginIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)):
    return ok(await service.login(db, redis, body))


@router.post("/email/code/", dependencies=[Depends(limit_by_ip("emailcode", 10, 3600))])
async def email_code(
    body: EmailCodeIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    """#121: Partner sign-up: emails a 6-digit code (10 min) to an address not yet in use."""
    await service.request_email_code(db, redis, body.email)
    return ok(None)


@router.post("/email/verify/", dependencies=[Depends(limit_by_ip("emailcode-verify", 30, 3600))])
async def email_verify(body: EmailCodeCheckIn, redis: Redis = Depends(get_redis)):
    """#122: checks that code without using it up; #66 consumes it."""
    await service.verify_email_code(redis, body)
    return ok(None)


@router.post("/password/forgot/", dependencies=[Depends(limit_by_ip("pwreset", 10, 3600))])
async def forgot_password(
    body: ForgotPasswordIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    """#77: partner/admin "Forgot password?": emails a 6-digit code (10 min). Always 200 with
    `null`, whether or not the email has an account."""
    await service.forgot_password(db, redis, body)
    return ok(None)


@router.post("/password/reset/", dependencies=[Depends(limit_by_ip("pwreset-verify", 30, 3600))])
async def reset_password(
    body: ResetPasswordIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    """#78: the emailed code + a new password. Signs the account out on every device."""
    await service.reset_password(db, redis, body)
    return ok(None)


@router.post("/token/refresh/", dependencies=[Depends(limit_by_ip("refresh", 30, 60))])
async def token_refresh(body: RefreshIn, db: AsyncSession = Depends(get_db)):
    return ok(await service.refresh(db, body.refresh))


@router.post("/logout/")
async def logout(body: RefreshIn, user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    await service.logout(db, user, body.refresh)
    return ok(None)


@router.get("/me/")
async def me(user: User = Depends(get_current_user)):
    return ok(UserOut.model_validate(user))


@router.patch("/me/")
async def update_me(
    body: MeUpdateIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
):
    """#8: change the name; a different phone_number also needs `otp` (sent by #1 to the new number)."""
    return ok(UserOut.model_validate(await service.update_me(db, redis, user, body)))
