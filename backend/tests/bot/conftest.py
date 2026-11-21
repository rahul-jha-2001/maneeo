import os
import uuid
from collections.abc import AsyncIterator
from importlib import import_module

import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.database import async_session_factory
from tests.orders_flow import api, store


@pytest.fixture(autouse=True)
def _no_paid_llm(monkeypatch: pytest.MonkeyPatch) -> None:
    if os.environ.get("RUN_LLM_TESTS") == "1":
        return
    try:
        lifespan = import_module("src.bot.lifespan")
    except ModuleNotFoundError as exc:
        if exc.name != "src.bot.lifespan":
            raise
    else:
        monkeypatch.setattr(lifespan, "llm_configured", lambda: False)


@pytest.fixture
async def db() -> AsyncIterator[AsyncSession]:
    async with async_session_factory() as session:
        yield session


async def new_store() -> uuid.UUID:
    async with api() as client:
        id_, _ = await store(client)
    return uuid.UUID(id_)


@pytest.fixture
async def store_id() -> uuid.UUID:
    return await new_store()
