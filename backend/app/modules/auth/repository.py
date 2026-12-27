from datetime import datetime
from uuid import UUID

from sqlalchemy import select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.auth.models import OtpRequest, RefreshToken, TermsAcceptance, User


async def user_by_phone(db: AsyncSession, phone: str) -> User | None:
    return await db.scalar(select(User).where(User.phone_number == phone))


async def user_by_email(db: AsyncSession, email: str) -> User | None:
    return await db.scalar(select(User).where(User.email == email))


async def latest_live_otp(db: AsyncSession, phone: str, now: datetime) -> OtpRequest | None:
    return await db.scalar(
        select(OtpRequest)
        .where(
            OtpRequest.phone_number == phone, OtpRequest.consumed_at.is_(None), OtpRequest.expires_at > now
        )
        .order_by(OtpRequest.created_at.desc())
        .limit(1)
        .with_for_update()
    )


async def refresh_token_by_hash(db: AsyncSession, token_hash: str) -> RefreshToken | None:
    return await db.scalar(
        select(RefreshToken).where(RefreshToken.token_hash == token_hash).with_for_update()
    )


async def revoke_all_refresh_tokens(db: AsyncSession, user_id: UUID, now: datetime) -> None:
    await db.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=now)
    )


async def add_terms_acceptance(
    db: AsyncSession, user_id: UUID, document: str, version: str, ip_address: str | None
) -> None:
    """Records consent; accepting the same version again (every new login) is a no-op."""
    await db.execute(
        insert(TermsAcceptance)
        .values(user_id=user_id, document=document, version=version, ip_address=ip_address)
        .on_conflict_do_nothing(index_elements=["user_id", "document", "version"])
    )
