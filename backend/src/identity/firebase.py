import logging
import os
from dataclasses import dataclass
from typing import Any, Protocol

from opentelemetry import trace

from src.shared.config import get_settings
from src.shared.errors import (
    IdentityProviderUnavailableException,
    InvalidAuthTokenException,
)
from src.shared.observability.tracing import traced

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class DecodedFirebaseToken:
    uid: str
    phone_number: str
    claims: dict[str, Any]


class FirebaseTokenVerifier(Protocol):
    def verify_token(self, token: str, *, check_revoked: bool = False) -> DecodedFirebaseToken:
        """Check the token's signature, expiry and audience.

        With `check_revoked`, also ask Firebase whether the account was disabled
        or its sessions revoked since the token was issued. That is a network
        call, so it is reserved for sign-in and sensitive account actions.
        """
        ...


class FirebaseUserAdmin(Protocol):
    """Administrative operations on Firebase accounts.

    Deleting the Firebase account is part of erasing a user, because the
    Firebase record holds the phone number used to sign in.
    """

    def delete_user(self, uid: str) -> bool:
        """Delete the Firebase account for `uid`.

        Returns False when the account was already gone, so account deletion
        stays idempotent. Raises IdentityProviderUnavailableException when
        Firebase cannot be reached.
        """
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
    """Verifies Firebase ID tokens with the Admin SDK.

    A plain check is local: the signature is checked against Google's public
    keys, which the SDK fetches once and keeps for hours. Only `check_revoked`
    calls Firebase, and only where credentials allow it (production, or a
    service account in development).
    """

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

    @traced("auth.verify_token")
    def verify_token(self, token: str, *, check_revoked: bool = False) -> DecodedFirebaseToken:
        check_revoked = check_revoked and self._revocation_available()
        trace.get_current_span().set_attribute("auth.check_revoked", check_revoked)
        try:
            self._ensure_firebase_initialized()
        except Exception as err:
            logger.error("Could not initialize Firebase Admin SDK: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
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


class AdminSdkUserAdmin:
    """Firebase Admin SDK implementation of FirebaseUserAdmin."""

    def delete_user(self, uid: str) -> bool:
        try:
            ensure_firebase_app()
        except Exception as err:
            logger.error("Could not initialize Firebase Admin SDK: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None

        from firebase_admin import auth
        from firebase_admin.exceptions import FirebaseError

        try:
            auth.delete_user(uid)
        except auth.UserNotFoundError:
            # Already gone: deletion is idempotent.
            return False
        except FirebaseError as err:
            logger.error("Could not delete Firebase account: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None
        return True


class FakeFirebaseTokenVerifier:
    """Mock verifier for deterministic testing without external network calls."""

    def __init__(self) -> None:
        self.preset_tokens: dict[str, DecodedFirebaseToken] = {}

    def register_token(self, token: str, decoded: DecodedFirebaseToken) -> None:
        self.preset_tokens[token] = decoded

    def verify_token(self, token: str, *, check_revoked: bool = False) -> DecodedFirebaseToken:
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


class FakeFirebaseUserAdmin:
    """In-memory FirebaseUserAdmin for tests."""

    def __init__(self) -> None:
        self.deleted_uids: list[str] = []
        self.unavailable_attempts = 0

    def delete_user(self, uid: str) -> bool:
        if self.unavailable_attempts > 0:
            self.unavailable_attempts -= 1
            raise IdentityProviderUnavailableException(
                "Identity provider is temporarily unavailable"
            )
        if uid in self.deleted_uids:
            return False
        self.deleted_uids.append(uid)
        return True


_default_user_admin: FirebaseUserAdmin | None = None


def get_user_admin() -> FirebaseUserAdmin:
    global _default_user_admin
    if _default_user_admin is None:
        _default_user_admin = AdminSdkUserAdmin()
    return _default_user_admin


def set_user_admin(user_admin: FirebaseUserAdmin | None) -> None:
    global _default_user_admin
    _default_user_admin = user_admin
