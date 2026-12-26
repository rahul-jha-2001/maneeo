import asyncio
import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_store_payment_profile_lifecycle_and_owner_enforcement() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap Store 1 (Owner)
        _, _, headers1 = await bootstrap_test_store(
            client=client,
            uid="pay-owner-1",
            phone="+919811223321",
            store_name="Payment Store 1",
        )
        # Bootstrap Store 2 (Owner)
        _, _, headers2 = await bootstrap_test_store(
            client=client,
            uid="pay-owner-2",
            phone="+919811223322",
            store_name="Payment Store 2",
        )

        # 1. Read absent payment profile -> 200, both null, version 0, ETag "0"
        res_empty = await client.get("/api/v1/store-payment-profile", headers=headers1)
        assert res_empty.status_code == 200
        assert res_empty.json() == {
            "upi_vpa": None,
            "upi_payee_name": None,
            "version": 0,
        }
        assert res_empty.headers["etag"] == '"0"'

        # 2. Validation: partial configuration (only vpa provided) -> 422
        bad_partial = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"0"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "store@bank"},
        )
        assert bad_partial.status_code == 422
        assert bad_partial.json()["error"]["code"] == "validation_error"

        # 3. Validation: invalid VPA format (space in VPA) -> 422
        bad_vpa = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"0"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "store name@bank", "upi_payee_name": "Store"},
        )
        assert bad_vpa.status_code == 422
        assert bad_vpa.json()["error"]["code"] == "validation_error"

        # 4. Create first payment profile with version 0 -> 200, version 1, ETag "1"
        create_key = str(uuid.uuid4())
        create_res = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"0"', "Idempotency-Key": create_key},
            json={"upi_vpa": "rahulstore@bank", "upi_payee_name": "Rahul General Store"},
        )
        assert create_res.status_code == 200
        created = create_res.json()
        assert created["upi_vpa"] == "rahulstore@bank"
        assert created["upi_payee_name"] == "Rahul General Store"
        assert created["version"] == 1
        assert create_res.headers["etag"] == '"1"'

        # 5. Idempotent replay of create
        replay_res = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"0"', "Idempotency-Key": create_key},
            json={"upi_vpa": "rahulstore@bank", "upi_payee_name": "Rahul General Store"},
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["version"] == 1

        # 6. Read configured payment profile
        read_res = await client.get("/api/v1/store-payment-profile", headers=headers1)
        assert read_res.status_code == 200
        assert read_res.json()["upi_vpa"] == "rahulstore@bank"
        assert read_res.headers["etag"] == '"1"'

        # 7. Update profile with version 1 -> version becomes 2
        update_res = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "newstore@upi", "upi_payee_name": "New Name"},
        )
        assert update_res.status_code == 200
        assert update_res.json()["upi_vpa"] == "newstore@upi"
        assert update_res.json()["version"] == 2
        assert update_res.headers["etag"] == '"2"'

        # 8. Stale version conflict (If-Match: "1" while current is 2) -> 409 version_conflict
        stale_res = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "another@upi", "upi_payee_name": "Another"},
        )
        assert stale_res.status_code == 409
        assert stale_res.json()["error"]["code"] == "version_conflict"
        assert stale_res.json()["error"]["details"]["current_version"] == 2

        # 9. Clear profile with both null -> version 3, both null
        clear_res = await client.put(
            "/api/v1/store-payment-profile",
            headers={**headers1, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": None, "upi_payee_name": None},
        )
        assert clear_res.status_code == 200
        assert clear_res.json()["upi_vpa"] is None
        assert clear_res.json()["upi_payee_name"] is None
        assert clear_res.json()["version"] == 3

        # 10. Tenant isolation: Store 2 still sees absent profile
        res_store2 = await client.get("/api/v1/store-payment-profile", headers=headers2)
        assert res_store2.status_code == 200
        assert res_store2.json()["upi_vpa"] is None
        assert res_store2.json()["version"] == 0


@pytest.mark.asyncio
async def test_store_payment_profile_non_owner_forbidden() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap owner
        _, _, owner_headers = await bootstrap_test_store(
            client=client,
            uid="pay-owner-perm",
            phone="+919811223323",
            store_name="Perm Test Store",
        )
        store_id = owner_headers["X-Store-ID"]

        # Get join code
        jc_res = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = jc_res.json()["join_code"]

        # Register cashier staff
        cashier_token = "fake-token:pay-cashier-uid:+919811223324"
        cashier_auth = {"Authorization": f"Bearer {cashier_token}"}
        s_res = await client.post(
            "/api/v1/auth/bootstrap",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={"display_name": "Cashier User"},
        )
        assert s_res.status_code == 200

        # Request access
        req_res = await client.post(
            "/api/v1/store-access-requests",
            headers={**cashier_auth, "Idempotency-Key": str(uuid.uuid4())},
            json={"join_code": join_code},
        )
        assert req_res.status_code == 201
        req_id = req_res.json()["id"]

        # Owner approves with cashier role (which has billing.complete)
        approve_res = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"role_codes": ["cashier"]},
        )
        assert approve_res.status_code == 200

        staff_headers = {**cashier_auth, "X-Store-ID": store_id}

        # Cashier CAN read payment profile (has billing.complete)
        read_staff = await client.get("/api/v1/store-payment-profile", headers=staff_headers)
        assert read_staff.status_code == 200

        # Cashier CANNOT update payment profile (owner only) -> 403
        write_staff = await client.put(
            "/api/v1/store-payment-profile",
            headers={**staff_headers, "If-Match": '"0"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "hack@upi", "upi_payee_name": "Hacked"},
        )
        assert write_staff.status_code == 403
        assert write_staff.json()["error"]["code"] == "permission_denied"


@pytest.mark.asyncio
async def test_two_first_saves_at_once_do_not_deadlock() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client, uid="pay-race", phone="+919811100051")

    async def save(vpa: str) -> int:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
            r = await c.put(
                "/api/v1/store-payment-profile",
                headers={**headers, "If-Match": '"0"', "Idempotency-Key": str(uuid.uuid4())},
                json={"upi_vpa": vpa, "upi_payee_name": "Store"},
            )
            return r.status_code

    codes = await asyncio.wait_for(
        asyncio.gather(save("first@bank"), save("second@bank")), timeout=20
    )

    assert sorted(codes) == [200, 409]
