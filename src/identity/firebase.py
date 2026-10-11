import logging
import os
from dataclasses import dataclass
from typing import Any, Protocol

from src.shared.config import get_settings
from src.shared.errors import (
    IdentityProviderUnavailableException,
    InvalidAuthTokenException,
)

logger = logging.getLogger(__name__)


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
        try:
            self._ensure_firebase_initialized()
        except Exception as err:
            logger.error("Could not initialize Firebase Admin SDK: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None

        from firebase_admin import auth
        from firebase_admin.exceptions import FirebaseError

        settings = get_settings()
        check_revoked = (
            settings.ENVIRONMENT == "production"
            or bool(settings.FIREBASE_CREDENTIALS_PATH)
            or bool(os.environ.get("GOOGLE_APPLICATION_CREDENTIALS"))
        )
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
            raise InvalidAuthTokenException(
                message="Authentication token is invalid or expired"
            ) from None
        except auth.CertificateFetchError as err:
            logger.warning("CertificateFetchError verifying Firebase ID token: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None
        except FirebaseError as err:
            logger.warning("FirebaseError verifying token: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None
        except Exception as err:
            logger.error("Unexpected error verifying Firebase ID token: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None

        uid = decoded.get("uid")
        phone_number = decoded.get("phone_number")
        if not uid or not phone_number:
            raise InvalidAuthTokenException(
                message="Authentication token is missing required identity claims"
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
            raise InvalidAuthTokenException("Authentication token is invalid or expired")
        if token == "unavailable":
            raise IdentityProviderUnavailableException(
                "Identity provider is temporarily unavailable"
            )
        if token in self.preset_tokens:
            return self.preset_tokens[token]

        # Convenience format: fake-token:<uid>:<phone_number>
        if token.startswith("fake-token:"):
            parts = token.split(":")
            if len(parts) >= 3:
                uid = parts[1]
                phone = parts[2]
                if not phone:
                    raise InvalidAuthTokenException(
                        "Authentication token is missing required identity claims"
                    )
                return DecodedFirebaseToken(
                    uid=uid,
                    phone_number=phone,
                    claims={"uid": uid, "phone_number": phone},
                )

        raise InvalidAuthTokenException("Authentication token is invalid or expired")


_default_verifier: FirebaseTokenVerifier | None = None


def get_token_verifier() -> FirebaseTokenVerifier:
    global _default_verifier
    if _default_verifier is None:
        _default_verifier = AdminSdkTokenVerifier()
    return _default_verifier


def set_token_verifier(verifier: FirebaseTokenVerifier | None) -> None:
    global _default_verifier
    _default_verifier = verifier
