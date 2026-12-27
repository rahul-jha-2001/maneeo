import io
import threading
from collections.abc import Iterator
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlsplit
from uuid import UUID, uuid4

import pytest
from httpx import AsyncClient
from PIL import Image
from PIL.JpegImagePlugin import JpegImageFile
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.files.images import to_clean_jpeg
from src.files.jobs import delete_stored_file
from src.files.models import StoredFile
from src.files.service import delete_files, file_links, require_files, store_image
from src.files.storage import LocalStorage, set_storage
from src.properties.models import OrganizationMember
from src.shared.config import Settings, get_settings
from src.shared.errors import (
    NotFound,
    PayloadTooLarge,
    Unprocessable,
    UnsupportedMediaType,
)
from src.shared.models import Job
from tests.world import World, make_world


class Clock:
    def __init__(self) -> None:
        self.now = 1_000_000.0

    def __call__(self) -> float:
        return self.now


@pytest.fixture
def clock() -> Clock:
    return Clock()


@pytest.fixture(autouse=True)
def storage(tmp_path: Path, clock: Clock) -> Iterator[LocalStorage]:
    local = LocalStorage(tmp_path / "files", base_url="http://test", signing_key="k", clock=clock)
    set_storage(local)
    yield local
    set_storage(None)


def picture(
    size: tuple[int, int] = (40, 30), fmt: str = "JPEG", mode: str = "RGB", **save: Any
) -> bytes:
    out = io.BytesIO()
    Image.new(mode, size).save(out, format=fmt, **save)
    return out.getvalue()


def picture_with_location(fmt: str) -> bytes:
    exif = Image.Exif()
    exif[0x0112] = 6  # turn a quarter
    exif[0x010F] = "SecretCamera"
    exif[0x8825] = {1: "N", 2: (12.0, 58.0, 0.0), 3: "E", 4: (77.0, 35.0, 0.0)}
    extra: dict[str, Any] = {"exif": exif}
    if fmt == "JPEG":
        extra["comment"] = b"SecretComment"
    return picture((40, 30), fmt, **extra)


async def upload(client: AsyncClient, world: World, data: bytes, headers: dict[str, str]) -> object:
    return await client.post(
        f"{world.url}/files",
        params={"purpose": "request"},
        headers=headers,
        files={"file": ("photo.jpg", data, "image/jpeg")},
    )


def local_path(url: str) -> str:
    parts = urlsplit(url)
    return f"{parts.path}?{parts.query}"


@pytest.mark.parametrize("fmt", ["JPEG", "PNG", "WEBP"])
def test_location_and_other_metadata_are_removed(fmt: str) -> None:
    source = picture_with_location(fmt)
    assert Image.open(io.BytesIO(source)).getexif().get_ifd(0x8825)

    cleaned = to_clean_jpeg(source)

    image = Image.open(io.BytesIO(cleaned))
    assert image.format == "JPEG"
    assert dict(image.getexif()) == {}
    assert not {"exif", "comment", "xmp", "icc_profile"} & set(image.info)
    assert b"Secret" not in cleaned
    assert image.size == (30, 40)  # turned the way the camera said before the tag was dropped


def test_large_images_are_shrunk_to_1600() -> None:
    image = Image.open(io.BytesIO(to_clean_jpeg(picture((3200, 800)))))
    assert image.size == (1600, 400)


def test_photos_are_saved_at_quality_85() -> None:
    cleaned = Image.open(io.BytesIO(to_clean_jpeg(picture())))
    reference = Image.open(io.BytesIO(picture(quality=85)))
    assert isinstance(cleaned, JpegImageFile) and isinstance(reference, JpegImageFile)
    assert cleaned.quantization == reference.quantization


async def test_blocking_storage_calls_run_off_the_event_loop(
    db: AsyncSession, tmp_path: Path
) -> None:
    called: dict[str, bool] = {}

    class Recording(LocalStorage):
        def save(self, key: str, data: bytes) -> None:
            called["save"] = threading.current_thread() is threading.main_thread()
            super().save(key, data)

        def link(self, key: str) -> str:
            called["link"] = threading.current_thread() is threading.main_thread()
            return super().link(key)

        def delete(self, key: str) -> None:
            called["delete"] = threading.current_thread() is threading.main_thread()
            super().delete(key)

    set_storage(Recording(tmp_path, base_url="http://test", signing_key="k"))
    stored, _ = await make_link(db, await make_world(db))
    await delete_stored_file(db, {"storage_key": stored.storage_key})
    assert called == {"save": False, "link": False, "delete": False}


