import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app


@pytest.mark.asyncio
async def test_tenant_isolation_and_store_context() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Register Store 1
        res1 = await client.post(
            "/api/v1/auth/register",
            json={
                "phone_number": "+919111111111",
                "password": "Password12345!",
                "store_name": "Store Alpha",
            },
        )
        assert res1.status_code == 201
        data1 = res1.json()
        token1 = data1["access_token"]
        store1_id = data1["store"]["id"]

        # Register Store 2
        res2 = await client.post(
            "/api/v1/auth/register",
            json={
                "phone_number": "+919222222222",
                "password": "Password12345!",
                "store_name": "Store Beta",
            },
        )
        assert res2.status_code == 201
        data2 = res2.json()
        token2 = data2["access_token"]
        store2_id = data2["store"]["id"]

        # 1. Missing X-Store-ID
        res_missing = await client.get(
            "/api/v1/stores/current",
            headers={"Authorization": f"Bearer {token1}"},
        )
        assert res_missing.status_code == 422
        assert res_missing.json()["error"]["code"] == "validation_error"

        # 2. Malformed X-Store-ID
        res_malformed = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": "not-a-uuid",
            },
        )
        assert res_malformed.status_code == 422
        assert "Invalid X-Store-ID UUID format" in res_malformed.json()["error"]["message"]

        # 3. Cross-store access: User 1 tries to access Store 2 -> 403 Forbidden
        res_cross = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": store2_id,
            },
        )
        assert res_cross.status_code == 403
        assert res_cross.json()["error"]["code"] == "forbidden"

        # 4. Non-existent store ID -> 403 Forbidden
        res_random = await client.get(
            "/api/v1/stores/current",
            headers={
                "Authorization": f"Bearer {token1}",
                "X-Store-ID": str(uuid.uuid4()),
            },
        )
        assert res_random.status_code == 403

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
