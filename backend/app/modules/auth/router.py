from fastapi import APIRouter, Depends
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.deps import get_current_user, get_db, get_redis
from app.core.rate_limit import limit_by_ip
from app.core.responses import ok
from app.modules.auth import service
from app.modules.auth.models import User
from app.modules.auth.schemas import (
    LoginIn,
    MeUpdateIn,
    OtpRequestIn,
    OtpRequestOut,
    OtpVerifyIn,
    RefreshIn,
    RegisterIn,
    UserOut,
)

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/otp/request/", dependencies=[Depends(limit_by_ip("otp", 10, 3600))])
async def otp_request(
    body: OtpRequestIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    is_new = await service.request_otp(db, redis, body.phone_number)
    return ok(OtpRequestOut(is_new_user=is_new))


@router.post("/otp/verify/", dependencies=[Depends(limit_by_ip("otp-verify", 30, 3600))])
async def otp_verify(
    body: OtpVerifyIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)
):
    return ok(await service.verify_otp(db, redis, body))


@router.post("/register/", status_code=201, dependencies=[Depends(limit_by_ip("register", 5, 3600))])
async def register(body: RegisterIn, db: AsyncSession = Depends(get_db)):
    return ok(await service.register(db, body))


@router.post("/login/", dependencies=[Depends(limit_by_ip("login", 10, 60))])
async def login(body: LoginIn, db: AsyncSession = Depends(get_db), redis: Redis = Depends(get_redis)):
    return ok(await service.login(db, redis, body))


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
