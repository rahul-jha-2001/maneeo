import uuid
from collections.abc import AsyncIterator

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot_api.models import BotKey
from src.main import app
from src.shared.database import async_session_factory
from src.stores.models import Store
from tests.conftest import bootstrap_test_store


@pytest_asyncio.fixture
async def db_session() -> AsyncIterator[AsyncSession]:
    async with async_session_factory() as session:
        yield session


@pytest_asyncio.fixture
async def store_row() -> AsyncIterator[Store]:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, _ = await bootstrap_test_store(client, uid="bot-schema-owner")

    async with async_session_factory() as session:
        store = (
            await session.execute(select(Store).where(Store.id == uuid.UUID(store_id)))
        ).scalar_one()
        yield store


async def test_bot_key_hash_is_unique(db_session: AsyncSession, store_row: Store) -> None:
    db_session.add(
        BotKey(
            store_id=store_row.id,
            key_prefix="mbk_aaaaaaaa",
            key_hash="a" * 64,
            label="one",
        )
    )
    db_session.add(
        BotKey(
            store_id=store_row.id,
            key_prefix="mbk_bbbbbbbb",
            key_hash="a" * 64,
            label="two",
        )
    )
    with pytest.raises(IntegrityError):
        await db_session.flush()


async def test_outbox_pending_index_is_partial(db_session: AsyncSession) -> None:
    row = (
        await db_session.execute(
            text("select indexdef from pg_indexes where indexname = 'ix_bot_outbox_pending'")
        )
    ).scalar_one()
    assert "WHERE (delivered_at IS NULL)" in row
