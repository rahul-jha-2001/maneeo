import uuid
from collections.abc import AsyncIterator

import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.database import async_session_factory
from tests.orders_flow import api, store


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
