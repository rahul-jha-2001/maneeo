import os
import uuid

import httpx
import pytest
from httpx import ASGITransport, AsyncClient

from src.identity.firebase import AdminSdkTokenVerifier, get_token_verifier
from src.main import app

emulator_host = os.environ.get("FIREBASE_AUTH_EMULATOR_HOST")


@pytest.mark.skipif(not emulator_host, reason="FIREBASE_AUTH_EMULATOR_HOST not set")
@pytest.mark.asyncio
async def test_firebase_emulator_live_token_flow() -> None:
    # Remove fake verifier override to verify against real Admin SDK connected to emulator
    app.dependency_overrides.pop(get_token_verifier, None)

    assert emulator_host is not None
    # Verify emulator is reachable
    try:
        async with httpx.AsyncClient() as check_client:
            await check_client.get(f"http://{emulator_host}/")
    except Exception:
        pytest.skip(f"Firebase Auth emulator at {emulator_host} is not reachable")

    phone = f"+9198{uuid.uuid4().int % 100000000:08d}"
    async with httpx.AsyncClient() as auth_client:
        signup_res = await auth_client.post(
            f"http://{emulator_host}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key",
            json={"returnSecureToken": True},
        )
        assert signup_res.status_code == 200, signup_res.text
        auth_data = signup_res.json()
        id_token = auth_data["idToken"]
        local_id = auth_data["localId"]

        # Attach phone number to user
        update_res = await auth_client.post(
            f"http://{emulator_host}/identitytoolkit.googleapis.com/v1/accounts:update?key=fake-api-key",
            json={
                "idToken": id_token,
                "phoneNumber": phone,
                "returnSecureToken": True,
            },
        )
        if update_res.status_code == 200:
            id_token = update_res.json().get("idToken", id_token)

    verifier = get_token_verifier()
    assert isinstance(verifier, AdminSdkTokenVerifier)

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap account
        boot_res = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": f"Bearer {id_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"store_name": "Emulator Smoke Store"},
        )
        assert boot_res.status_code == 200, boot_res.text
        assert boot_res.json()["is_new_user"] is True

        # Verify /me endpoint
        me_res = await client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {id_token}"},
        )
        assert me_res.status_code == 200, me_res.text
        assert me_res.json()["user"]["firebase_uid"] == local_id