def test_transparent_images_get_a_white_background() -> None:
    image = Image.open(io.BytesIO(to_clean_jpeg(picture(fmt="PNG", mode="RGBA"))))
    assert image.getpixel((0, 0)) == (255, 255, 255)


@pytest.mark.parametrize(
    "data",
    [
        b"",
        b"hello",
        b"\xff\xd8\xff" + b"not really a jpeg" * 10,
        b"\x89PNG\r\n\x1a\n" + b"\x00" * 40,
        picture()[:100],
        picture(fmt="GIF"),
        b"%PDF-1.7\n",
    ],
    ids=["empty", "text", "fake-jpeg", "fake-png", "cut-off", "gif", "pdf"],
)
def test_things_that_are_not_photos_are_refused(data: bytes) -> None:
    with pytest.raises(UnsupportedMediaType):
        to_clean_jpeg(data)


def test_more_than_40_megapixels_is_refused() -> None:
    with pytest.raises(Unprocessable) as error:
        to_clean_jpeg(picture((8000, 5001), "PNG", "1"))
    assert error.value.code == "image_too_large"


def test_more_bytes_than_the_limit_are_refused(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(get_settings(), "MAX_UPLOAD_BYTES", 100)
    with pytest.raises(PayloadTooLarge):
        to_clean_jpeg(picture())


async def test_an_uploaded_photo_can_be_opened_with_its_link(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    response = await upload(client, world, picture_with_location("JPEG"), world.tenant.headers)
    assert response.status_code == 201, response.text  # type: ignore[attr-defined]
    body = response.json()  # type: ignore[attr-defined]

    stored = await db.get_one(StoredFile, UUID(body["id"]))
    assert stored.storage_key.startswith(f"{world.society_id}/request/")
    assert stored.storage_key.endswith(".jpg")
    assert (stored.content_type, stored.uploaded_by_user_id) == ("image/jpeg", world.tenant.user_id)

    photo = await client.get(local_path(body["url"]))
    assert photo.status_code == 200
    assert photo.headers["content-type"] == "image/jpeg"
    assert photo.headers["x-content-type-options"] == "nosniff"
    assert len(photo.content) == stored.size_bytes
    assert b"Secret" not in photo.content


async def test_upload_refuses_big_and_fake_files(
    client: AsyncClient, db: AsyncSession, monkeypatch: pytest.MonkeyPatch
) -> None:
    world = await make_world(db)
    fake = await upload(client, world, b"not a photo", world.tenant.headers)
    assert fake.status_code == 415  # type: ignore[attr-defined]
    monkeypatch.setattr(get_settings(), "MAX_UPLOAD_BYTES", 100)
    big = await upload(client, world, picture(), world.tenant.headers)
    assert big.status_code == 413  # type: ignore[attr-defined]
    assert big.json()["error"]["code"] == "file_too_large"  # type: ignore[attr-defined]
    assert list(await db.scalars(select(StoredFile))) == []


async def test_upload_is_hidden_from_another_society(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    other = await make_world(db, prefix="80000000")
    response = await upload(client, world, picture(), other.admin.headers)
    assert response.status_code == 404  # type: ignore[attr-defined]


async def test_a_builder_viewer_may_not_upload(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    member = await db.get_one(OrganizationMember, world.builder.link_id)
    member.role = "viewer"
    await db.commit()
    response = await upload(client, world, picture(), world.builder.headers)
    assert response.status_code == 403  # type: ignore[attr-defined]


async def make_link(db: AsyncSession, world: World) -> tuple[StoredFile, str]:
    stored = await store_image(
        db, society_id=world.society_id, purpose="visitor", data=picture(), user_id=None
    )
    links = await file_links(db, society_id=world.society_id, file_ids=[stored.id])
    await db.commit()
    return stored, local_path(links[stored.id])


async def test_a_link_stops_working_after_ten_minutes(
    client: AsyncClient, db: AsyncSession, clock: Clock
) -> None:
    _, url = await make_link(db, await make_world(db))
    assert int(parse_qs(urlsplit(url).query)["expires"][0]) == int(clock.now) + 600
    clock.now += 599
    assert (await client.get(url)).status_code == 200
    clock.now += 2
    late = await client.get(url)
    assert (late.status_code, late.json()["error"]["code"]) == (410, "link_expired")


async def test_an_altered_link_is_refused(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    stored, url = await make_link(db, world)
    other, _ = await make_link(db, world)
    expires = parse_qs(urlsplit(url).query)["expires"][0]
    for altered in (
        url.replace(f"expires={expires}", f"expires={int(expires) + 60}"),
        url[:-1] + ("0" if url[-1] != "0" else "1"),
        url.replace(stored.storage_key, other.storage_key),
        url.split("signature=")[0] + "signature=%C3%A9",
    ):
        response = await client.get(altered)
        assert response.status_code == 403, altered
        assert response.json()["error"]["code"] == "invalid_link"


@pytest.mark.parametrize(
    "key",
    ["../secret", "a/../../secret", "/etc/passwd", "a\x00b", "", "."],
    ids=["up", "nested-up", "absolute", "null", "empty", "root"],
)
async def test_storage_keys_cannot_leave_the_folder(storage: LocalStorage, key: str) -> None:
    with pytest.raises(NotFound):
        storage.save(key, b"x")
    with pytest.raises(NotFound):
        storage.read(key)
    with pytest.raises(NotFound):
        storage.delete(key)


async def test_a_correctly_signed_escape_is_still_refused(
    client: AsyncClient, storage: LocalStorage, tmp_path: Path
) -> None:
    (tmp_path / "secret").write_text("secret")
    url = local_path(storage.link("../secret"))
    response = await client.get(url.replace("../", "%2E%2E/"))
    assert response.status_code == 404
    assert b"secret" not in response.content


async def test_a_symlink_cannot_leave_the_folder(storage: LocalStorage, tmp_path: Path) -> None:
    (tmp_path / "secret").write_text("secret")
    storage.save("a/file", b"x")
    (tmp_path / "files" / "a" / "out").symlink_to(tmp_path / "secret")
    with pytest.raises(NotFound):
        storage.read("a/out")


async def test_require_files_accepts_only_own_live_files_of_that_purpose(
    db: AsyncSession,
) -> None:
    world = await make_world(db)
    other = await make_world(db, prefix="80000000")
    stored = await store_image(
        db,
        society_id=world.society_id,
        purpose="request",
        data=picture(),
        user_id=world.tenant.user_id,
    )

    async def check(**changes: object) -> None:
        values: dict[str, object] = {
            "society_id": world.society_id,
            "file_ids": [stored.id, stored.id],
            "purpose": "request",
            "user_id": world.tenant.user_id,
        }
        await require_files(db, **{**values, **changes})  # type: ignore[arg-type]

    await check()
    await check(file_ids=[])
    for changes in (
        {"society_id": other.society_id},
        {"purpose": "visitor"},
        {"user_id": world.owner.user_id},
        {"file_ids": [stored.id, uuid4()]},
    ):
        with pytest.raises(Unprocessable) as error:
            await check(**changes)
        assert error.value.code == "invalid_file"
    await delete_files(db, society_id=world.society_id, file_ids=[stored.id])
    with pytest.raises(Unprocessable):
        await check()


async def test_deleting_marks_the_row_and_queues_removal_of_the_bytes(
    db: AsyncSession, storage: LocalStorage
) -> None:
    world = await make_world(db)
    other = await make_world(db, prefix="80000000")
    stored, _ = await make_link(db, world)

    await delete_files(db, society_id=other.society_id, file_ids=[stored.id])
    assert list(await db.scalars(select(Job))) == []

    await delete_files(db, society_id=world.society_id, file_ids=[stored.id])
    await delete_files(db, society_id=world.society_id, file_ids=[stored.id])
    await db.commit()
    await db.refresh(stored)
    assert stored.deleted_at is not None
    assert await file_links(db, society_id=world.society_id, file_ids=[stored.id]) == {}
    (job,) = await db.scalars(select(Job))
    assert job.kind == "delete_stored_file"
    assert storage.read(stored.storage_key)

    await delete_stored_file(db, job.payload)
    await delete_stored_file(db, job.payload)  # running twice is harmless
    with pytest.raises(NotFound):
        storage.read(stored.storage_key)


def test_production_refuses_the_default_link_key() -> None:
    for key in ("dev-only-key", ""):
        with pytest.raises(ValueError, match="LINK_SIGNING_KEY"):
            Settings(ENVIRONMENT="production", LINK_SIGNING_KEY=key)
    assert Settings(ENVIRONMENT="production", LINK_SIGNING_KEY="x" * 32).LINK_SIGNING_KEY
    assert Settings(ENVIRONMENT="development", LINK_SIGNING_KEY="dev-only-key")
