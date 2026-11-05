"""Shared test setup: a migrated test database, truncated between tests."""

from __future__ import annotations

import os
import subprocess
from collections.abc import AsyncIterator
from pathlib import Path

import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

ROOT = Path(__file__).resolve().parents[1]  # bot/
TEST_URL = "postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot_test"


@pytest.fixture(autouse=True)
def _no_paid_llm(monkeypatch: pytest.MonkeyPatch) -> None:
    """A key in bot/.env must not make app tests call the real LLM (paid, flaky).

    The bot app switches the LLM parser on when a key is configured; in tests it stays
    on the plain parser unless RUN_LLM_TESTS=1 is set.
    """
    if os.environ.get("RUN_LLM_TESTS") != "1":
        monkeypatch.setattr("maneeo_bot.app.llm_configured", lambda: False)


@pytest.fixture(scope="session", autouse=True)
def _migrate() -> None:
    subprocess.run(["alembic", "-c", "alembic.ini", "upgrade", "head"], check=True, cwd=ROOT)


@pytest.fixture
async def db() -> AsyncIterator[AsyncSession]:
    engine = create_async_engine(TEST_URL)
    session_factory = async_sessionmaker(engine, expire_on_commit=False)
    async with engine.begin() as conn:
        await conn.execute(text("TRUNCATE chat_messages, conversations RESTART IDENTITY CASCADE"))
        await conn.commit()
    async with session_factory() as session:
        yield session
    await engine.dispose()
