import logging
import os
from dataclasses import dataclass
from typing import Any, Protocol

from src.shared.config import get_settings
from src.shared.errors import ServiceUnavailable, Unauthorized

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class DecodedFirebaseToken:
    uid: str
    phone_number: str
    claims: dict[str, Any]


class FirebaseTokenVerifier(Protocol):
    def verify_token(self, token: str, *, check_revoked: bool = False) -> DecodedFirebaseToken:
        """Verify a Firebase ID token and return its decoded identity claims."""
        ...


_firebase_app_initialized = False


def ensure_firebase_app() -> None:
    """Initialise the Firebase Admin SDK once per process."""
    global _firebase_app_initialized
    if _firebase_app_initialized:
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
    _firebase_app_initialized = True


class AdminSdkTokenVerifier:
    """Verifies Firebase ID tokens with the Admin SDK."""

    def __init__(self) -> None:
        self._initialized = False

    def _ensure_firebase_initialized(self) -> None:
        if self._initialized:
            return
        ensure_firebase_app()
        self._initialized = True

    @staticmethod
    def _revocation_available() -> bool:
        settings = get_settings()
        return (
            settings.ENVIRONMENT == "production"
            or bool(settings.FIREBASE_CREDENTIALS_PATH)
            or bool(os.environ.get("GOOGLE_APPLICATION_CREDENTIALS"))
        )

    def verify_token(self, token: str, *, check_revoked: bool = False) -> DecodedFirebaseToken:
        check_revoked = check_revoked and self._revocation_available()
        try:
            self._ensure_firebase_initialized()
        except Exception as err:
            logger.error("Could not initialize Firebase Admin SDK: %s", type(err))
            raise ServiceUnavailable(
                "identity_provider_unavailable",
                "Identity provider is temporarily unavailable",
            ) from None

        from firebase_admin import auth
        from firebase_admin.exceptions import FirebaseError

        try:
            decoded = auth.verify_id_token(token, check_revoked=check_revoked)
        except (
            auth.InvalidIdTokenError,
            auth.ExpiredIdTokenError,
            auth.RevokedIdTokenError,
            auth.UserDisabledError,
            ValueError,
        ) as err:
            logger.info("Firebase ID token verification failed: %s", type(err))
            raise Unauthorized(
                "invalid_auth_token",
                "Authentication token is invalid or expired",
            ) from None
        except auth.CertificateFetchError as err:
            logger.warning("CertificateFetchError verifying Firebase ID token: %s", type(err))
            raise ServiceUnavailable(
                "identity_provider_unavailable",
                "Identity provider is temporarily unavailable",
            ) from None
        except FirebaseError as err:
            logger.warning("FirebaseError verifying token: %s", type(err))
            raise ServiceUnavailable(
                "identity_provider_unavailable",
                "Identity provider is temporarily unavailable",
            ) from None
        except Exception as err:
            logger.error("Unexpected error verifying Firebase ID token: %s", type(err))
            raise ServiceUnavailable(
                "identity_provider_unavailable",
                "Identity provider is temporarily unavailable",
            ) from None

        uid = decoded.get("uid")
        phone_number = decoded.get("phone_number")
        if not uid or not phone_number:
            raise Unauthorized(
                "invalid_auth_token",
                "Authentication token is missing required identity claims",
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

    def verify_token(self, token: str, *, check_revoked: bool = False) -> DecodedFirebaseToken:
        if token in {"expired", "revoked", "invalid"}:
            raise Unauthorized(
                "invalid_auth_token",
                "Authentication token is invalid or expired",
            )
        if token == "unavailable":
            raise ServiceUnavailable(
                "identity_provider_unavailable",
                "Identity provider is temporarily unavailable",
            )
        if token in self.preset_tokens:
            return self.preset_tokens[token]

        if token.startswith("fake-token:"):
            parts = token.split(":")
            if len(parts) >= 3:
                uid = parts[1]
                phone = parts[2]
                if not phone:
                    raise Unauthorized(
                        "invalid_auth_token",
                        "Authentication token is missing required identity claims",
                    )
                return DecodedFirebaseToken(
                    uid=uid,
                    phone_number=phone,
                    claims={"uid": uid, "phone_number": phone},
                )

        raise Unauthorized(
            "invalid_auth_token",
            "Authentication token is invalid or expired",
        )


_default_verifier: FirebaseTokenVerifier | None = None


def get_token_verifier() -> FirebaseTokenVerifier:
    global _default_verifier
    if _default_verifier is None:
        _default_verifier = (
            FakeFirebaseTokenVerifier() if get_settings().DEV_LOGIN else AdminSdkTokenVerifier()
        )
    return _default_verifier


def set_token_verifier(verifier: FirebaseTokenVerifier | None) -> None:
    global _default_verifier
    _default_verifier = verifier
