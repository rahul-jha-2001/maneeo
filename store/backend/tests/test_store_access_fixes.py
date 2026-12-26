import uuid
from unittest.mock import patch

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select

import src.stores.service
from src.main import app
from src.shared.database import get_db_session
from src.stores.models import Store, StoreMembership
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_join_code_collision_retry() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Create an existing store to occupy a join code
        _, _, _ = await bootstrap_test_store(
            client=client,
            uid="initial-owner-uid",
            phone="+919811111111",
            store_name="First Store",
            display_name="First Owner",
        )

        async for session in get_db_session():
            existing_store = (
                await session.scalars(select(Store).order_by(Store.created_at.desc()))
            ).first()
            assert existing_store is not None
            colliding_code = existing_store.join_code
            break

        # Bootstrap a second owner
        owner2_token = "fake-token:owner2-uid:+919822222222"
        res_b2 = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {owner2_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Second Owner"},
        )
        assert res_b2.status_code == 200

        # Simulate generate_join_code: first call returns colliding_code,
        # second returns a unique code
        call_count = 0

        def mock_generate_join_code() -> str:
            nonlocal call_count
            call_count += 1
            if call_count == 1:
                return colliding_code
            return "ZZ99XX"

        store_idem_key = str(uuid.uuid4())
        with patch.object(
            src.stores.service, "generate_join_code", side_effect=mock_generate_join_code
        ):
            res_store = await client.post(
                "/api/v1/stores",
                headers={
                    "Authorization": f"Bearer {owner2_token}",
                    "Idempotency-Key": store_idem_key,
                },
                json={
                    "name": "Second Store Retried",
                    "store_type": "kirana_grocery",
                },
            )

        assert res_store.status_code == 201
        store_data = res_store.json()
        assert store_data["join_code"] == "ZZ99XX"
        second_store_id = store_data["id"]

        # Verify database has exactly 1 store with ZZ99XX and exactly 1 owner membership for it
        async for session in get_db_session():
            stores_count = await session.scalar(
                select(func.count(Store.id)).where(Store.id == uuid.UUID(second_store_id))
            )
            assert stores_count == 1

            memberships = (
                await session.scalars(
                    select(StoreMembership).where(
                        StoreMembership.store_id == uuid.UUID(second_store_id)
                    )
                )
            ).all()
            assert len(memberships) == 1
            assert memberships[0].membership_type == "owner"
            break

        # Verify original client idempotency key replays successfully
        res_replay = await client.post(
            "/api/v1/stores",
            headers={"Authorization": f"Bearer {owner2_token}", "Idempotency-Key": store_idem_key},
            json={
                "name": "Second Store Retried",
                "store_type": "kirana_grocery",
            },
        )
        assert res_replay.status_code == 201
        assert res_replay.json()["id"] == second_store_id
        assert res_replay.json()["join_code"] == "ZZ99XX"


@pytest.mark.asyncio
async def test_approve_access_request_idempotency_hashes_and_versions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="owner-appr-uid",
            phone="+919833333331",
            store_name="Approval Store",
            display_name="Approve Owner",
        )
        res_join = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = res_join.json()["join_code"]

        # Create staff user and access request
        staff_token = "fake-token:staff-appr-uid:+919833333332"
        await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Pending Staff 1"},
        )
        res_req = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert res_req.status_code == 201
        req_id = res_req.json()["id"]
        assert res_req.json()["version"] == 1

        # 1. New key + stale version returns version_conflict (e.g. expected 999 instead of 1)
        res_stale = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"999"', "Idempotency-Key": str(uuid.uuid4())},
            json={"role_codes": ["cashier"]},
        )
        assert res_stale.status_code == 409
        assert res_stale.json()["error"]["code"] == "version_conflict"

        # 2. Approve request with version 1
        approve_key = str(uuid.uuid4())
        res_ok = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": approve_key},
            json={"role_codes": ["cashier"]},
        )
        assert res_ok.status_code == 200
        assert res_ok.json()["status"] == "approved"
        assert res_ok.json()["version"] == 2

        # 3. Same key + same body + same version replays successfully
        res_replay = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": approve_key},
            json={"role_codes": ["cashier"]},
        )
        assert res_replay.status_code == 200
        assert res_replay.json()["status"] == "approved"
        assert res_replay.json()["version"] == 2

        # 4. Same key + same body + different version returns idempotency_conflict
        res_diff_ver = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"2"', "Idempotency-Key": approve_key},
            json={"role_codes": ["cashier"]},
        )
        assert res_diff_ver.status_code == 409
        assert res_diff_ver.json()["error"]["code"] == "idempotency_conflict"


