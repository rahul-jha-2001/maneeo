import uuid
from collections.abc import AsyncGenerator, Iterator
from typing import Any

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient, Response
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


@pytest.fixture(autouse=True)
def fake_firebase_verifier() -> Iterator[FakeFirebaseTokenVerifier]:
    fake = FakeFirebaseTokenVerifier()
    app.dependency_overrides[get_token_verifier] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_token_verifier, None)


@pytest_asyncio.fixture
async def client() -> AsyncGenerator[AsyncClient]:
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac


@pytest_asyncio.fixture
async def db() -> AsyncGenerator[AsyncSession]:
    async with async_session_factory() as session:
        yield session


async def auth_headers(
    client: AsyncClient,
    phone: str,
    *,
    uid: str | None = None,
) -> dict[str, str]:
    clean_uid = uid or f"uid-{phone.replace('+', '').replace(' ', '')}"
    token = f"fake-token:{clean_uid}:{phone}"
    headers = {"Authorization": f"Bearer {token}"}
    res = await client.post("/api/auth/session", headers=headers)
    assert res.status_code == 200, res.text
    return headers


async def create_premises(
    client: AsyncClient,
    headers: dict[str, str],
    **overrides: Any,
) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "name": "Test Medical Store",
        "owner_name": "Rajesh Sharma",
        "address_line1": "12 MG Road",
        "city": "Lucknow",
        "pincode": "226001",
        "district": "Lucknow",
        "jurisdiction": "IN-UP",
        "pharmacy_type": "retail",
        "contact_phone": "+919876543210",
    }
    payload.update(overrides)
    res = await client.post("/api/premises", headers=headers, json=payload)
    assert res.status_code == 201, res.text
    data: dict[str, Any] = res.json()
    return data


async def rename_published(
    client: AsyncClient,
    headers: dict[str, str],
    pid: str,
    name: str,
    publisher: dict[str, str] | None = None,
) -> Response:
    """Rename a published pharmacy and publish the new name: the page link
    moves only when the new name is published. Returns the fresh GET."""
    r = await client.patch(f"/api/premises/{pid}", headers=headers, json={"name": name})
    assert r.status_code == 200, r.text
    pub = await client.post(
        f"/api/premises/{pid}/publication",
        headers={**(publisher or headers), "Idempotency-Key": str(uuid.uuid4())},
    )
    assert pub.status_code == 201, pub.text
    return await client.get(f"/api/premises/{pid}", headers=headers)
