"""Where photo bytes live: a private Cloud Storage bucket, or a local folder."""

import hashlib
import hmac
import threading
import time
from collections.abc import Callable
from datetime import timedelta
from pathlib import Path
from typing import Any, Protocol
from urllib.parse import quote, urlencode

import google.auth
from google.api_core.exceptions import NotFound as BlobMissing
from google.auth.credentials import Signing
from google.auth.transport.requests import Request
from google.cloud import storage as gcs

from src.shared.config import get_settings
from src.shared.errors import Forbidden, Gone, NotFound

LINK_SECONDS = 600


class Storage(Protocol):
    """All methods block; call them in a thread."""

    def save(self, key: str, data: bytes) -> None: ...

    def read(self, key: str) -> bytes: ...

    def delete(self, key: str) -> None:
        """Deleting a missing key is fine."""
        ...

    def link(self, key: str) -> str:
        """A URL that works for ten minutes."""
        ...


class LocalStorage:
    def __init__(
        self,
        root: str | Path,
        *,
        base_url: str,
        signing_key: str,
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._root = Path(root).resolve()
        self._base_url = base_url.rstrip("/")
        self._key = signing_key.encode()
        self._clock = clock

    def save(self, key: str, data: bytes) -> None:
        path = self._path(key)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def read(self, key: str) -> bytes:
        try:
            return self._path(key).read_bytes()
        except (FileNotFoundError, IsADirectoryError, NotADirectoryError):
            raise _missing() from None

    def delete(self, key: str) -> None:
        self._path(key).unlink(missing_ok=True)

    def link(self, key: str) -> str:
        expires = int(self._clock()) + LINK_SECONDS
        query = urlencode({"expires": expires, "signature": self._sign(key, expires)})
        return f"{self._base_url}/api/files/raw/{quote(key)}?{query}"

    def check_link(self, key: str, expires: int, signature: str) -> None:
        if not hmac.compare_digest(signature.encode(), self._sign(key, expires).encode()):
            raise Forbidden("invalid_link", "This link is not valid")
        if self._clock() > expires:
            raise Gone("link_expired", "This link has expired")

    def _sign(self, key: str, expires: int) -> str:
        return hmac.new(self._key, f"{key}\n{expires}".encode(), hashlib.sha256).hexdigest()

    def _path(self, key: str) -> Path:
        if "\0" in key:
            raise _missing()
        path = (self._root / key).resolve()
        if path == self._root or not path.is_relative_to(self._root):
            raise _missing()
        return path


class GcsStorage:
    def __init__(self, bucket_name: str, client: Any = None, credentials: Any = None) -> None:
        project = None
        if credentials is None:
            credentials, project = google.auth.default(
                scopes=["https://www.googleapis.com/auth/cloud-platform"]
            )
        self._credentials = credentials
        client = client or gcs.Client(project=project, credentials=credentials)
        self._bucket = client.bucket(bucket_name)
        self._refreshing = threading.Lock()

    def save(self, key: str, data: bytes) -> None:
        self._bucket.blob(key).upload_from_string(data, content_type="image/jpeg")

    def read(self, key: str) -> bytes:
        try:
            return bytes(self._bucket.blob(key).download_as_bytes())
        except BlobMissing:
            raise _missing() from None

    def delete(self, key: str) -> None:
        try:
            self._bucket.blob(key).delete()
        except BlobMissing:
            pass

    def link(self, key: str) -> str:
        return str(
            self._bucket.blob(key).generate_signed_url(
                version="v4",
                expiration=timedelta(seconds=LINK_SECONDS),
                method="GET",
                **self._signer(),
            )
        )

    def _signer(self) -> dict[str, str]:
        """A key file signs by itself. A VM has no private key, so the IAM API signs for it."""
        if isinstance(self._credentials, Signing):
            return {}
        with self._refreshing:
            if not self._credentials.valid:
                self._credentials.refresh(Request())
        return {
            "service_account_email": self._credentials.service_account_email,
            "access_token": self._credentials.token,
        }


def _missing() -> NotFound:
    return NotFound("file_not_found", "File not found")


_storage: Storage | None = None


def get_storage() -> Storage:
    global _storage
    if _storage is None:
        settings = get_settings()
        if settings.FILES_BUCKET:
            _storage = GcsStorage(settings.FILES_BUCKET)
        else:
            _storage = LocalStorage(
                settings.FILES_LOCAL_DIR,
                base_url=settings.PUBLIC_BASE_URL,
                signing_key=settings.LINK_SIGNING_KEY,
            )
    return _storage


def set_storage(storage: Storage | None) -> None:
    global _storage
    _storage = storage
