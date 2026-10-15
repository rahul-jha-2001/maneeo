import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_store_creation_requires_and_returns_valid_store_type() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token = "fake-token:store-type-owner:+919100000001"
        auth_headers = {"Authorization": f"Bearer {token}"}
        bootstrap = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**auth_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Store Type Owner"},
        )
        assert bootstrap.status_code in (200, 201), bootstrap.text

        missing = await client.post(
            "/api/v1/stores",
            headers={**auth_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "Missing Type Store"},
        )
        assert missing.status_code == 422

        invalid = await client.post(
            "/api/v1/stores",
            headers={**auth_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "Invalid Type Store", "store_type": "unknown"},
        )
        assert invalid.status_code == 422

        created = await client.post(
            "/api/v1/stores",
            headers={**auth_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "Neighbourhood Kirana", "store_type": "kirana_grocery"},
        )
        assert created.status_code == 201, created.text
        assert created.json()["store_type"] == "kirana_grocery"

        store_id = created.json()["id"]
        current = await client.get(
            "/api/v1/stores/current",
            headers={**auth_headers, "X-Store-ID": store_id},
        )
        assert current.status_code == 200, current.text
        assert current.json()["store_type"] == "kirana_grocery"

        refreshed = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**auth_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={},
        )
        assert refreshed.status_code == 200, refreshed.text
        assert refreshed.json()["stores"][0]["store_type"] == "kirana_grocery"


@pytest.mark.asyncio
async def test_tenant_isolation_and_store_context() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap Store 1
        token1, store1_id, _ = await bootstrap_test_store(
            client=client,
            uid="user-store-1",
            phone="+919111111111",
            store_name="Store Alpha",
        )

        # Bootstrap Store 2
        token2, store2_id, _ = await bootstrap_test_store(
            client=client,
            uid="user-store-2",
            phone="+919222222222",
            store_name="Store Beta",
        )

        # 1. Missing X-Store-ID -> 400 invalid_store_context
        res_missing = await client.get(
            "/api/v1/stores/current",
            headers={"Authorization": f"Bearer {token1}"},
        )
        assert res_missing.status_code == 400
        assert res_missing.json()["error"]["code"] == "invalid_store_context"

        # 2. Malformed X-Store-ID -> 400 invalid_store_context
        res_malformed = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": "not-a-uuid",
            },
        )
        assert res_malformed.status_code == 400
        assert res_malformed.json()["error"]["code"] == "invalid_store_context"

        # 3. Cross-store access: User 1 tries to access Store 2 -> 404 store_not_found
        res_cross = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": store2_id,
            },
        )
        assert res_cross.status_code == 404
        assert res_cross.json()["error"]["code"] == "store_not_found"

        # 4. Non-existent store ID -> 404 store_not_found
        res_random = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": str(uuid.uuid4()),
            },
        )
        assert res_random.status_code == 404
        assert res_random.json()["error"]["code"] == "store_not_found"

        # 5. User 1 accessing Store 1 -> 200 OK
        res_store1 = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": store1_id,
            },
        )
        assert res_store1.status_code == 200
        assert res_store1.json()["name"] == "Store Alpha"
        assert res_store1.json()["id"] == store1_id

        # 6. User 2 accessing Store 2 -> 200 OK
        res_store2 = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token2}",
                "X-Store-ID": store2_id,
            },
        )
        assert res_store2.status_code == 200
        assert res_store2.json()["name"] == "Store Beta"
        assert res_store2.json()["id"] == store2_id
