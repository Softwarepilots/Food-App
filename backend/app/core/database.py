from collections.abc import AsyncIterator
from datetime import datetime
from uuid import UUID

from sqlalchemy import DateTime, text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase

from app.core.config import settings

engine = create_async_engine(
    settings.database_url,
    pool_size=settings.db_pool_size,
    max_overflow=settings.db_max_overflow,
    pool_pre_ping=True,
    # Supabase's pooler (PgBouncer, transaction mode) can't keep prepared statements.
    connect_args={"statement_cache_size": 0, "prepared_statement_cache_size": 0},
)
SessionLocal = async_sessionmaker(engine, expire_on_commit=False)


class Base(DeclarativeBase):
    """Tables are owned by migrations/sql. Models only map them; never call create_all()."""

    # Every timestamp column in the schema is `timestamptz`, and the code uses aware UTC datetimes.
    # Without this, SQLAlchemy binds Mapped[datetime] as TIMESTAMP WITHOUT TIME ZONE and asyncpg
    # rejects aware values ("can't subtract offset-naive and offset-aware datetimes").
    type_annotation_map = {datetime: DateTime(timezone=True)}


async def get_session() -> AsyncIterator[AsyncSession]:
    async with SessionLocal() as session:
        yield session


async def set_actor(session: AsyncSession, user_id: UUID) -> None:
    """Order-status triggers read app.user_id. Call inside the same transaction as the write."""
    await session.execute(text("SELECT set_config('app.user_id', :uid, true)"), {"uid": str(user_id)})
