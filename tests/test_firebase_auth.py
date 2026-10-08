import pytest
from httpx import ASGITransport, AsyncClient

from src.identity.firebase import (
    AdminSdkTokenVerifier,
    DecodedFirebaseToken,
    FakeFirebaseTokenVerifier,
    get_token_verifier,
)
from src.main import app
from src.shared.config import get_settings
from src.shared.errors import (
    IdentityProviderUnavailableException,
    InvalidAuthTokenException,
)


def test_fake_firebase_token_verifier_valid_token() -> None:
    verifier = FakeFirebaseTokenVerifier()
    decoded = verifier.verify_token("fake-token:my-uid:+919876543210")
    assert isinstance(decoded, DecodedFirebaseToken)
    assert decoded.uid == "my-uid"
    assert decoded.phone_number == "+919876543210"


def test_fake_firebase_token_verifier_invalid_token() -> None:
    verifier = FakeFirebaseTokenVerifier()
    with pytest.raises(InvalidAuthTokenException) as exc_info:
        verifier.verify_token("invalid-token-string")
    assert exc_info.value.code == "invalid_auth_token"


def test_fake_firebase_token_verifier_empty_token() -> None:
    verifier = FakeFirebaseTokenVerifier()
    with pytest.raises(InvalidAuthTokenException):
        verifier.verify_token("")


def test_default_verifier_is_admin_sdk(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("ENVIRONMENT", "development")
    get_settings.cache_clear()
    assert isinstance(get_token_verifier(), AdminSdkTokenVerifier)


def test_certificate_fetch_failure_is_sanitized_as_503(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import firebase_admin.auth

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True
    monkeypatch.setattr(
        firebase_admin.auth,
        "verify_id_token",
        lambda *_args, **_kwargs: (_ for _ in ()).throw(
            firebase_admin.auth.CertificateFetchError("private diagnostic", RuntimeError())
        ),
    )
    with pytest.raises(IdentityProviderUnavailableException) as exc:
        verifier.verify_token("opaque-token")
    assert exc.value.message == "Identity provider is temporarily unavailable"
    assert "private diagnostic" not in exc.value.message


@pytest.mark.asyncio
async def test_fake_token_rejected_when_no_dependency_override() -> None:
    # Temporarily remove dependency override if installed
    override = app.dependency_overrides.pop(get_token_verifier, None)
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.get(
                "/api/v1/auth/me",
                headers={"Authorization": "Bearer fake-token:uid-1:+919876543210"},
            )
            assert res.status_code == 401
            assert res.json()["error"]["code"] == "invalid_auth_token"
    finally:
        if override is not None:
            app.dependency_overrides[get_token_verifier] = override
