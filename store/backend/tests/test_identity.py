import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import update

from src.identity.models import User
from src.main import app
from src.shared.database import async_session_factory


@pytest.mark.asyncio
async def test_identity_and_bootstrap_flow() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Missing Authorization header
        res_no_auth = await client.get("/api/v1/auth/me")
        assert res_no_auth.status_code == 401
        assert res_no_auth.json()["error"]["code"] == "authentication_required"

        # 2. Invalid Scheme
        res_bad_scheme = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": "Basic dXNlcjpwYXNz"},
        )
        assert res_bad_scheme.status_code == 401
        assert res_bad_scheme.json()["error"]["code"] == "authentication_required"

        # 3. Invalid Token Format
        res_bad_token = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": "Bearer not-a-valid-token"},
        )
        assert res_bad_token.status_code == 401
        assert res_bad_token.json()["error"]["code"] == "invalid_auth_token"

        token1 = "fake-token:fb-uid-1:+919876543210"

        # 4. User not yet bootstrapped
        res_not_found = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token1}"},
        )
        assert res_not_found.status_code == 401
        assert res_not_found.json()["error"]["code"] == "invalid_auth_token"

        # 5. Bootstrap missing Idempotency-Key
        res_no_key = await client.post(
            "/api/v1/auth/bootstrap",
            headers={"Authorization": f"Bearer {token1}"},
            json={"display_name": "Owner One"},
        )
        assert res_no_key.status_code == 400
        assert res_no_key.json()["error"]["code"] == "idempotency_key_required"

        # 6. Bootstrap invalid Idempotency-Key (not uuid)
        res_invalid_key = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {token1}",
                "Idempotency-Key": "invalid-uuid",
            },
            json={"display_name": "Owner One"},
        )
        assert res_invalid_key.status_code == 400
        assert res_invalid_key.json()["error"]["code"] == "invalid_idempotency_key"

        # 6b. Bootstrap new user without display_name -> returns 422 display_name_required
        res_no_name = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {token1}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={},
        )
        assert res_no_name.status_code == 422
        assert res_no_name.json()["error"]["code"] == "display_name_required"

        # 7. Valid Bootstrap
        key1 = str(uuid.uuid4())
        res_bootstrap = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {token1}",
                "Idempotency-Key": key1,
            },
            json={"display_name": "Owner One"},
        )
        assert res_bootstrap.status_code == 200
        boot_data = res_bootstrap.json()
        assert boot_data["user"]["display_name"] == "Owner One"
        assert boot_data["user"]["phone_number"] == "+919876543210"
        assert boot_data["is_new_user"] is True
        assert boot_data["stores"] == []
        assert boot_data["pending_access_requests"] == []

        # 8. Replay identical bootstrap request -> Returns identical response
        res_replay = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {token1}",
                "Idempotency-Key": key1,
            },
            json={"display_name": "Owner One"},
        )
        assert res_replay.status_code == 200
        assert res_replay.json() == boot_data

        # 9. Idempotency Conflict (different payload with same key)
        res_conflict = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {token1}",
                "Idempotency-Key": key1,
            },
            json={"display_name": "Different Name"},
        )
        assert res_conflict.status_code == 409
        assert res_conflict.json()["error"]["code"] == "idempotency_conflict"

        # 10. Create store via POST /api/v1/stores
        store_key = str(uuid.uuid4())
        res_create_store = await client.post(
            "/api/v1/stores",
            headers={
                "Authorization": f"Bearer {token1}",
                "Idempotency-Key": store_key,
            },
            json={"name": "My Super Store", "store_type": "kirana_grocery"},
        )
        assert res_create_store.status_code == 201
        store_data = res_create_store.json()
        assert store_data["name"] == "My Super Store"
        assert store_data["currency_code"] == "INR"
        assert len(store_data["join_code"]) == 6
        store_id = store_data["id"]

        # 11. GET /api/v1/auth/me works now
        res_me = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token1}"},
        )
        assert res_me.status_code == 200
        me_data = res_me.json()
        assert me_data["user"]["phone_number"] == "+919876543210"
        assert me_data["user"]["display_name"] == "Owner One"
        assert len(me_data["stores"]) == 1
        assert me_data["stores"][0]["store_id"] == store_id
        assert me_data["stores"][0]["is_owner"] is True
        assert "store.users.manage" in me_data["stores"][0]["permissions"]

        # 12. Synchronize phone number update
        token1_updated_phone = "fake-token:fb-uid-1:+919876543299"
        res_phone_sync = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token1_updated_phone}"},
        )
        assert res_phone_sync.status_code == 200
        assert res_phone_sync.json()["user"]["phone_number"] == "+919876543299"

        # 13. Phone number collision with another user
        token2 = "fake-token:fb-uid-2:+919111111111"
        res_boot2 = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {token2}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Second User"},
        )
        assert res_boot2.status_code == 200

        # Now token1 tries to sync to token2's phone
        token1_colliding_phone = "fake-token:fb-uid-1:+919111111111"
        res_phone_collision = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token1_colliding_phone}"},
        )
        assert res_phone_collision.status_code == 409
        assert res_phone_collision.json()["error"]["code"] == "phone_number_conflict"

        # 14. Disabled user (403 user_disabled)
        async with async_session_factory() as session:
            await session.execute(
                update(User).where(User.firebase_uid == "fb-uid-2").values(is_active=False)
            )
            await session.commit()

        res_disabled = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token2}"},
        )
        assert res_disabled.status_code == 403
        assert res_disabled.json()["error"]["code"] == "user_disabled"
