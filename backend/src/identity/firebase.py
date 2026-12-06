import hashlib
import logging
import os
import threading
import time
from collections import OrderedDict
from collections.abc import Callable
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
    def verify_token(self, token: str) -> DecodedFirebaseToken: ...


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


class VerifiedTokenCache:
    """Remembers recently verified ID tokens so each request does not call Google.

    With revocation checks on, verifying a token is a network call to Firebase. A
    token verified less than `ttl_seconds` ago is accepted again without one, so a
    revoked token keeps working for at most that long. Entries never outlive the
    token's own expiry. Only successes are cached; tokens are kept as hashes.
    """

    def __init__(
        self,
        ttl_seconds: float,
        max_entries: int = 10_000,
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._ttl = ttl_seconds
        self._max_entries = max_entries
        self._clock = clock
        # Request handlers run this in a thread pool, so access is locked.
        self._lock = threading.Lock()
        self._entries: OrderedDict[bytes, tuple[float, DecodedFirebaseToken]] = OrderedDict()

    @staticmethod
    def _key(token: str) -> bytes:
        return hashlib.sha256(token.encode()).digest()

    def get(self, token: str) -> DecodedFirebaseToken | None:
        if self._ttl <= 0:
            return None
        key = self._key(token)
        with self._lock:
            entry = self._entries.get(key)
            if entry is None:
                return None
            expires_at, decoded = entry
            if self._clock() >= expires_at:
                del self._entries[key]
                return None
            self._entries.move_to_end(key)
            return decoded

    def put(self, token: str, decoded: DecodedFirebaseToken) -> None:
        if self._ttl <= 0:
            return
        now = self._clock()
        expires_at = now + self._ttl
        token_exp = decoded.claims.get("exp")
        if isinstance(token_exp, int | float):
            expires_at = min(expires_at, float(token_exp))
        if expires_at <= now:
            return
        with self._lock:
            self._entries[self._key(token)] = (expires_at, decoded)
            self._entries.move_to_end(self._key(token))
            while len(self._entries) > self._max_entries:
                self._entries.popitem(last=False)

    def forget_uid(self, uid: str) -> None:
        """Drop every cached token of `uid`, so its next request is verified again."""
        with self._lock:
            for key in [k for k, (_, d) in self._entries.items() if d.uid == uid]:
                del self._entries[key]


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
    def __init__(self, cache: VerifiedTokenCache | None = None) -> None:
        self._initialized = False
        self.cache = cache or VerifiedTokenCache(get_settings().FIREBASE_TOKEN_CACHE_SECONDS)

    def _ensure_firebase_initialized(self) -> None:
        if self._initialized:
            return
        ensure_firebase_app()
        self._initialized = True

    @traced("auth.verify_token")
    def verify_token(self, token: str) -> DecodedFirebaseToken:
        cached = self.cache.get(token)
        trace.get_current_span().set_attribute("auth.token_cache.hit", cached is not None)
        if cached is not None:
            return cached
        decoded = self._verify_with_firebase(token)
        self.cache.put(token, decoded)
        return decoded

    @traced("firebase.verify_id_token")
    def _verify_with_firebase(self, token: str) -> DecodedFirebaseToken:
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
            forget_cached_tokens(uid)
            return False
        except FirebaseError as err:
            logger.error("Could not delete Firebase account: %s", type(err))
            raise IdentityProviderUnavailableException(
                message="Identity provider is temporarily unavailable"
            ) from None
        forget_cached_tokens(uid)
        return True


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


def forget_cached_tokens(uid: str) -> None:
    """Stop accepting cached tokens of a deleted account."""
    if isinstance(_default_verifier, AdminSdkTokenVerifier):
        _default_verifier.cache.forget_uid(uid)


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
