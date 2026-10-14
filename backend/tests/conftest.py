import uuid
from collections.abc import Iterator

import pytest
import pytest_asyncio
from httpx import AsyncClient
from sqlalchemy import text

from src.identity.firebase import FakeFirebaseTokenVerifier, get_token_verifier
from src.main import app
from src.shared.database import async_session_factory


@pytest_asyncio.fixture(autouse=True)
async def clean_database() -> None:
    async with async_session_factory() as session:
        await session.execute(
            text(
                "TRUNCATE TABLE store_memberships, idempotency_records, stores, users, "
                "shared_barcode_catalog_entries, shared_barcode_catalog_sources CASCADE"
            )
        )
        await session.commit()


@pytest.fixture(autouse=True)
def fake_firebase_verifier() -> Iterator[FakeFirebaseTokenVerifier]:
    fake = FakeFirebaseTokenVerifier()
    app.dependency_overrides[get_token_verifier] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_token_verifier, None)


async def bootstrap_test_store(
    client: AsyncClient,
    uid: str = "test-owner-uid",
    phone: str = "+919876543210",
    store_name: str = "Test Supermarket",
    store_type: str = "general_retail",
    display_name: str = "Test Owner",
) -> tuple[str, str, dict[str, str]]:
    token = f"fake-token:{uid}:{phone}"
    idem_key = str(uuid.uuid4())
    res = await client.post(
        "/api/v1/auth/bootstrap",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": idem_key,
        },
        json={"display_name": display_name},
    )
    assert res.status_code in (200, 201), res.text

    store_idem_key = str(uuid.uuid4())
    res_store = await client.post(
        "/api/v1/stores",
        headers={
            "Authorization": f"Bearer {token}",
            "Idempotency-Key": store_idem_key,
        },
        json={"name": store_name, "store_type": store_type},
    )
    assert res_store.status_code in (200, 201), res_store.text
    store_id = str(res_store.json()["id"])
    headers = {
        "Authorization": f"Bearer {token}",
        "X-Store-ID": store_id,
    }
    return token, store_id, headers
