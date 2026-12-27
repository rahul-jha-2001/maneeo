"""Cloud Storage with fakes: nothing here contacts Google."""

from datetime import timedelta
from typing import Any
from urllib.parse import parse_qs, urlsplit

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from google.api_core.exceptions import NotFound as BlobMissing
from google.auth import compute_engine
from google.auth.credentials import AnonymousCredentials
from google.cloud import storage as gcs
from google.oauth2 import service_account

from src.files import storage as storage_module
from src.files.storage import GcsStorage, LocalStorage, get_storage, set_storage
from src.shared.config import get_settings


class FakeBlob:
    def __init__(self, bucket: "FakeBucket", key: str) -> None:
        self.bucket, self.key = bucket, key

    def upload_from_string(self, data: bytes, content_type: str) -> None:
        self.bucket.objects[self.key] = (data, content_type)

    def download_as_bytes(self) -> bytes:
        return self.bucket.objects[self.key][0]

    def delete(self) -> None:
        if self.bucket.objects.pop(self.key, None) is None:
            raise BlobMissing("gone")  # type: ignore[no-untyped-call]

    def generate_signed_url(self, **kwargs: Any) -> str:
        self.bucket.signed.append(kwargs)
        return f"https://example.invalid/{self.key}"


class FakeBucket:
    def __init__(self) -> None:
        self.objects: dict[str, tuple[bytes, str]] = {}
        self.signed: list[dict[str, Any]] = []

    def blob(self, key: str) -> FakeBlob:
        return FakeBlob(self, key)


class FakeClient:
    def __init__(self) -> None:
        self.bucket_ = FakeBucket()

    def bucket(self, name: str) -> FakeBucket:
        return self.bucket_


class VmCredentials(compute_engine.Credentials):
    refreshed = 0

    def refresh(self, request: Any) -> None:
        self.refreshed += 1
        self.token = "vm-token"
        self._service_account_email = "vm@project.iam.gserviceaccount.com"


def test_objects_are_saved_and_deleted() -> None:
    client = FakeClient()
    store = GcsStorage("bucket", client=client, credentials=AnonymousCredentials())  # type: ignore[no-untyped-call]
    store.save("s/request/a.jpg", b"data")
    assert client.bucket_.objects == {"s/request/a.jpg": (b"data", "image/jpeg")}
    assert store.read("s/request/a.jpg") == b"data"
    store.delete("s/request/a.jpg")
    store.delete("s/request/a.jpg")
    assert client.bucket_.objects == {}


def test_a_vm_without_a_key_file_signs_through_the_iam_api() -> None:
    client = FakeClient()
    credentials = VmCredentials()  # type: ignore[no-untyped-call]
    store = GcsStorage("bucket", client=client, credentials=credentials)
    store.link("a.jpg")
    credentials.expiry = None
    store.link("b.jpg")
    first, second = client.bucket_.signed
    assert first == {
        "version": "v4",
        "expiration": timedelta(minutes=10),
        "method": "GET",
        "service_account_email": "vm@project.iam.gserviceaccount.com",
        "access_token": "vm-token",
    }
    assert second == first
    assert credentials.refreshed == 1  # a good token is reused


def test_a_key_file_signs_a_v4_link_without_the_network() -> None:
    private = rsa.generate_private_key(public_exponent=65537, key_size=2048).private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    credentials = service_account.Credentials.from_service_account_info(  # type: ignore[no-untyped-call]
        {
            "client_email": "key@project.iam.gserviceaccount.com",
            "private_key": private.decode(),
            "token_uri": "https://example.invalid/token",
        }
    )
    client = gcs.Client(project="p", credentials=credentials)
    url = GcsStorage("bucket", client=client, credentials=credentials).link("s/request/a.jpg")
    query = parse_qs(urlsplit(url).query)
    assert query["X-Goog-Algorithm"] == ["GOOG4-RSA-SHA256"]
    assert query["X-Goog-Expires"] == ["600"]
    assert urlsplit(url).path == "/bucket/s/request/a.jpg"


def test_the_bucket_setting_chooses_cloud_storage(monkeypatch: pytest.MonkeyPatch) -> None:
    set_storage(None)
    assert isinstance(get_storage(), LocalStorage)
    set_storage(None)
    monkeypatch.setattr(get_settings(), "FILES_BUCKET", "bucket")
    monkeypatch.setattr(storage_module, "GcsStorage", lambda name: f"gcs:{name}")
    assert get_storage() == "gcs:bucket"  # type: ignore[comparison-overlap]
    set_storage(None)
