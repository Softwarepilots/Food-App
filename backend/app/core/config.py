from decimal import Decimal
from functools import lru_cache
from typing import Annotated, Literal

from pydantic import Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict


class Settings(BaseSettings):
    """Every setting comes from env vars (or .env in local dev). No secrets in code."""

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    environment: Literal["local", "test", "production"] = "local"
    api_prefix: str = "/api/v1"

    # Supabase: use the pooler URL (port 6543) for the app, the direct URL (5432) for migrations.
    database_url: str = "postgresql+asyncpg://postgres:postgres@localhost:5432/garuda"
    migration_database_url: str | None = None
    db_pool_size: int = 10
    db_max_overflow: int = 10

    redis_url: str = "redis://localhost:6379/0"

    # Supabase Storage (banner image uploads, #A10). service_role bypasses RLS for
    # server-side uploads; never expose it to a client app.
    supabase_url: str | None = None
    supabase_service_role_key: SecretStr | None = None

    jwt_secret: SecretStr = SecretStr("change-me-in-env-at-least-32-bytes-long")
    jwt_algorithm: str = "HS256"
    access_token_minutes: int = 15
    refresh_token_days: int = 30

    otp_ttl_minutes: int = 5
    otp_max_attempts: int = 5

    # Forgot password (#77/#78) for partner and admin accounts: a 6-digit code by email,
    # kept (hashed) in Redis. Without RESEND_API_KEY the code is only logged (non-production).
    password_reset_ttl_minutes: int = 10
    password_reset_max_attempts: int = 5
    resend_api_key: SecretStr | None = None
    mail_from: str = "Garuda <onboarding@resend.dev>"

    # Firebase Phone Auth (customer login, #1/#2 replacement): verifies the app's Firebase
    # ID token server-side via firebase-admin. Service account key is a secret file, never
    # committed; path is env-only like SUPABASE_SERVICE_ROLE_KEY.
    firebase_project_id: str | None = None
    firebase_service_account_path: str | None = None

    # MSG91 OTP Widget (customer login, alt. path alongside Firebase): verifies the widget's
    # access-token server-side via control.msg91.com. Account-level authkey, not the client
    # widget's own authToken — never ship this one to the app.
    msg91_auth_key: str | None = None

    # Razorpay (online payments, #67-69). key_id is not secret — it ships to the Flutter app
    # for Checkout — but key_secret and webhook_secret are server-only.
    razorpay_key_id: str | None = None
    razorpay_key_secret: SecretStr | None = None
    razorpay_webhook_secret: SecretStr | None = None

    # Google Geocoding API (#122: map point -> address name, Swiggy-like accuracy). Server-only;
    # unset = #122 says `not_configured` and the apps use OpenStreetMap as before.
    google_maps_api_key: SecretStr | None = None

    # How close (straight-line metres) a rider must be to the restaurant pin for #124 Arrived and
    # to the customer's pin for #43 Delivered. Wide enough for phone GPS and a slightly-off pin.
    rider_geofence_m: int = 200

    # How many orders a rider may carry at once (#41). Extra orders must come from the same
    # restaurant and be added before the first is picked up, so it's one pickup stop.
    rider_max_orders: int = 2

    # Nearby dispatch (migration 0017). New orders are offered to Pilots within this many km
    # (straight line from their GPS to the restaurant), nearest first.
    rider_job_radius_km: float = 5
    # A Pilot who accepted but hasn't moved RIDER_MOVE_M in this many minutes (and isn't at the
    # restaurant) is taken off the order, which goes back to nearby Pilots (arq worker, every minute).
    rider_idle_release_min: int = 10
    rider_move_m: int = 50

    # Customers see restaurants within this many km (straight line) of their delivery point (#13).
    customer_explore_km: float = 20

    # Flat delivery fee (INR) added to every order by POST /orders/ (#24).
    delivery_fee: Decimal = Decimal("30.00")

    # Restaurant/rider documents: same Supabase project as banners (supabase_url and
    # supabase_service_role_key above), but a private bucket read via short-lived signed URLs.
    supabase_documents_bucket: str = "documents"
    document_max_bytes: int = 5 * 1024 * 1024  # 5 MB per file (DB CHECK allows up to 10 MB)
    signed_url_seconds: int = 300  # read links for document files expire after 5 minutes
    storage_timeout_seconds: float = 30.0

    # Comma-separated in env: CORS_ORIGINS=https://admin.garuda.in,https://partner.garuda.in
    cors_origins: Annotated[list[str], NoDecode] = Field(default_factory=list)

    @field_validator("cors_origins", mode="before")
    @classmethod
    def _split_origins(cls, v: object) -> object:
        if isinstance(v, str):
            return [o.strip() for o in v.split(",") if o.strip()]
        return v

    @property
    def is_production(self) -> bool:
        return self.environment == "production"


@lru_cache
def get_settings() -> Settings:
    s = Settings()
    if s.is_production:
        if "change-me" in s.jwt_secret.get_secret_value() or len(s.jwt_secret.get_secret_value()) < 32:
            raise RuntimeError("JWT_SECRET must be set to a random value of 32+ chars in production")
        if "*" in s.cors_origins:
            raise RuntimeError("CORS_ORIGINS must be an explicit allowlist in production")
    return s


settings = get_settings()
