from typing import Any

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
async def test_fake_token_rejected_when_no_dependency_override(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import firebase_admin
    import google.auth
    from google.auth.credentials import AnonymousCredentials

    from src.identity import firebase as firebase_module

    # Provide a fake project ID and anonymous ADC so firebase_admin's Auth client
    # (which eagerly calls google.auth.default() even when check_revoked=False)
    # initializes without local credentials or a metadata server.
    with monkeypatch.context() as mp:
        mp.delenv("FIREBASE_CREDENTIALS_PATH", raising=False)
        mp.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
        mp.setenv("FIREBASE_PROJECT_ID", "demo-maneeo-test")
        mp.setattr(
            google.auth,
            "default",
            lambda *_args, **_kwargs: (
                AnonymousCredentials(),  # type: ignore[no-untyped-call]
                "demo-maneeo-test",
            ),
        )
        get_settings.cache_clear()

        prev_initialized = firebase_module._firebase_app_initialized
        prev_apps = dict(firebase_admin._apps)
        firebase_module._firebase_app_initialized = False
        firebase_admin._apps.clear()
        # Temporarily remove dependency override if installed
        override = app.dependency_overrides.pop(get_token_verifier, None)
        try:
            async with AsyncClient(
                transport=ASGITransport(app=app), base_url="http://test"
            ) as client:
                res = await client.get(
                    "/api/v1/auth/me",
                    headers={"Authorization": "Bearer fake-token:uid-1:+919876543210"},
                )
                assert res.status_code == 401
                assert res.json()["error"]["code"] == "invalid_auth_token"
        finally:
            if override is not None:
                app.dependency_overrides[get_token_verifier] = override
            for name, created_app in list(firebase_admin._apps.items()):
                if prev_apps.get(name) is not created_app:
                    firebase_admin.delete_app(created_app)
            firebase_admin._apps.clear()
            firebase_admin._apps.update(prev_apps)
            firebase_module._firebase_app_initialized = prev_initialized
    get_settings.cache_clear()


def _recording_firebase(monkeypatch: pytest.MonkeyPatch) -> dict[str, object]:
    """Stub Firebase verification; returns the keyword arguments it was given."""
    import firebase_admin.auth

    called_kwargs: dict[str, object] = {}

    def mock_verify(_token: str, **kwargs: object) -> dict[str, object]:
        called_kwargs.update(kwargs)
        return {"uid": "uid-1", "phone_number": "+919876543210"}

    monkeypatch.setattr(firebase_admin.auth, "verify_id_token", mock_verify)
    return called_kwargs


def _use_environment(monkeypatch: pytest.MonkeyPatch, setup: str) -> None:
    monkeypatch.delenv("FIREBASE_CREDENTIALS_PATH", raising=False)
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    if setup == "production":
        monkeypatch.setenv("ENVIRONMENT", "production")
        monkeypatch.setenv("FIREBASE_PROJECT_ID", "prod-proj")
        monkeypatch.setenv(
            "DATABASE_URL", "postgresql+psycopg://user:pass@prod-host:5432/retail_db"
        )
        monkeypatch.setenv("CORS_ORIGINS", '["https://example.com"]')
    else:
        monkeypatch.setenv("ENVIRONMENT", "development")
        if setup == "adc":
            monkeypatch.setenv("GOOGLE_APPLICATION_CREDENTIALS", "/etc/adc/credentials.json")
        elif setup == "credentials_path":
            monkeypatch.setenv("FIREBASE_CREDENTIALS_PATH", "/tmp/service-account.json")
    get_settings.cache_clear()


@pytest.mark.parametrize("setup", ["production", "adc", "credentials_path", "bare_development"])
def test_plain_check_never_asks_firebase_about_revocation(
    monkeypatch: pytest.MonkeyPatch, setup: str
) -> None:
    _use_environment(monkeypatch, setup)
    called_kwargs = _recording_firebase(monkeypatch)
    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True

    assert verifier.verify_token("test-token").uid == "uid-1"
    assert called_kwargs.get("check_revoked") is False
    get_settings.cache_clear()


@pytest.mark.parametrize(
    ("setup", "expected"),
    [
        ("production", True),
        ("adc", True),
        ("credentials_path", True),
        # Without credentials the revocation lookup cannot be made at all.
        ("bare_development", False),
    ],
)
def test_revocation_check_runs_where_credentials_allow(
    monkeypatch: pytest.MonkeyPatch, setup: str, expected: bool
) -> None:
    _use_environment(monkeypatch, setup)
    called_kwargs = _recording_firebase(monkeypatch)
    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True

    assert verifier.verify_token("test-token", check_revoked=True).uid == "uid-1"
    assert called_kwargs.get("check_revoked") is expected
    get_settings.cache_clear()


def _routes_depending_on(dependency: object) -> set[str]:
    from fastapi.dependencies.models import Dependant
    from fastapi.routing import APIRoute

    def uses(dependant: Dependant) -> bool:
        return any(d.call is dependency or uses(d) for d in dependant.dependencies)

    def api_routes(routes: list[Any]) -> list[APIRoute]:
        found: list[APIRoute] = []
        for route in routes:
            if isinstance(route, APIRoute):
                found.append(route)
            elif (nested := getattr(route, "original_router", None)) is not None:
                # Included routers stay nested; their routes carry the full path.
                found.extend(api_routes(nested.routes))
        return found

    return {
        f"{method} {route.path}"
        for route in api_routes(app.routes)
        if uses(route.dependant)
        for method in route.methods or ()
    }


def test_only_sign_in_and_account_actions_ask_firebase_about_revocation() -> None:
    from src.identity.dependencies import get_revocation_checked_firebase_token

    assert _routes_depending_on(get_revocation_checked_firebase_token) == {
        "POST /api/v1/auth/bootstrap",
        "DELETE /api/v1/auth/me",
        "POST /api/v1/stores/current/access-requests/{request_id}/approve",
        "POST /api/v1/stores/current/access-requests/{request_id}/reject",
        "PATCH /api/v1/stores/current/memberships/{membership_id}",
    }
