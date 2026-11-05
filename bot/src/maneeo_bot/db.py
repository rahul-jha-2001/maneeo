"""Async engine and session factory for the bot database."""

from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)

from maneeo_bot.config import get_settings


def make_engine(url: str | None = None) -> AsyncEngine:
    target = url or get_settings().BOT_DATABASE_URL
    return create_async_engine(target)


def make_session_factory(
    engine: AsyncEngine | None = None,
) -> async_sessionmaker[AsyncSession]:
    active = engine or make_engine()
    return async_sessionmaker(active, expire_on_commit=False)
