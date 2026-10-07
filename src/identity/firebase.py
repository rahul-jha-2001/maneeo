from dataclasses import dataclass
from typing import Any, Protocol

from src.shared.config import get_settings
from src.shared.errors import (
    IdentityProviderUnavailableException,
    InvalidAuthTokenException,
)


@dataclass(frozen=True)
class DecodedFirebaseToken:
    uid: str
    phone_number: str
    claims: dict[str, Any]


class FirebaseTokenVerifier(Protocol):
    def verify_token(self, token: str) -> DecodedFirebaseToken: ...


class AdminSdkTokenVerifier:
    def __init__(self) -> None:
        self._initialized = False

    def _ensure_firebase_initialized(self) -> None:
        if self._initialized:
            return
        import firebase_admin
        from firebase_admin import credentials

        if not firebase_admin._apps:
            settings = get_settings()
            options: dict[str, Any] = {}
            if settings.FIREBASE_PROJECT_ID:
                options["projectId"] = settings.FIREBASE_PROJECT_ID

            if settings.FIREBASE_CREDENTIALS_PATH:
                cred = credentials.Certificate(settings.FIREBASE_CREDENTIALS_PATH)
                firebase_admin.initialize_app(cred, options=options)
            else:
                firebase_admin.initialize_app(options=options)
        self._initialized = True

    def verify_token(self, token: str) -> DecodedFirebaseToken:
        self._ensure_firebase_initialized()
        from firebase_admin import auth
        from firebase_admin.exceptions import FirebaseError

        try:
            decoded = auth.verify_id_token(token, check_revoked=True)
        except (
            auth.InvalidIdTokenError,
            auth.ExpiredIdTokenError,
            auth.RevokedIdTokenError,
            auth.CertificateFetchError,
            ValueError,
        ) as err:
            raise InvalidAuthTokenException(
                message=f"Firebase ID token verification failed: {err}"
            ) from None
        except FirebaseError as err:
            raise IdentityProviderUnavailableException(
                message=f"Firebase identity service error: {err}"
            ) from None
        except Exception as err:
            raise IdentityProviderUnavailableException(
                message=f"Unexpected error communicating with identity provider: {err}"
            ) from None

        uid = decoded.get("uid")
        phone_number = decoded.get("phone_number")
        if not uid or not phone_number:
            raise InvalidAuthTokenException(
                message="Verified token must contain non-empty uid and phone_number claims"
            )

        return DecodedFirebaseToken(
            uid=str(uid),
            phone_number=str(phone_number),
            claims=decoded,
        )


class FakeFirebaseTokenVerifier:
    """Mock verifier for deterministic testing without external network calls."""

    def __init__(self) -> None:
        self.preset_tokens: dict[str, DecodedFirebaseToken] = {}

    def register_token(self, token: str, decoded: DecodedFirebaseToken) -> None:
        self.preset_tokens[token] = decoded

    def verify_token(self, token: str) -> DecodedFirebaseToken:
        if token == "expired" or token == "revoked" or token == "invalid":
            raise InvalidAuthTokenException("Token is invalid or expired")
        if token == "unavailable":
            raise IdentityProviderUnavailableException("Identity provider is unavailable")
        if token in self.preset_tokens:
            return self.preset_tokens[token]

        # Convenience format: fake-token:<uid>:<phone_number>
        if token.startswith("fake-token:"):
            parts = token.split(":")
            if len(parts) >= 3:
                uid = parts[1]
                phone = parts[2]
                if not phone:
                    raise InvalidAuthTokenException("Missing phone claim")
                return DecodedFirebaseToken(
                    uid=uid,
                    phone_number=phone,
                    claims={"uid": uid, "phone_number": phone},
                )

        raise InvalidAuthTokenException("Unknown fake token")


_global_verifier: FirebaseTokenVerifier | None = None


def get_token_verifier() -> FirebaseTokenVerifier:
    global _global_verifier
    if _global_verifier is None:
        settings = get_settings()
        if settings.ENVIRONMENT in ("test", "development"):
            _global_verifier = FakeFirebaseTokenVerifier()
        else:
            _global_verifier = AdminSdkTokenVerifier()
    return _global_verifier


def set_token_verifier(verifier: FirebaseTokenVerifier | None) -> None:
    global _global_verifier
    _global_verifier = verifier
