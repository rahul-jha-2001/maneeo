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


@pytest.mark.asyncio
async def test_store_stock_policy_default_update_idempotency_and_rbac() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner_token, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="stock-policy-owner",
            phone="+919300000001",
            store_name="Policy Kirana",
        )
        owner_auth = {"Authorization": f"Bearer {owner_token}"}

        # 1. Default stock_policy is 'warn' in GET /stores/current, bootstrap, and /auth/me
        current_res = await client.get("/api/v1/stores/current", headers=owner_headers)
        assert current_res.status_code == 200, current_res.text
        assert current_res.json()["stock_policy"] == "warn"

        boot_res = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**owner_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={},
        )
        assert boot_res.status_code == 200, boot_res.text
        assert boot_res.json()["stores"][0]["stock_policy"] == "warn"

        me_res = await client.get("/api/v1/auth/me", headers=owner_auth)
        assert me_res.status_code == 200, me_res.text
        assert me_res.json()["stores"][0]["stock_policy"] == "warn"

        # 2. Missing Idempotency-Key -> 400
        missing_key = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers=owner_headers,
            json={"stock_policy": "allow"},
        )
        assert missing_key.status_code == 400
        assert missing_key.json()["error"]["code"] == "idempotency_key_required"

        # 3. Invalid stock_policy value -> 422
        invalid_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**owner_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "ignore"},
        )
        assert invalid_res.status_code == 422
        assert invalid_res.json()["error"]["code"] == "validation_error"

        # 4. Owner updates stock_policy -> 'allow' (no If-Match needed)
        allow_key = str(uuid.uuid4())
        allow_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**owner_headers, "Idempotency-Key": allow_key},
            json={"stock_policy": "allow"},
        )
        assert allow_res.status_code == 200, allow_res.text
        assert allow_res.json()["id"] == store_id
        assert allow_res.json()["stock_policy"] == "allow"

        # GET /stores/current and bootstrap/me reflect 'allow'
        current_after_allow = await client.get("/api/v1/stores/current", headers=owner_headers)
        assert current_after_allow.status_code == 200
        assert current_after_allow.json()["stock_policy"] == "allow"

        boot_after_allow = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**owner_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={},
        )
        assert boot_after_allow.status_code == 200
        assert boot_after_allow.json()["stores"][0]["stock_policy"] == "allow"

        me_after_allow = await client.get("/api/v1/auth/me", headers=owner_auth)
        assert me_after_allow.status_code == 200
        assert me_after_allow.json()["stores"][0]["stock_policy"] == "allow"

        # 5. Same Idempotency-Key with different payload -> 409 idempotency_conflict
        conflict_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**owner_headers, "Idempotency-Key": allow_key},
            json={"stock_policy": "block"},
        )
        assert conflict_res.status_code == 409
        assert conflict_res.json()["error"]["code"] == "idempotency_conflict"

        # 6. Last write wins: owner updates to 'block' with new key
        block_res = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**owner_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "block"},
        )
        assert block_res.status_code == 200, block_res.text
        assert block_res.json()["stock_policy"] == "block"

        # 7. Replaying allow_key returns cached 'allow' result and does NOT overwrite 'block'
        replay_allow = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**owner_headers, "Idempotency-Key": allow_key},
            json={"stock_policy": "allow"},
        )
        assert replay_allow.status_code == 200
        assert replay_allow.json() == allow_res.json()

        current_still_block = await client.get("/api/v1/stores/current", headers=owner_headers)
        assert current_still_block.status_code == 200
        assert current_still_block.json()["stock_policy"] == "block"

        # 8. Cashier cannot update stock_policy (403 permission_denied), but can read it
        jc_res = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        assert jc_res.status_code == 200
        join_code = jc_res.json()["join_code"]

        cashier_token = "fake-token:stock-policy-cashier:+919300000002"
        cashier_auth = {"Authorization": f"Bearer {cashier_token}"}
        cashier_boot = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Policy Cashier"},
        )
        assert cashier_boot.status_code == 200

        req_res = await client.post(
            "/api/v1/store-access-requests",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={"join_code": join_code},
        )
        assert req_res.status_code == 201
        req_id = req_res.json()["id"]

        approve_res = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"role_codes": ["cashier"]},
        )
        assert approve_res.status_code == 200

        cashier_headers = {**cashier_auth, "X-Store-ID": store_id}

        cashier_read = await client.get("/api/v1/stores/current", headers=cashier_headers)
        assert cashier_read.status_code == 200
        assert cashier_read.json()["stock_policy"] == "block"

        cashier_boot_after = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={},
        )
        assert cashier_boot_after.status_code == 200
        assert cashier_boot_after.json()["stores"][0]["stock_policy"] == "block"

        cashier_write = await client.put(
            "/api/v1/stores/current/stock-policy",
            headers={**cashier_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"stock_policy": "allow"},
        )
        assert cashier_write.status_code == 403
        assert cashier_write.json()["error"]["code"] == "permission_denied"
