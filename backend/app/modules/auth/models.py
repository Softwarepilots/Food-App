from datetime import datetime
from uuid import UUID

from sqlalchemy import ForeignKey, Identity, SmallInteger, text
from sqlalchemy.dialects.postgresql import CITEXT, ENUM
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base

USER_ROLES = ("customer", "restaurant_owner", "delivery_partner", "admin")
user_role = ENUM(*USER_ROLES, name="user_role", create_type=False)


class User(Base):
    __tablename__ = "users"

    id: Mapped[UUID] = mapped_column(primary_key=True, server_default=text("gen_random_uuid()"))
    role: Mapped[str] = mapped_column(user_role)
    full_name: Mapped[str] = mapped_column(server_default="")
    email: Mapped[str | None] = mapped_column(CITEXT, unique=True)
    phone_number: Mapped[str] = mapped_column(unique=True)
    password_hash: Mapped[str | None]
    profile_image_url: Mapped[str | None]
    gender: Mapped[str | None]  # 'male' | 'female' | 'other' (CHECK, migration 0008)
    is_phone_verified: Mapped[bool] = mapped_column(server_default=text("false"))
    is_email_verified: Mapped[bool] = mapped_column(server_default=text("false"))
    is_active: Mapped[bool] = mapped_column(server_default=text("true"))
    last_login_at: Mapped[datetime | None]
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
    updated_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class OtpRequest(Base):
    __tablename__ = "otp_requests"

    id: Mapped[int] = mapped_column(Identity(always=True), primary_key=True)
    phone_number: Mapped[str]
    code_hash: Mapped[str]
    attempts: Mapped[int] = mapped_column(SmallInteger, server_default=text("0"))
    expires_at: Mapped[datetime]
    consumed_at: Mapped[datetime | None]
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class RefreshToken(Base):
    __tablename__ = "refresh_tokens"

    id: Mapped[int] = mapped_column(Identity(always=True), primary_key=True)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    token_hash: Mapped[str] = mapped_column(unique=True)
    expires_at: Mapped[datetime]
    revoked_at: Mapped[datetime | None]
    created_at: Mapped[datetime] = mapped_column(server_default=text("now()"))


class TermsAcceptance(Base):
    """Append-only consent record (migration 0013): written by #66 when an app sends
    `terms_version`, at most once per user, document and version."""

    __tablename__ = "terms_acceptances"

    id: Mapped[int] = mapped_column(Identity(always=True), primary_key=True)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    document: Mapped[str]  # 'customer_terms' | 'pilot_terms' | 'partner_terms' (CHECK)
    version: Mapped[str]
    ip_address: Mapped[str | None]
    accepted_at: Mapped[datetime] = mapped_column(server_default=text("now()"))
