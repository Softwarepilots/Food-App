from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, StringConstraints

# Same rule as the users.phone_number CHECK, so the app gets a field error, not a DB error.
Phone = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^\+?[1-9][0-9]{7,14}$")]
Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
Password = Annotated[str, StringConstraints(min_length=8, max_length=128)]
# Same values as the users.gender CHECK (migration 0008).
Gender = Literal["male", "female", "other"]


class OtpRequestIn(BaseModel):
    phone_number: Phone


class OtpRequestOut(BaseModel):
    is_new_user: bool


Otp = Annotated[str, StringConstraints(pattern=r"^[0-9]{6}$")]


class OtpVerifyIn(BaseModel):
    phone_number: Phone
    otp: Otp
    full_name: Name | None = None


class FirebaseAuthIn(BaseModel):
    id_token: Annotated[str, StringConstraints(min_length=1, max_length=4096)]
    # Only used for a brand-new account; the phone number itself comes from the token.
    full_name: Name | None = None
    # The app signing in: the customer app (default), Garuda Pilot or Garuda Partner. A Pilot or
    # Partner number with no account and no full_name is a 404 (the app offers "Register here");
    # with full_name it signs up.
    role: Literal["customer", "delivery_partner", "restaurant_owner"] = "customer"
    # Pilot / Partner sign-up; also fills an account's gender once if it was never set.
    gender: Gender | None = None
    # Partner sign-up: the email, its password and the code #121 sent there.
    email: EmailStr | None = None
    password: Password | None = None
    email_code: Otp | None = None


class Msg91AuthIn(BaseModel):
    access_token: Annotated[str, StringConstraints(min_length=1, max_length=4096)]
    # Only used for a brand-new account; the phone number itself comes from the token.
    full_name: Name | None = None


class RegisterIn(BaseModel):
    email: EmailStr
    phone_number: Phone
    full_name: Name
    password: Password
    role: Literal["restaurant_owner", "delivery_partner"]  # admins are never self-registered


class LoginIn(BaseModel):
    email: EmailStr
    password: Annotated[str, StringConstraints(min_length=1, max_length=128)]
    # The app signing in says which role it serves; another role gets 403 and no tokens.
    # Optional so existing callers keep working. Customers use OTP, never this endpoint.
    role: Literal["restaurant_owner", "delivery_partner", "admin"] | None = None
    # Only for an owner whose email isn't verified yet: the code from the `email_not_verified` 403.
    email_code: Otp | None = None


class EmailCodeIn(BaseModel):
    """#121"""

    email: EmailStr


class EmailCodeCheckIn(EmailCodeIn):
    """#122"""

    email_code: Otp


PartnerRole = Literal["restaurant_owner", "delivery_partner", "admin"]


class ForgotPasswordIn(BaseModel):
    """#77. `role` = the app asking, so a rider's email can't reset from the admin app."""

    email: EmailStr
    role: PartnerRole | None = None


class ResetPasswordIn(BaseModel):
    """#78. `new_password` follows the same rule as registration (8-128 characters)."""

    email: EmailStr
    code: Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^[0-9]{6}$")]
    new_password: Password
    role: PartnerRole | None = None


class RefreshIn(BaseModel):
    refresh: Annotated[str, StringConstraints(min_length=1, max_length=200)]


class MeUpdateIn(BaseModel):
    full_name: Name | None = None
    phone_number: Phone | None = None
    gender: Gender | None = None
    # Required only when phone_number differs: the code #1 sent to the NEW number.
    otp: Otp | None = None


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    email: str | None
    phone_number: str
    full_name: str
    role: str
    profile_image_url: str | None
    gender: str | None
    is_phone_verified: bool
    is_email_verified: bool
    is_active: bool
    created_at: datetime


class TokensOut(BaseModel):
    access: str
    refresh: str


class AuthOut(TokensOut):
    user: UserOut
