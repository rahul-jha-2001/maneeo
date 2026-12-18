from collections.abc import AsyncGenerator

import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from src.main import app
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from tests.db_guard import UnsafeTestDatabaseError, assert_test_database

# Must run before any fixture can touch the database.
try:
    assert_test_database(get_settings().DATABASE_URL)
except UnsafeTestDatabaseError as error:
    import pytest

    pytest.exit(str(error), returncode=2)


@pytest_asyncio.fixture(autouse=True)
async def clean_database() -> None:
    async with async_session_factory() as session:
        result = await session.execute(
            text(
                "SELECT tablename FROM pg_tables "
                "WHERE schemaname = 'pharma' AND tablename != 'alembic_version'"
            )
        )
        tables = [row[0] for row in result.fetchall()]
        if tables:
            quoted = ", ".join(f'pharma."{t}"' for t in tables)
            await session.execute(text(f"TRUNCATE TABLE {quoted} CASCADE"))
            await session.commit()


@pytest_asyncio.fixture
async def client() -> AsyncGenerator[AsyncClient]:
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac


@pytest_asyncio.fixture
async def db() -> AsyncGenerator[AsyncSession]:
    async with async_session_factory() as session:
        yield session
