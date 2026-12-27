from collections.abc import AsyncGenerator, Iterator

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.firebase import FakeFirebaseTokenVerifier, get_token_verifier
from src.main import app
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from tests.db_guard import UnsafeTestDatabaseError, assert_test_database

# Must run before any fixture can touch the database.
try:
    assert_test_database(get_settings().DATABASE_URL)
except UnsafeTestDatabaseError as error:
    pytest.exit(str(error), returncode=2)


@pytest_asyncio.fixture(autouse=True)
async def clean_database() -> None:
    async with async_session_factory() as session:
        tables = await session.scalars(
            text(
                "SELECT tablename FROM pg_tables "
                "WHERE schemaname = 'colony' AND tablename != 'alembic_version'"
            )
        )
        # Far quicker than TRUNCATE on small tables. The setting skips foreign keys and the
        # "history is permanent" triggers, for this transaction only.
        await session.execute(text("SET LOCAL session_replication_role = replica"))
        for name in tables.all():
            await session.execute(text(f'DELETE FROM colony."{name}"'))
        await session.commit()


@pytest.fixture(autouse=True)
def fake_firebase_verifier() -> Iterator[FakeFirebaseTokenVerifier]:
    fake = FakeFirebaseTokenVerifier()
    app.dependency_overrides[get_token_verifier] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_token_verifier, None)


@pytest_asyncio.fixture
async def client() -> AsyncGenerator[AsyncClient]:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
        yield ac


@pytest_asyncio.fixture
async def db() -> AsyncGenerator[AsyncSession]:
    async with async_session_factory() as session:
        yield session
