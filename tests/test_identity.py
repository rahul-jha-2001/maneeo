import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app


@pytest.mark.asyncio
async def test_registration_and_login_flow() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Register owner
        reg_payload = {
            "phone_number": "+919876543210",
            "password": "Password12345!",
            "store_name": "Test Supermarket",
        }
        res = await client.post("/api/v1/auth/register", json=reg_payload)
        assert res.status_code == 201, res.text
        data = res.json()
        assert "access_token" in data
        assert "refresh_token" in data
        assert data["user"]["phone_number"] == "+919876543210"
        assert data["store"]["name"] == "Test Supermarket"
        store_id = data["store"]["id"]
        dev1_refresh = data["refresh_token"]

        # 2. Duplicate registration rejected
        dup_res = await client.post("/api/v1/auth/register", json=reg_payload)
        assert dup_res.status_code == 409
        assert dup_res.json()["error"]["code"] == "phone_already_registered"

        # 3. Login from device 2
        login_res = await client.post(
            "/api/v1/auth/login",
            json={"phone_number": "+919876543210", "password": "Password12345!"},
        )
        assert login_res.status_code == 200
        login_data = login_res.json()
        dev2_access = login_data["access_token"]
        assert login_data["store"]["id"] == store_id

        # 4. List sessions - both device 1 and device 2 should be active
        sessions_res = await client.get(
            "/api/v1/sessions",
            headers={"Authorization": f"Bearer {dev2_access}"},
        )
        assert sessions_res.status_code == 200
        sessions = sessions_res.json()
        assert len(sessions) == 2

        # 5. Device 2 logs out cleanly
        logout_res = await client.post(
            "/api/v1/auth/logout",
            headers={"Authorization": f"Bearer {dev2_access}"},
        )
        assert logout_res.status_code == 204

        # 6. Device 2 access token is now rejected
        failed_res = await client.get(
            "/api/v1/sessions",
            headers={"Authorization": f"Bearer {dev2_access}"},
        )
        assert failed_res.status_code == 401

        # 7. Device 1 refreshes token (rotation)
        refresh_res = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": dev1_refresh},
        )
        assert refresh_res.status_code == 200
        rotated_data = refresh_res.json()
        dev1_new_access = rotated_data["access_token"]

        # 8. Device 1 new access token works
        active_sessions = await client.get(
            "/api/v1/sessions",
            headers={"Authorization": f"Bearer {dev1_new_access}"},
        )
        assert active_sessions.status_code == 200

        # 9. Reusing old refresh token triggers replay detection & revokes all sessions
        replay_res = await client.post(
            "/api/v1/auth/refresh",
            json={"refresh_token": dev1_refresh},
        )
        assert replay_res.status_code == 401
        assert "revoked" in replay_res.json()["error"]["message"]

        # 10. Device 1 new session is now also revoked due to the replay attack
        revoked_check = await client.get(
            "/api/v1/sessions",
            headers={"Authorization": f"Bearer {dev1_new_access}"},
        )
        assert revoked_check.status_code == 401
