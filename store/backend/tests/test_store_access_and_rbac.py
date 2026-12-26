import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_rbac_and_store_access_full_lifecycle() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Bootstrap Owner and Store
        owner_token, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="owner-uid",
            phone="+919800000001",
            store_name="Flagship Supermart",
            store_type="pharmacy",
            display_name="Boss Owner",
        )

        # 2. Owner reads join code
        res_join = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        assert res_join.status_code == 200
        join_code = res_join.json()["join_code"]
        assert len(join_code) == 6

        # 3. Bootstrap Staff User 1 (not in store yet)
        staff1_token = "fake-token:staff1-uid:+919800000002"
        res_s1_boot = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {staff1_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Ramu Inventory"},
        )
        assert res_s1_boot.status_code == 200

        # Staff 1 attempts to read join code -> 404 store_not_found (no membership)
        res_s1_fake_tenant = await client.get(
            "/api/v1/stores/current/join-code",
            headers={"Authorization": f"Bearer {staff1_token}", "X-Store-ID": store_id},
        )
        assert res_s1_fake_tenant.status_code == 404

        # 4. Access request with invalid code -> 404 invalid_join_code
        res_bad_code = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff1_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": "INVALID"},
        )
        assert res_bad_code.status_code == 404
        assert res_bad_code.json()["error"]["code"] == "invalid_join_code"

        # 5. Owner requests to join own store -> 409 already_store_member
        res_owner_join = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {owner_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert res_owner_join.status_code == 409
        assert res_owner_join.json()["error"]["code"] == "already_store_member"

        # 6. Staff 1 requests to join with valid code (case-insensitive & whitespace trimmed)
        req1_idem = str(uuid.uuid4())
        res_req1 = await client.post(
            "/api/v1/store-access-requests",
            headers={"Authorization": f"Bearer {staff1_token}", "Idempotency-Key": req1_idem},
            json={"join_code": f"  {join_code.lower()}  "},
        )
        assert res_req1.status_code == 201
        req1_data = res_req1.json()
        assert req1_data["store_name"] == "Flagship Supermart"
        assert req1_data["status"] == "pending"
        assert req1_data["version"] == 1
        request1_id = req1_data["id"]

        # Replay identical request with same idempotency key -> 201 with identical payload
        res_req1_replay = await client.post(
            "/api/v1/store-access-requests",
            headers={"Authorization": f"Bearer {staff1_token}", "Idempotency-Key": req1_idem},
            json={"join_code": join_code},
        )
        assert res_req1_replay.status_code == 201
        assert res_req1_replay.json()["id"] == request1_id

        # Staff 1 requests again with different idempotency key -> 409 access_request_pending
        res_req1_dup = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff1_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert res_req1_dup.status_code == 409
        assert res_req1_dup.json()["error"]["code"] == "access_request_pending"

        # Staff 1 checks own requests
        res_my_reqs = await client.get(
            "/api/v1/store-access-requests/mine",
            headers={"Authorization": f"Bearer {staff1_token}"},
        )
        assert res_my_reqs.status_code == 200
        my_reqs = res_my_reqs.json()
        assert len(my_reqs) == 1
        assert my_reqs[0]["id"] == request1_id
        assert my_reqs[0]["status"] == "pending"

        # 7. Owner lists access requests
        res_admin_reqs = await client.get(
            "/api/v1/stores/current/access-requests",
            headers=owner_headers,
        )
        assert res_admin_reqs.status_code == 200
        admin_reqs = res_admin_reqs.json()
        assert len(admin_reqs) == 1
        assert admin_reqs[0]["id"] == request1_id
        assert admin_reqs[0]["display_name"] == "Ramu Inventory"
        assert admin_reqs[0]["phone_number"] == "+919800000002"

        # 8. Approve with invalid roles -> 422 invalid_role
        res_app_invalid = await client.post(
            f"/api/v1/stores/current/access-requests/{request1_id}/approve",
            headers={
                **owner_headers,
                "If-Match": '"1"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"role_codes": ["superadmin"]},
        )
        assert res_app_invalid.status_code == 422
        assert res_app_invalid.json()["error"]["code"] == "invalid_role"

        # Approve with stale If-Match -> 409 version_conflict
        res_app_stale = await client.post(
            f"/api/v1/stores/current/access-requests/{request1_id}/approve",
            headers={
                **owner_headers,
                "If-Match": '"99"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"role_codes": ["inventory"]},
        )
        assert res_app_stale.status_code == 409
        assert res_app_stale.json()["error"]["code"] == "version_conflict"

        # 9. Successfully approve Staff 1 with role 'inventory'
        app_key = str(uuid.uuid4())
        res_app = await client.post(
            f"/api/v1/stores/current/access-requests/{request1_id}/approve",
            headers={
                **owner_headers,
                "If-Match": '"1"',
                "Idempotency-Key": app_key,
            },
            json={"role_codes": ["inventory"]},
        )
        assert res_app.status_code == 200
        assert res_app.json()["status"] == "approved"
        assert res_app.json()["version"] == 2

        # Replay approval
        res_app_replay = await client.post(
            f"/api/v1/stores/current/access-requests/{request1_id}/approve",
            headers={
                **owner_headers,
                "If-Match": '"1"',
                "Idempotency-Key": app_key,
            },
            json={"role_codes": ["inventory"]},
        )
        assert res_app_replay.status_code == 200
        assert res_app_replay.json()["status"] == "approved"

        # Attempt to decide already decided request with new key -> 409 access_request_decided
        res_app_again = await client.post(
            f"/api/v1/stores/current/access-requests/{request1_id}/approve",
            headers={
                **owner_headers,
                "If-Match": '"2"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"role_codes": ["inventory"]},
        )
        assert res_app_again.status_code == 409
        assert res_app_again.json()["error"]["code"] == "access_request_decided"

        # 10. Verify Staff 1 now has active tenant access
        staff1_headers = {
            "Authorization": f"Bearer {staff1_token}",
            "X-Store-ID": store_id,
        }
        res_s1_me = await client.get(
            "/api/v1/auth/me", headers={"Authorization": f"Bearer {staff1_token}"}
        )
        assert res_s1_me.status_code == 200
        s1_stores = res_s1_me.json()["stores"]
        assert len(s1_stores) == 1
        assert s1_stores[0]["store_id"] == store_id
        assert s1_stores[0]["store_type"] == "pharmacy"
        assert s1_stores[0]["is_owner"] is False
        assert s1_stores[0]["roles"] == ["inventory"]
        assert "inventory.read" in s1_stores[0]["permissions"]
        assert "inventory.adjust" in s1_stores[0]["permissions"]
        assert "catalog.read" in s1_stores[0]["permissions"]
        assert "billing.create" not in s1_stores[0]["permissions"]
        assert "store.users.manage" not in s1_stores[0]["permissions"]

        # Staff 1 can read store details
        res_s1_store = await client.get("/api/v1/stores/current", headers=staff1_headers)
        assert res_s1_store.status_code == 200
        assert res_s1_store.json()["store_type"] == "pharmacy"

        # Staff 1 cannot read join code -> 403 permission_denied
        res_s1_join = await client.get("/api/v1/stores/current/join-code", headers=staff1_headers)
        assert res_s1_join.status_code == 403
        assert res_s1_join.json()["error"]["code"] == "permission_denied"

        # Staff 1 cannot create bills (cashier only) -> 403 permission_denied
        res_s1_bill = await client.post(
            "/api/v1/bills",
            headers={**staff1_headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert res_s1_bill.status_code == 403
        assert res_s1_bill.json()["error"]["code"] == "permission_denied"

        # Staff 1 CAN create products (catalog.write is granted to inventory)
        res_s1_prod = await client.post(
            "/api/v1/products",
            headers={**staff1_headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Inventory Item 1",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 50,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1500,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert res_s1_prod.status_code == 201

        # 11. Owner lists memberships
        res_mems = await client.get("/api/v1/stores/current/memberships", headers=owner_headers)
        assert res_mems.status_code == 200
        mems = res_mems.json()
        assert len(mems) == 2  # owner + staff1
        staff1_mem = next(m for m in mems if m["display_name"] == "Ramu Inventory")
        assert staff1_mem["membership_type"] == "staff"
        assert staff1_mem["status"] == "active"
        assert staff1_mem["roles"] == ["inventory"]
        staff1_mem_id = staff1_mem["id"]
        staff1_mem_ver = staff1_mem["version"]

        # Owner cannot mutate owner membership -> 409 owner_membership_immutable
        owner_mem = next(m for m in mems if m["membership_type"] == "owner")
        res_mut_owner = await client.patch(
            f"/api/v1/stores/current/memberships/{owner_mem['id']}",
            headers={
                **owner_headers,
                "If-Match": f'"{owner_mem["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"status": "suspended"},
        )
        assert res_mut_owner.status_code == 409
        assert res_mut_owner.json()["error"]["code"] == "owner_membership_immutable"

        # 12. Owner suspends Staff 1
        res_susp = await client.patch(
            f"/api/v1/stores/current/memberships/{staff1_mem_id}",
            headers={
                **owner_headers,
                "If-Match": f'"{staff1_mem_ver}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"status": "suspended"},
        )
        assert res_susp.status_code == 200
        assert res_susp.json()["status"] == "suspended"
        assert res_susp.json()["version"] == staff1_mem_ver + 1
        staff1_mem_ver += 1

        # Staff 1 now immediately denied tenant operations -> 404 store_not_found
        res_s1_denied = await client.get("/api/v1/stores/current", headers=staff1_headers)
        assert res_s1_denied.status_code == 404
        assert res_s1_denied.json()["error"]["code"] == "store_not_found"

        # 13. Owner updates Staff 1: reactivates and adds cashier role
        res_reactivate = await client.patch(
            f"/api/v1/stores/current/memberships/{staff1_mem_id}",
            headers={
                **owner_headers,
                "If-Match": f'"{staff1_mem_ver}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"status": "active", "role_codes": ["inventory", "cashier"]},
        )
        assert res_reactivate.status_code == 200
        assert res_reactivate.json()["status"] == "active"
        assert set(res_reactivate.json()["roles"]) == {"inventory", "cashier"}

        # Staff 1 can now create bills!
        res_s1_bill_ok = await client.post(
            "/api/v1/bills",
            headers={**staff1_headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert res_s1_bill_ok.status_code == 201

        # 14. Second staff user request rejection flow
        staff2_token = "fake-token:staff2-uid:+919800000003"
        await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {staff2_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Shyam Rejected"},
        )
        res_req2 = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {staff2_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert res_req2.status_code == 201
        req2_id = res_req2.json()["id"]

        # Reject request
        res_rej = await client.post(
            f"/api/v1/stores/current/access-requests/{req2_id}/reject",
            headers={
                **owner_headers,
                "If-Match": '"1"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert res_rej.status_code == 200
        assert res_rej.json()["status"] == "rejected"

        # Staff 2 has no tenant access
        res_s2_store = await client.get(
            "/api/v1/stores/current",
            headers={"Authorization": f"Bearer {staff2_token}", "X-Store-ID": store_id},
        )
        assert res_s2_store.status_code == 404