@pytest.mark.asyncio
async def test_reject_access_request_idempotency_hashes_and_versions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="owner-rej-uid",
            phone="+919844444441",
            store_name="Reject Store",
            display_name="Reject Owner",
        )
        res_join = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = res_join.json()["join_code"]

        # Create staff user and access request
        staff_token = "fake-token:staff-rej-uid:+919844444442"
        await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Pending Staff Rej"},
        )
        res_req = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert res_req.status_code == 201
        req_id = res_req.json()["id"]

        # 1. New key + stale version returns version_conflict
        res_stale = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/reject",
            headers={**owner_headers, "If-Match": '"999"', "Idempotency-Key": str(uuid.uuid4())},
        )
        assert res_stale.status_code == 409
        assert res_stale.json()["error"]["code"] == "version_conflict"

        # 2. Reject request with version 1
        reject_key = str(uuid.uuid4())
        res_ok = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/reject",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": reject_key},
        )
        assert res_ok.status_code == 200
        assert res_ok.json()["status"] == "rejected"
        assert res_ok.json()["version"] == 2

        # 3. Same key + same body + same version replays successfully
        res_replay = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/reject",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": reject_key},
        )
        assert res_replay.status_code == 200
        assert res_replay.json()["status"] == "rejected"
        assert res_replay.json()["version"] == 2

        # 4. Same key + same body + different version returns idempotency_conflict
        res_diff_ver = await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/reject",
            headers={**owner_headers, "If-Match": '"2"', "Idempotency-Key": reject_key},
        )
        assert res_diff_ver.status_code == 409
        assert res_diff_ver.json()["error"]["code"] == "idempotency_conflict"


@pytest.mark.asyncio
async def test_update_membership_idempotency_hashes_and_versions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="owner-mem-uid",
            phone="+919855555551",
            store_name="Membership Store",
            display_name="Mem Owner",
        )
        res_join = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = res_join.json()["join_code"]

        # Create staff user and approve membership
        staff_token = "fake-token:staff-mem-uid:+919855555552"
        await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Active Staff Mem"},
        )
        res_req = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        req_id = res_req.json()["id"]

        await client.post(
            f"/api/v1/stores/current/access-requests/{req_id}/approve",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"role_codes": ["inventory"]},
        )

        res_mems = await client.get("/api/v1/stores/current/memberships", headers=owner_headers)
        staff_mem = [m for m in res_mems.json() if m["membership_type"] == "staff"][0]
        mem_id = staff_mem["id"]
        assert staff_mem["version"] == 1

        # 1. Update membership with version 1
        update_key = str(uuid.uuid4())
        res_update = await client.patch(
            f"/api/v1/stores/current/memberships/{mem_id}",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": update_key},
            json={"status": "suspended"},
        )
        assert res_update.status_code == 200
        assert res_update.json()["status"] == "suspended"
        assert res_update.json()["version"] == 2

        # 2. Same key + same body + same version replays successfully
        res_replay = await client.patch(
            f"/api/v1/stores/current/memberships/{mem_id}",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": update_key},
            json={"status": "suspended"},
        )
        assert res_replay.status_code == 200
        assert res_replay.json()["status"] == "suspended"
        assert res_replay.json()["version"] == 2

        # 3. Same key + same body + different version returns idempotency_conflict
        res_diff_ver = await client.patch(
            f"/api/v1/stores/current/memberships/{mem_id}",
            headers={**owner_headers, "If-Match": '"2"', "Idempotency-Key": update_key},
            json={"status": "suspended"},
        )
        assert res_diff_ver.status_code == 409
        assert res_diff_ver.json()["error"]["code"] == "idempotency_conflict"

        # 4. New key + stale version returns version_conflict
        # (membership is at version 2, expected was 1)
        res_stale = await client.patch(
            f"/api/v1/stores/current/memberships/{mem_id}",
            headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"status": "active"},
        )
        assert res_stale.status_code == 409
        assert res_stale.json()["error"]["code"] == "version_conflict"


@pytest.mark.asyncio
async def test_long_untrusted_request_id_does_not_break_access_audit() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
    ) as client:
        _, _, owner_headers = await bootstrap_test_store(
            client=client,
            uid="request-id-owner",
            phone="+919866666661",
            store_name="Request ID Store",
        )
        join_response = await client.get(
            "/api/v1/stores/current/join-code",
            headers=owner_headers,
        )
        join_code = join_response.json()["join_code"]

        staff_token = "fake-token:request-id-staff:+919866666662"
        bootstrap = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Request ID Staff"},
        )
        assert bootstrap.status_code == 200

        response = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff_token}",
                "Idempotency-Key": str(uuid.uuid4()),
                "X-Request-ID": "x" * 512,
            },
            json={"join_code": join_code},
        )

        assert response.status_code == 201, response.text
        assert len(response.headers["x-request-id"]) <= 128
