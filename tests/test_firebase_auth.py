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


def test_revoked_id_token_raises_invalid_auth_token(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import firebase_admin.auth

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True
    monkeypatch.setattr(
        firebase_admin.auth,
        "verify_id_token",
        lambda *_args, **_kwargs: (_ for _ in ()).throw(
            firebase_admin.auth.RevokedIdTokenError("Token has been revoked")
        ),
    )
    with pytest.raises(InvalidAuthTokenException) as exc:
        verifier.verify_token("revoked-token")
    assert exc.value.code == "invalid_auth_token"


def test_user_disabled_error_raises_invalid_auth_token(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import firebase_admin.auth

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True
    monkeypatch.setattr(
        firebase_admin.auth,
        "verify_id_token",
        lambda *_args, **_kwargs: (_ for _ in ()).throw(
            firebase_admin.auth.UserDisabledError("User account is disabled")
        ),
    )
    with pytest.raises(InvalidAuthTokenException) as exc:
        verifier.verify_token("disabled-user-token")
    assert exc.value.code == "invalid_auth_token"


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


def test_firebase_initialization_failure_is_sanitized_as_503(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    verifier = AdminSdkTokenVerifier()
    monkeypatch.setattr(
        verifier,
        "_ensure_firebase_initialized",
        lambda: (_ for _ in ()).throw(RuntimeError("private credential path")),
    )

    with pytest.raises(IdentityProviderUnavailableException) as exc:
        verifier.verify_token("opaque-token")

    assert exc.value.code == "identity_provider_unavailable"
    assert exc.value.status_code == 503
    assert exc.value.message == "Identity provider is temporarily unavailable"
    assert "private credential path" not in exc.value.message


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


def test_check_revoked_is_true_in_production(monkeypatch: pytest.MonkeyPatch) -> None:
    import firebase_admin.auth

    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setenv("FIREBASE_PROJECT_ID", "prod-proj")
    monkeypatch.setenv("DATABASE_URL", "postgresql+psycopg://user:pass@prod-host:5432/retail_db")
    monkeypatch.setenv("CORS_ORIGINS", '["https://example.com"]')
    monkeypatch.delenv("FIREBASE_CREDENTIALS_PATH", raising=False)
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    get_settings.cache_clear()

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True

    called_kwargs: dict[str, object] = {}

    def mock_verify(_token: str, **kwargs: object) -> dict[str, object]:
        called_kwargs.update(kwargs)
        return {"uid": "uid-prod", "phone_number": "+919876543210"}

    monkeypatch.setattr(firebase_admin.auth, "verify_id_token", mock_verify)

    decoded = verifier.verify_token("test-token")
    assert decoded.uid == "uid-prod"
    assert called_kwargs.get("check_revoked") is True
    get_settings.cache_clear()


def test_check_revoked_is_true_with_adc(monkeypatch: pytest.MonkeyPatch) -> None:
    import firebase_admin.auth

    monkeypatch.setenv("ENVIRONMENT", "development")
    monkeypatch.setenv("GOOGLE_APPLICATION_CREDENTIALS", "/etc/adc/credentials.json")
    monkeypatch.delenv("FIREBASE_CREDENTIALS_PATH", raising=False)
    get_settings.cache_clear()

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True

    called_kwargs: dict[str, object] = {}

    def mock_verify(_token: str, **kwargs: object) -> dict[str, object]:
        called_kwargs.update(kwargs)
        return {"uid": "uid-adc", "phone_number": "+919876543210"}

    monkeypatch.setattr(firebase_admin.auth, "verify_id_token", mock_verify)

    decoded = verifier.verify_token("test-token")
    assert decoded.uid == "uid-adc"
    assert called_kwargs.get("check_revoked") is True
    get_settings.cache_clear()


def test_check_revoked_is_true_with_credentials_path(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import firebase_admin.auth

    monkeypatch.setenv("ENVIRONMENT", "development")
    monkeypatch.setenv("FIREBASE_CREDENTIALS_PATH", "/tmp/service-account.json")
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    get_settings.cache_clear()

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True

    called_kwargs: dict[str, object] = {}

    def mock_verify(_token: str, **kwargs: object) -> dict[str, object]:
        called_kwargs.update(kwargs)
        return {"uid": "uid-path", "phone_number": "+919876543210"}

    monkeypatch.setattr(firebase_admin.auth, "verify_id_token", mock_verify)

    decoded = verifier.verify_token("test-token")
    assert decoded.uid == "uid-path"
    assert called_kwargs.get("check_revoked") is True
    get_settings.cache_clear()


def test_check_revoked_is_false_in_development_without_credentials(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import firebase_admin.auth

    monkeypatch.setenv("ENVIRONMENT", "development")
    monkeypatch.delenv("FIREBASE_CREDENTIALS_PATH", raising=False)
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    get_settings.cache_clear()

    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True

    called_kwargs: dict[str, object] = {}

    def mock_verify(_token: str, **kwargs: object) -> dict[str, object]:
        called_kwargs.update(kwargs)
        return {"uid": "uid-dev", "phone_number": "+919876543210"}

    monkeypatch.setattr(firebase_admin.auth, "verify_id_token", mock_verify)

    decoded = verifier.verify_token("test-token")
    assert decoded.uid == "uid-dev"
    assert called_kwargs.get("check_revoked") is False
    get_settings.cache_clear()
