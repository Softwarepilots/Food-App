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

    jwt_secret: SecretStr = SecretStr("change-me-in-env-at-least-32-bytes-long")
    jwt_algorithm: str = "HS256"
    access_token_minutes: int = 15
    refresh_token_days: int = 30

    otp_ttl_minutes: int = 5
    otp_max_attempts: int = 5

    # Flat delivery fee (INR) added to every order by POST /orders/ (#24).
    delivery_fee: Decimal = Decimal("30.00")

    # Supabase Storage (restaurant documents). Only the backend uses these; apps never see them.
    # The service-role/secret key bypasses RLS and bucket policies: keep it server-side only.
    supabase_url: str | None = None
    supabase_service_role_key: SecretStr | None = None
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
