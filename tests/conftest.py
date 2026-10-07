import uuid

import pytest_asyncio
from httpx import AsyncClient
from sqlalchemy import text

from src.shared.database import async_session_factory


@pytest_asyncio.fixture(autouse=True)
async def clean_database() -> None:
    async with async_session_factory() as session:
        await session.execute(
            text("TRUNCATE TABLE store_memberships, idempotency_records, stores, users CASCADE")
        )
        await session.commit()


async def bootstrap_test_store(
    client: AsyncClient,
    uid: str = "test-owner-uid",
    phone: str = "+919876543210",
    store_name: str = "Test Supermarket",
) -> tuple[str, str, dict[str, str]]:
    token = f"fake-token:{uid}:{phone}"
    idem_key = str(uuid.uuid4())
    res = await client.post(
        "/api/v1/auth/bootstrap",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": idem_key,
        },
        json={"store_name": store_name},
    )
    assert res.status_code in (200, 201), res.text
    data = res.json()
    store_id = data["stores"][0]["store_id"]
    headers = {
        "Authorization": f"Bearer {token}",
        "X-Store-ID": store_id,
    }
    return token, store_id, headers
