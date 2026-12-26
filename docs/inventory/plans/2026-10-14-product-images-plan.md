# Product Images Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a user with `catalog.write` attach, reorder and delete up to 5 photos per product from the product form, stored in PostgreSQL.

**Architecture:** A new `product_images` table (bytea, separate from `products`) behind five store-scoped REST routes in the catalog package; the server always re-encodes and strips metadata. The Flutter app gets a `ProductImageRepository`, on-device quality checks and a self-contained Photos section in the product form. Nothing in this plan embeds or recognises images (sub-projects B and C).

**Tech Stack:** FastAPI, SQLAlchemy 2 async, Alembic, PostgreSQL 17, Pillow, python-multipart, pytest; Flutter, Riverpod, image_picker, package:image, http.

**Spec:** `docs/inventory/specs/2026-10-14-product-images-design.md`

## Global Constraints

- At most **5** photos per product; the 6th is `409 image_limit_reached`.
- Stored image is a server re-encoded JPEG of at most **512 KB** (`524288` bytes); thumbnail about **256 px**; full image at most **1024 px** on the long edge.
- Raw upload limit: **5 MB** and **40,000,000 pixels**, otherwise `422 invalid_image`.
- Accepted input formats: JPEG and PNG only. Output is always JPEG with no EXIF/GPS metadata.
- Permissions: `catalog.write` to upload/reorder/delete, `catalog.read` to list/fetch. Existing names, verified in `store/backend/src/stores/dependencies.py`.
- Cross-store access returns `404`; missing permission returns `403`.
- Photos of an inactive product are never served (`404` on fetch).
- Delete is a **hard delete**, and deleting an already-removed photo returns `204`.
- Photos never block saving a product.
- No pack/selling-option tag, no soft delete, no history, no video, no embeddings.
- Backend code style: ruff line length 100, mypy strict, `asyncio_mode = "auto"`. Tests follow `bootstrap_test_store` in `store/backend/tests/conftest.py`.
- `products.image_key` is legacy and must not be modified.
- The legacy single-photo control (`productPhotoPickerProvider`, `selectedImagePath`) is left untouched; it is disabled today (provider returns `null`).

## Review Focus

- **Two uploads race at 4 photos** — exactly one succeeds, the other gets `409`; never 6 rows. (Task 4)
- **Same photo uploaded twice, or retried after a dropped connection** — returns the existing image, `200`, no second row. (Task 3)
- **PNG with transparency, or a rotated phone JPEG with EXIF orientation** — becomes an upright opaque JPEG with no EXIF. (Task 2)
- **A huge-dimension "decompression bomb" image or a truncated file** — `422 invalid_image`, never a 500. (Task 2)
- **Store B asks for store A's product or image ids** — `404`, never bytes. (Task 3)
- **Reorder list that is missing an id, has a duplicate, or has an id from another product** — `422`, order unchanged. (Task 4)
- **Photo upload fails right after the product saved** — product exists, photo shows "not uploaded, retry". (Task 9)

---

## File Structure

**Backend (`backend/`)**

| File | Responsibility |
|---|---|
| `src/catalog/image_processing.py` (create) | Pure function: validate, normalise, re-encode, thumbnail, hash. No DB. |
| `src/catalog/image_models.py` (create) | `ProductImage` SQLAlchemy model. |
| `src/catalog/image_schemas.py` (create) | Pydantic request/response models for images. |
| `src/catalog/image_service.py` (create) | `ProductImageService`: upload, list, get bytes, reorder, delete, summaries. |
| `src/catalog/image_router.py` (create) | Five routes under `/api/v1/products/{product_id}/images`. |
| `src/shared/errors.py` (modify) | `InvalidImageException`, `ImageLimitReachedException`. |
| `src/catalog/schemas.py` (modify) | `ProductResponse.primary_image_id`, `image_count`. |
| `src/catalog/service.py` (modify) | Attach image summary to product responses. |
| `src/main.py` (modify) | Include the image router; import the model for metadata. |
| `alembic/versions/<new>_product_images.py` (create) | Table, constraints, index. |
| `pyproject.toml` (modify) | `pillow`, `python-multipart`. |
| `tests/test_image_processing.py`, `tests/test_product_images.py` (create) | Tests. |

**App (`app/`)**

| File | Responsibility |
|---|---|
| `lib/core/network/api_client.dart` (modify) | `postMultipart`, `getBytes`. |
| `lib/features/inventory/domain/product_image.dart` (create) | `ProductImageInfo` value object. |
| `lib/features/inventory/data/product_image_repository.dart` (create) | Interface + `RemoteProductImageRepository`. |
| `lib/features/inventory/application/photo_quality.dart` (create) | Pure blur/brightness checks and upload preparation. |
| `lib/features/inventory/application/product_photos_controller.dart` (create) | Pending/uploaded photo state; upload-after-save. |
| `lib/features/inventory/presentation/product_form/product_photos_section.dart` (create) | The Photos block widget. |
| `lib/core/providers/repository_providers.dart` (modify) | Providers for the repository and picker. |
| `lib/features/inventory/presentation/product_form_page.dart` (modify) | Mount the section; upload after save. |
| `lib/features/inventory/presentation/inventory_page.dart` (modify) | Thumbnail in `_ProductTile`. |
| `lib/features/inventory/domain/product.dart`, `remote_product_repository.dart` (modify) | `primaryImageId`, `imageCount`. |
| `pubspec.yaml` (modify) | `image`. |

---

### Task 1: Dependencies, error types, model and migration

**Files:**
- Modify: `store/backend/pyproject.toml`, `store/backend/src/shared/errors.py`, `store/backend/src/main.py`
- Create: `store/backend/src/catalog/image_models.py`, `store/backend/alembic/versions/c7a3e5b19f42_product_images.py`
- Test: `store/backend/tests/test_product_images.py`

**Interfaces:**
- Produces: `ProductImage` model (`id, store_id, product_id, content, thumbnail, content_type, width, height, byte_size, content_sha256, position, created_by_user_id, created_at`); `InvalidImageException(message, details=None)` → `422 invalid_image`; `ImageLimitReachedException(message, details=None)` → `409 image_limit_reached`.

- [ ] **Step 1: Add dependencies**

```bash
cd backend && uv add "pillow>=11.0.0" "python-multipart>=0.0.20"
```

- [ ] **Step 2: Add the exception types**

Append to `store/backend/src/shared/errors.py`:

```python
class InvalidImageException(AppException):
    def __init__(
        self,
        message: str = "The image could not be read",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="invalid_image", message=message, status_code=422, details=details
        )


class ImageLimitReachedException(ConflictException):
    def __init__(
        self,
        message: str = "This product already has the maximum number of photos",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="image_limit_reached", message=message, details=details)
```

- [ ] **Step 3: Write the model**

Create `store/backend/src/catalog/image_models.py`:

```python
import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    LargeBinary,
    String,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin, utc_now

MAX_IMAGES_PER_PRODUCT = 5
MAX_STORED_BYTES = 524288


class ProductImage(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "product_images"
    __table_args__ = (
        ForeignKeyConstraint(
            ["product_id", "store_id"],
            ["products.id", "products.store_id"],
            ondelete="CASCADE",
            name="fk_product_images_product_store",
        ),
        UniqueConstraint("product_id", "content_sha256", name="uq_product_images_product_sha"),
        UniqueConstraint(
            "product_id",
            "position",
            name="uq_product_images_product_position",
            deferrable=True,
            initially="DEFERRED",
        ),
        CheckConstraint(
            f"position >= 0 AND position < {MAX_IMAGES_PER_PRODUCT}",
            name="chk_product_images_position_range",
        ),
        CheckConstraint(
            f"byte_size > 0 AND byte_size <= {MAX_STORED_BYTES}",
            name="chk_product_images_byte_size",
        ),
        Index("ix_product_images_product_id", "product_id"),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    product_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    content: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    thumbnail: Mapped[bytes] = mapped_column(LargeBinary, nullable=False)
    content_type: Mapped[str] = mapped_column(String(32), nullable=False)
    width: Mapped[int] = mapped_column(Integer, nullable=False)
    height: Mapped[int] = mapped_column(Integer, nullable=False)
    byte_size: Mapped[int] = mapped_column(Integer, nullable=False)
    content_sha256: Mapped[str] = mapped_column(String(64), nullable=False)
    position: Mapped[int] = mapped_column(Integer, nullable=False)
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
```

- [ ] **Step 4: Register the model**

In `store/backend/src/main.py`, next to the other router imports, add `import src.catalog.image_models  # noqa: F401` so Alembic autogenerate and `Base.metadata` see the table.

- [ ] **Step 5: Write the migration**

Create `store/backend/alembic/versions/c7a3e5b19f42_product_images.py` (head confirmed as `b91f2c6d4e70` with `alembic heads`):

```python
"""product images

Revision ID: c7a3e5b19f42
Revises: b91f2c6d4e70
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "c7a3e5b19f42"
down_revision: str | Sequence[str] | None = "b91f2c6d4e70"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "product_images",
        sa.Column("id", postgresql.UUID(as_uuid=True), primary_key=True),
        sa.Column("store_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("product_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("content", sa.LargeBinary(), nullable=False),
        sa.Column("thumbnail", sa.LargeBinary(), nullable=False),
        sa.Column("content_type", sa.String(32), nullable=False),
        sa.Column("width", sa.Integer(), nullable=False),
        sa.Column("height", sa.Integer(), nullable=False),
        sa.Column("byte_size", sa.Integer(), nullable=False),
        sa.Column("content_sha256", sa.String(64), nullable=False),
        sa.Column("position", sa.Integer(), nullable=False),
        sa.Column(
            "created_by_user_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["product_id", "store_id"],
            ["products.id", "products.store_id"],
            ondelete="CASCADE",
            name="fk_product_images_product_store",
        ),
        sa.UniqueConstraint(
            "product_id", "content_sha256", name="uq_product_images_product_sha"
        ),
        sa.UniqueConstraint(
            "product_id",
            "position",
            name="uq_product_images_product_position",
            deferrable=True,
            initially="DEFERRED",
        ),
        sa.CheckConstraint(
            "position >= 0 AND position < 5", name="chk_product_images_position_range"
        ),
        sa.CheckConstraint(
            "byte_size > 0 AND byte_size <= 524288", name="chk_product_images_byte_size"
        ),
    )
    op.create_index("ix_product_images_product_id", "product_images", ["product_id"])


def downgrade() -> None:
    op.drop_index("ix_product_images_product_id", table_name="product_images")
    op.drop_table("product_images")
```

- [ ] **Step 6: Write the failing schema test**

Create `store/backend/tests/test_product_images.py`:

```python
import pytest
from sqlalchemy import text

from src.shared.database import async_session_factory


@pytest.mark.asyncio
async def test_product_images_table_has_expected_constraints() -> None:
    async with async_session_factory() as session:
        rows = await session.execute(
            text(
                "SELECT conname FROM pg_constraint "
                "WHERE conrelid = 'product_images'::regclass"
            )
        )
        names = {r[0] for r in rows}
    assert "uq_product_images_product_sha" in names
    assert "uq_product_images_product_position" in names
    assert "fk_product_images_product_store" in names
    assert "chk_product_images_position_range" in names
```

- [ ] **Step 7: Apply the migration and run the test**

Run: `cd backend && .venv/bin/alembic upgrade head && .venv/bin/pytest tests/test_product_images.py -v`
Expected: PASS. Then `.venv/bin/alembic downgrade -1 && .venv/bin/alembic upgrade head` succeeds.

- [ ] **Step 8: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/mypy src
git add pyproject.toml uv.lock src/shared/errors.py src/catalog/image_models.py src/main.py alembic/versions/c7a3e5b19f42_product_images.py tests/test_product_images.py
git commit -m "feat(catalog): add product_images table and image error types"
```

---

### Task 2: Image processing

**Files:**
- Create: `store/backend/src/catalog/image_processing.py`
- Test: `store/backend/tests/test_image_processing.py`

**Interfaces:**
- Consumes: `InvalidImageException` (Task 1).
- Produces:

```python
@dataclass(frozen=True)
class ProcessedImage:
    content: bytes        # JPEG, <= 524288 bytes, long edge <= 1024
    thumbnail: bytes      # JPEG, long edge <= 256
    width: int
    height: int
    content_type: str     # always "image/jpeg"
    sha256: str           # hex of `content`

def process_image(raw: bytes) -> ProcessedImage: ...
```

- [ ] **Step 1: Write the failing tests**

Create `store/backend/tests/test_image_processing.py`:

```python
import io

import pytest
from PIL import Image

from src.catalog.image_processing import process_image
from src.shared.errors import InvalidImageException


def _jpeg(size: tuple[int, int] = (800, 600), exif_orientation: int | None = None) -> bytes:
    img = Image.new("RGB", size, (200, 30, 30))
    buf = io.BytesIO()
    if exif_orientation is not None:
        exif = Image.Exif()
        exif[0x0112] = exif_orientation
        img.save(buf, "JPEG", exif=exif)
    else:
        img.save(buf, "JPEG")
    return buf.getvalue()


def test_valid_jpeg_is_reencoded_and_thumbnailed() -> None:
    result = process_image(_jpeg((2000, 1500)))
    assert result.content_type == "image/jpeg"
    assert max(result.width, result.height) == 1024
    assert len(result.content) <= 524288
    thumb = Image.open(io.BytesIO(result.thumbnail))
    assert max(thumb.size) <= 256
    assert len(result.sha256) == 64


def test_same_input_gives_same_hash() -> None:
    raw = _jpeg()
    assert process_image(raw).sha256 == process_image(raw).sha256


def test_png_with_alpha_becomes_opaque_jpeg() -> None:
    buf = io.BytesIO()
    Image.new("RGBA", (300, 300), (255, 0, 0, 0)).save(buf, "PNG")
    result = process_image(buf.getvalue())
    out = Image.open(io.BytesIO(result.content))
    assert out.format == "JPEG"
    assert out.mode == "RGB"


def test_exif_is_stripped_and_orientation_applied() -> None:
    result = process_image(_jpeg((400, 200), exif_orientation=6))
    out = Image.open(io.BytesIO(result.content))
    assert not out.getexif()
    assert out.size == (200, 400)  # rotated upright


@pytest.mark.parametrize("raw", [b"", b"not an image", b"\xff\xd8\xff\xe0truncated"])
def test_garbage_is_rejected(raw: bytes) -> None:
    with pytest.raises(InvalidImageException):
        process_image(raw)


def test_unsupported_format_is_rejected() -> None:
    buf = io.BytesIO()
    Image.new("RGB", (50, 50)).save(buf, "GIF")
    with pytest.raises(InvalidImageException):
        process_image(buf.getvalue())


def test_too_many_pixels_is_rejected_before_decoding() -> None:
    buf = io.BytesIO()
    Image.new("1", (7000, 7000)).save(buf, "PNG")  # 49M pixels, tiny file
    with pytest.raises(InvalidImageException):
        process_image(buf.getvalue())
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && .venv/bin/pytest tests/test_image_processing.py -v`
Expected: FAIL with `ModuleNotFoundError: src.catalog.image_processing`.

- [ ] **Step 3: Implement**

Create `store/backend/src/catalog/image_processing.py`:

```python
import hashlib
import io
from dataclasses import dataclass

from PIL import Image, ImageOps, UnidentifiedImageError

from src.shared.errors import InvalidImageException

MAX_RAW_BYTES = 5 * 1024 * 1024
MAX_PIXELS = 40_000_000
FULL_EDGE = 1024
THUMB_EDGE = 256
MAX_STORED_BYTES = 524288
_ACCEPTED_FORMATS = {"JPEG", "PNG"}
_QUALITIES = (85, 75, 65, 50)


@dataclass(frozen=True)
class ProcessedImage:
    content: bytes
    thumbnail: bytes
    width: int
    height: int
    content_type: str
    sha256: str


def _encode(image: Image.Image, quality: int) -> bytes:
    buf = io.BytesIO()
    image.save(buf, "JPEG", quality=quality, optimize=True)
    return buf.getvalue()


def process_image(raw: bytes) -> ProcessedImage:
    if not raw or len(raw) > MAX_RAW_BYTES:
        raise InvalidImageException("Image is empty or larger than 5 MB")

    try:
        with Image.open(io.BytesIO(raw)) as probe:
            if probe.format not in _ACCEPTED_FORMATS:
                raise InvalidImageException("Only JPEG and PNG images are accepted")
            width, height = probe.size
            if width * height > MAX_PIXELS:
                raise InvalidImageException("Image dimensions are too large")
            probe.load()
            image = ImageOps.exif_transpose(probe)
            if image.mode in ("RGBA", "LA", "P"):
                rgba = image.convert("RGBA")
                background = Image.new("RGB", rgba.size, (255, 255, 255))
                background.paste(rgba, mask=rgba.getchannel("A"))
                image = background
            else:
                image = image.convert("RGB")
    except InvalidImageException:
        raise
    except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError):
        raise InvalidImageException("The image could not be read") from None

    image.thumbnail((FULL_EDGE, FULL_EDGE))
    content = b""
    for quality in _QUALITIES:
        content = _encode(image, quality)
        if len(content) <= MAX_STORED_BYTES:
            break
    else:
        raise InvalidImageException("Image is too detailed to store")

    thumb = image.copy()
    thumb.thumbnail((THUMB_EDGE, THUMB_EDGE))
    return ProcessedImage(
        content=content,
        thumbnail=_encode(thumb, 80),
        width=image.width,
        height=image.height,
        content_type="image/jpeg",
        sha256=hashlib.sha256(content).hexdigest(),
    )
```

- [ ] **Step 4: Run to verify pass**

Run: `cd backend && .venv/bin/pytest tests/test_image_processing.py -v`
Expected: all PASS.

- [ ] **Step 5: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/mypy src
git add src/catalog/image_processing.py tests/test_image_processing.py
git commit -m "feat(catalog): validate and re-encode product images"
```

---

### Task 3: Upload, list and fetch endpoints

**Files:**
- Create: `store/backend/src/catalog/image_schemas.py`, `store/backend/src/catalog/image_service.py`, `store/backend/src/catalog/image_router.py`
- Modify: `store/backend/src/main.py`
- Test: `store/backend/tests/test_product_images.py`

**Interfaces:**
- Consumes: `process_image`, `ProcessedImage`, `ProductImage`, `InvalidImageException`, `ImageLimitReachedException`, `TenantContext`, `require_permission`.
- Produces:

```python
class ProductImageResponse(BaseModel):
    id: uuid.UUID
    product_id: uuid.UUID
    position: int
    width: int
    height: int
    byte_size: int
    content_type: str
    created_at: datetime

class ProductImageListResponse(BaseModel):
    items: list[ProductImageResponse]

class ProductImageService:
    @staticmethod
    async def upload(db, tenant, product_id, raw: bytes) -> tuple[ProductImageResponse, bool]  # (image, created)
    @staticmethod
    async def list_images(db, tenant, product_id) -> ProductImageListResponse
    @staticmethod
    async def get_bytes(db, tenant, product_id, image_id, thumb: bool) -> tuple[bytes, str, str]  # (data, content_type, sha256)
```

- [ ] **Step 1: Write the failing tests**

Append to `store/backend/tests/test_product_images.py`:

```python
import io
import uuid

from httpx import ASGITransport, AsyncClient
from PIL import Image

from src.main import app
from tests.conftest import bootstrap_test_store


def _jpeg_bytes(color: tuple[int, int, int] = (200, 30, 30)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (640, 480), color).save(buf, "JPEG")
    return buf.getvalue()


async def _create_product(client: AsyncClient, headers: dict[str, str], name: str = "Maggi") -> str:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": name,
            "cost_price_paise": 100,
            "default_selling_price_paise": 200,
            "base_unit": "piece",
            "opening_stock_base_quantity": 10,
            "selling_options": [
                {
                    "label": "1 pc",
                    "base_units_per_input_unit": 1,
                    "price_paise": 200,
                    "priced_base_quantity": 1,
                }
            ],
        },
    )
    assert res.status_code == 201, res.text
    return str(res.json()["id"])


async def _upload(
    client: AsyncClient, headers: dict[str, str], product_id: str, data: bytes
):
    return await client.post(
        f"/api/v1/products/{product_id}/images",
        headers=headers,
        files={"file": ("p.jpg", data, "image/jpeg")},
    )


@pytest.mark.asyncio
async def test_upload_list_and_fetch_image() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)

        res = await _upload(client, headers, pid, _jpeg_bytes())
        assert res.status_code == 201, res.text
        body = res.json()
        assert body["position"] == 0
        assert body["content_type"] == "image/jpeg"
        assert body["product_id"] == pid

        listed = await client.get(f"/api/v1/products/{pid}/images", headers=headers)
        assert [i["id"] for i in listed.json()["items"]] == [body["id"]]

        full = await client.get(
            f"/api/v1/products/{pid}/images/{body['id']}?size=full", headers=headers
        )
        assert full.status_code == 200
        assert full.headers["content-type"] == "image/jpeg"
        assert Image.open(io.BytesIO(full.content)).size == (640, 480)

        thumb = await client.get(
            f"/api/v1/products/{pid}/images/{body['id']}?size=thumb", headers=headers
        )
        assert max(Image.open(io.BytesIO(thumb.content)).size) <= 256


@pytest.mark.asyncio
async def test_duplicate_upload_returns_existing_image() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        data = _jpeg_bytes()
        first = await _upload(client, headers, pid, data)
        second = await _upload(client, headers, pid, data)
        assert first.status_code == 201
        assert second.status_code == 200
        assert second.json()["id"] == first.json()["id"]
        listed = await client.get(f"/api/v1/products/{pid}/images", headers=headers)
        assert len(listed.json()["items"]) == 1


@pytest.mark.asyncio
async def test_invalid_image_is_422() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        res = await _upload(client, headers, pid, b"definitely not an image")
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_image"


@pytest.mark.asyncio
async def test_other_store_cannot_see_or_fetch_images() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers_a = await bootstrap_test_store(client, uid="owner-a", phone="+919111111111")
        _, _, headers_b = await bootstrap_test_store(
            client, uid="owner-b", phone="+919222222222", store_name="Other"
        )
        pid = await _create_product(client, headers_a)
        img = (await _upload(client, headers_a, pid, _jpeg_bytes())).json()

        for method, path in [
            ("GET", f"/api/v1/products/{pid}/images"),
            ("GET", f"/api/v1/products/{pid}/images/{img['id']}"),
            ("DELETE", f"/api/v1/products/{pid}/images/{img['id']}"),
        ]:
            res = await client.request(method, path, headers=headers_b)
            assert res.status_code == 404, (method, path, res.text)
        up = await _upload(client, headers_b, pid, _jpeg_bytes((1, 2, 3)))
        assert up.status_code == 404


@pytest.mark.asyncio
async def test_inactive_product_images_are_not_served() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        img = (await _upload(client, headers, pid, _jpeg_bytes())).json()

        from sqlalchemy import text

        from src.shared.database import async_session_factory

        async with async_session_factory() as session:
            await session.execute(
                text("UPDATE products SET is_active = false WHERE id = :id"), {"id": pid}
            )
            await session.commit()

        res = await client.get(f"/api/v1/products/{pid}/images/{img['id']}", headers=headers)
        assert res.status_code == 404
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && .venv/bin/pytest tests/test_product_images.py -v`
Expected: the new tests FAIL with 404/405 (routes do not exist).

- [ ] **Step 3: Schemas**

Create `store/backend/src/catalog/image_schemas.py`:

```python
import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict


class ProductImageResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    product_id: uuid.UUID
    position: int
    width: int
    height: int
    byte_size: int
    content_type: str
    created_at: datetime


class ProductImageListResponse(BaseModel):
    items: list[ProductImageResponse]


class ReorderImagesRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    image_ids: list[uuid.UUID]
```

- [ ] **Step 4: Service**

Create `store/backend/src/catalog/image_service.py`:

```python
import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.image_models import MAX_IMAGES_PER_PRODUCT, ProductImage
from src.catalog.image_processing import process_image
from src.catalog.image_schemas import ProductImageListResponse, ProductImageResponse
from src.catalog.models import Product
from src.shared.errors import ImageLimitReachedException, NotFoundException
from src.stores.dependencies import TenantContext


async def _owned_product(
    db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID, *, lock: bool = False
) -> Product:
    stmt = select(Product).where(
        Product.id == product_id, Product.store_id == tenant.store_id
    )
    if lock:
        stmt = stmt.with_for_update()
    product = await db.scalar(stmt)
    if product is None:
        raise NotFoundException("Product not found")
    return product


class ProductImageService:
    @staticmethod
    async def upload(
        db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID, raw: bytes
    ) -> tuple[ProductImageResponse, bool]:
        processed = process_image(raw)  # validate before taking any lock
        await _owned_product(db, tenant, product_id, lock=True)

        existing = await db.scalar(
            select(ProductImage).where(
                ProductImage.product_id == product_id,
                ProductImage.content_sha256 == processed.sha256,
            )
        )
        if existing is not None:
            return ProductImageResponse.model_validate(existing), False

        count = await db.scalar(
            select(func.count()).select_from(ProductImage).where(
                ProductImage.product_id == product_id
            )
        )
        if (count or 0) >= MAX_IMAGES_PER_PRODUCT:
            raise ImageLimitReachedException(
                details={"max_images": MAX_IMAGES_PER_PRODUCT}
            )

        image = ProductImage(
            store_id=tenant.store_id,
            product_id=product_id,
            content=processed.content,
            thumbnail=processed.thumbnail,
            content_type=processed.content_type,
            width=processed.width,
            height=processed.height,
            byte_size=len(processed.content),
            content_sha256=processed.sha256,
            position=count or 0,
            created_by_user_id=tenant.user_id,
        )
        db.add(image)
        await db.commit()
        await db.refresh(image)
        return ProductImageResponse.model_validate(image), True

    @staticmethod
    async def list_images(
        db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID
    ) -> ProductImageListResponse:
        await _owned_product(db, tenant, product_id)
        rows = (
            await db.scalars(
                select(ProductImage)
                .where(ProductImage.product_id == product_id)
                .order_by(ProductImage.position)
            )
        ).all()
        return ProductImageListResponse(
            items=[ProductImageResponse.model_validate(r) for r in rows]
        )

    @staticmethod
    async def get_bytes(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        image_id: uuid.UUID,
        thumb: bool,
    ) -> tuple[bytes, str, str]:
        product = await _owned_product(db, tenant, product_id)
        if not product.is_active:
            raise NotFoundException("Image not found")
        image = await db.scalar(
            select(ProductImage).where(
                ProductImage.id == image_id, ProductImage.product_id == product_id
            )
        )
        if image is None:
            raise NotFoundException("Image not found")
        data = image.thumbnail if thumb else image.content
        return data, image.content_type, image.content_sha256
```

- [ ] **Step 5: Router**

Create `store/backend/src/catalog/image_router.py`:

```python
import uuid
from typing import Literal

from fastapi import APIRouter, Depends, File, Response, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.image_processing import MAX_RAW_BYTES
from src.catalog.image_schemas import ProductImageListResponse, ProductImageResponse
from src.catalog.image_service import ProductImageService
from src.shared.database import get_db_session
from src.shared.errors import InvalidImageException
from src.stores.dependencies import TenantContext, require_permission

image_router = APIRouter(prefix="/api/v1/products/{product_id}/images", tags=["catalog-images"])


@image_router.post("", response_model=ProductImageResponse, status_code=status.HTTP_201_CREATED)
async def upload_image(
    product_id: uuid.UUID,
    response: Response,
    file: UploadFile = File(...),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductImageResponse:
    raw = await file.read(MAX_RAW_BYTES + 1)
    if len(raw) > MAX_RAW_BYTES:
        raise InvalidImageException("Image is larger than 5 MB")
    image, created = await ProductImageService.upload(db, tenant, product_id, raw)
    if not created:
        response.status_code = status.HTTP_200_OK
    return image


@image_router.get("", response_model=ProductImageListResponse)
async def list_images(
    product_id: uuid.UUID,
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductImageListResponse:
    return await ProductImageService.list_images(db, tenant, product_id)


@image_router.get("/{image_id}")
async def get_image(
    product_id: uuid.UUID,
    image_id: uuid.UUID,
    size: Literal["thumb", "full"] = "full",
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    data, content_type, sha = await ProductImageService.get_bytes(
        db, tenant, product_id, image_id, thumb=size == "thumb"
    )
    return Response(
        content=data,
        media_type=content_type,
        headers={"Cache-Control": "private, max-age=3600", "ETag": f'"{sha}-{size}"'},
    )
```

- [ ] **Step 6: Include the router**

In `store/backend/src/main.py` add `from src.catalog.image_router import image_router` with the other imports and `app.include_router(image_router)` right after `app.include_router(catalog_router)`.

- [ ] **Step 7: Run to verify pass**

Run: `cd backend && .venv/bin/pytest tests/test_product_images.py -v`
Expected: all PASS.

- [ ] **Step 8: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/mypy src
git add src/catalog/image_schemas.py src/catalog/image_service.py src/catalog/image_router.py src/main.py tests/test_product_images.py
git commit -m "feat(catalog): upload, list and fetch product images"
```

---

### Task 4: Cap under concurrency, reorder and delete

**Files:**
- Modify: `store/backend/src/catalog/image_service.py`, `store/backend/src/catalog/image_router.py`
- Test: `store/backend/tests/test_product_images.py`

**Interfaces:**
- Consumes: Task 3 service and router.
- Produces:

```python
class ProductImageService:
    @staticmethod
    async def reorder(db, tenant, product_id, image_ids: list[uuid.UUID]) -> ProductImageListResponse
    @staticmethod
    async def delete(db, tenant, product_id, image_id) -> None   # idempotent; compacts positions
```

- [ ] **Step 1: Write the failing tests**

Append to `store/backend/tests/test_product_images.py`:

```python
import asyncio


@pytest.mark.asyncio
async def test_sixth_image_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        for i in range(5):
            res = await _upload(client, headers, pid, _jpeg_bytes((i * 40, 10, 10)))
            assert res.status_code == 201
        res = await _upload(client, headers, pid, _jpeg_bytes((250, 250, 250)))
        assert res.status_code == 409
        assert res.json()["error"]["code"] == "image_limit_reached"


@pytest.mark.asyncio
async def test_concurrent_uploads_at_four_photos_allow_exactly_one() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        for i in range(4):
            assert (await _upload(client, headers, pid, _jpeg_bytes((i * 40, 5, 5)))).status_code == 201

        results = await asyncio.gather(
            _upload(client, headers, pid, _jpeg_bytes((11, 200, 11))),
            _upload(client, headers, pid, _jpeg_bytes((12, 12, 200))),
        )
        assert sorted(r.status_code for r in results) == [201, 409]
        listed = await client.get(f"/api/v1/products/{pid}/images", headers=headers)
        assert len(listed.json()["items"]) == 5


@pytest.mark.asyncio
async def test_reorder_and_delete_compacts_positions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        ids = []
        for i in range(3):
            ids.append((await _upload(client, headers, pid, _jpeg_bytes((i * 60, 9, 9)))).json()["id"])

        res = await client.put(
            f"/api/v1/products/{pid}/images/order",
            headers=headers,
            json={"image_ids": [ids[2], ids[0], ids[1]]},
        )
        assert res.status_code == 200
        assert [i["id"] for i in res.json()["items"]] == [ids[2], ids[0], ids[1]]

        deleted = await client.delete(f"/api/v1/products/{pid}/images/{ids[2]}", headers=headers)
        assert deleted.status_code == 204
        again = await client.delete(f"/api/v1/products/{pid}/images/{ids[2]}", headers=headers)
        assert again.status_code == 204

        listed = (await client.get(f"/api/v1/products/{pid}/images", headers=headers)).json()
        assert [(i["id"], i["position"]) for i in listed["items"]] == [(ids[0], 0), (ids[1], 1)]


@pytest.mark.asyncio
@pytest.mark.parametrize("mode", ["missing", "duplicate", "foreign"])
async def test_bad_reorder_is_rejected_and_order_unchanged(mode: str) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        other = await _create_product(client, headers, name="Other")
        a = (await _upload(client, headers, pid, _jpeg_bytes((1, 90, 1)))).json()["id"]
        b = (await _upload(client, headers, pid, _jpeg_bytes((2, 91, 2)))).json()["id"]
        foreign = (await _upload(client, headers, other, _jpeg_bytes((3, 92, 3)))).json()["id"]
        bad = {"missing": [a], "duplicate": [a, a], "foreign": [a, foreign]}[mode]

        res = await client.put(
            f"/api/v1/products/{pid}/images/order", headers=headers, json={"image_ids": bad}
        )
        assert res.status_code == 422
        listed = (await client.get(f"/api/v1/products/{pid}/images", headers=headers)).json()
        assert [i["id"] for i in listed["items"]] == [a, b]


async def _join_as(
    client: AsyncClient, owner_headers: dict[str, str], store_id: str, uid: str, phone: str, role: str
) -> dict[str, str]:
    token = f"fake-token:{uid}:{phone}"
    boot = await client.post(
        "/api/v1/auth/bootstrap",
        headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
        json={"display_name": "Staff"},
    )
    assert boot.status_code == 200, boot.text
    code = (
        await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
    ).json()["join_code"]
    req = await client.post(
        "/api/v1/store-access-requests",
        headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
        json={"join_code": code},
    )
    assert req.status_code == 201, req.text
    approve = await client.post(
        f"/api/v1/stores/current/access-requests/{req.json()['id']}/approve",
        headers={
            **owner_headers,
            "If-Match": '"1"',
            "Idempotency-Key": str(uuid.uuid4()),
        },
        json={"role_codes": [role]},
    )
    assert approve.status_code == 200, approve.text
    return {"Authorization": f"Bearer {token}", "X-Store-ID": store_id}


@pytest.mark.asyncio
async def test_cashier_can_read_but_not_write_images() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner = await bootstrap_test_store(client)
        pid = await _create_product(client, owner)
        img = (await _upload(client, owner, pid, _jpeg_bytes())).json()
        cashier = await _join_as(
            client, owner, store_id, "cashier-uid", "+919800000010", "cashier"
        )

        assert (await client.get(f"/api/v1/products/{pid}/images", headers=cashier)).status_code == 200
        assert (
            await client.get(f"/api/v1/products/{pid}/images/{img['id']}", headers=cashier)
        ).status_code == 200
        assert (await _upload(client, cashier, pid, _jpeg_bytes((5, 5, 5)))).status_code == 403
        assert (
            await client.put(
                f"/api/v1/products/{pid}/images/order",
                headers=cashier,
                json={"image_ids": [img["id"]]},
            )
        ).status_code == 403
        assert (
            await client.delete(f"/api/v1/products/{pid}/images/{img['id']}", headers=cashier)
        ).status_code == 403
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && .venv/bin/pytest tests/test_product_images.py -v`
Expected: reorder/delete tests FAIL (405/404), cap tests may already pass.

- [ ] **Step 3: Implement reorder and delete**

Add to `ProductImageService` in `store/backend/src/catalog/image_service.py`:

```python
    @staticmethod
    async def reorder(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        image_ids: list[uuid.UUID],
    ) -> ProductImageListResponse:
        await _owned_product(db, tenant, product_id, lock=True)
        rows = (
            await db.scalars(
                select(ProductImage).where(ProductImage.product_id == product_id)
            )
        ).all()
        by_id = {r.id: r for r in rows}
        if len(image_ids) != len(set(image_ids)) or set(image_ids) != set(by_id):
            raise ValidationException(
                "image_ids must list every photo of this product exactly once",
                code="invalid_image_order",
            )
        for position, image_id in enumerate(image_ids):
            by_id[image_id].position = position
        await db.commit()
        return await ProductImageService.list_images(db, tenant, product_id)

    @staticmethod
    async def delete(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        image_id: uuid.UUID,
    ) -> None:
        await _owned_product(db, tenant, product_id, lock=True)
        image = await db.scalar(
            select(ProductImage).where(
                ProductImage.id == image_id, ProductImage.product_id == product_id
            )
        )
        if image is None:
            return
        await db.delete(image)
        await db.flush()
        remaining = (
            await db.scalars(
                select(ProductImage)
                .where(ProductImage.product_id == product_id)
                .order_by(ProductImage.position)
            )
        ).all()
        for position, row in enumerate(remaining):
            row.position = position
        await db.commit()
```

Add `ValidationException` to the `src.shared.errors` import. The position unique constraint is `DEFERRABLE INITIALLY DEFERRED`, so the swaps above are valid within one transaction.

- [ ] **Step 4: Routes**

Add to `store/backend/src/catalog/image_router.py`, importing `ReorderImagesRequest`. The `/order` route must be declared **before** `/{image_id}` handlers that share the prefix is not required for PUT/DELETE, but keep it above the `GET /{image_id}` route for clarity:

```python
@image_router.put("/order", response_model=ProductImageListResponse)
async def reorder_images(
    product_id: uuid.UUID,
    request: ReorderImagesRequest,
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductImageListResponse:
    return await ProductImageService.reorder(db, tenant, product_id, request.image_ids)


@image_router.delete("/{image_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_image(
    product_id: uuid.UUID,
    image_id: uuid.UUID,
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    await ProductImageService.delete(db, tenant, product_id, image_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
```

- [ ] **Step 5: Run to verify pass**

Run: `cd backend && .venv/bin/pytest tests/test_product_images.py -v`
Expected: all PASS, including the concurrent-upload test.

- [ ] **Step 6: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/mypy src
git add src/catalog/image_service.py src/catalog/image_router.py tests/test_product_images.py
git commit -m "feat(catalog): reorder and delete product images, enforce cap under concurrency"
```

---

### Task 5: Image summary on product responses

**Files:**
- Modify: `store/backend/src/catalog/schemas.py`, `store/backend/src/catalog/image_service.py`, `store/backend/src/catalog/service.py`
- Test: `store/backend/tests/test_product_images.py`

**Interfaces:**
- Consumes: `ProductImage`.
- Produces: `ProductResponse.primary_image_id: uuid.UUID | None = None`, `ProductResponse.image_count: int = 0`; `ProductImageService.attach_summary(db, responses: list[ProductResponse]) -> None`.

- [ ] **Step 1: Write the failing test**

Append to `store/backend/tests/test_product_images.py`:

```python
@pytest.mark.asyncio
async def test_product_responses_carry_image_summary() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        empty = (await client.get(f"/api/v1/products/{pid}", headers=headers)).json()
        assert empty["image_count"] == 0 and empty["primary_image_id"] is None

        first = (await _upload(client, headers, pid, _jpeg_bytes((9, 9, 200)))).json()
        await _upload(client, headers, pid, _jpeg_bytes((9, 200, 9)))

        got = (await client.get(f"/api/v1/products/{pid}", headers=headers)).json()
        assert got["image_count"] == 2
        assert got["primary_image_id"] == first["id"]

        listed = (await client.get("/api/v1/products", headers=headers)).json()
        row = next(p for p in listed["items"] if p["id"] == pid)
        assert row["image_count"] == 2 and row["primary_image_id"] == first["id"]
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && .venv/bin/pytest tests/test_product_images.py::test_product_responses_carry_image_summary -v`
Expected: FAIL with `KeyError: 'image_count'`.

- [ ] **Step 3: Add fields and the batch summary helper**

In `store/backend/src/catalog/schemas.py`, add to `ProductResponse` after `deactivated_at`:

```python
    primary_image_id: uuid.UUID | None = None
    image_count: int = 0
```

In `store/backend/src/catalog/image_service.py` add (and import `ProductResponse` lazily inside to avoid an import cycle if one appears):

```python
    @staticmethod
    async def attach_summary(db: AsyncSession, responses: list["ProductResponse"]) -> None:
        if not responses:
            return
        ids = [r.id for r in responses]
        rows = (
            await db.execute(
                select(
                    ProductImage.product_id,
                    func.count(),
                    func.min(ProductImage.position),
                ).where(ProductImage.product_id.in_(ids)).group_by(ProductImage.product_id)
            )
        ).all()
        counts = {pid: count for pid, count, _ in rows}
        primary_rows = (
            await db.execute(
                select(ProductImage.product_id, ProductImage.id).where(
                    ProductImage.product_id.in_(ids), ProductImage.position == 0
                )
            )
        ).all()
        primary = {pid: image_id for pid, image_id in primary_rows}
        for response in responses:
            response.image_count = counts.get(response.id, 0)
            response.primary_image_id = primary.get(response.id)
```

Add `from src.catalog.schemas import ProductResponse` under `TYPE_CHECKING`.

- [ ] **Step 4: Call it at every response site**

In `store/backend/src/catalog/service.py`, every place that returns `_to_product_response(...)` to a caller (the 7 sites at the time of writing: after `resp = _to_product_response(loaded)` in create/update/restore/deactivate paths, `get_product`, `get_by_barcode`, and the list comprehension in `list_products`) must call `await ProductImageService.attach_summary(db, [resp])` (or with the whole list for `list_products`) before returning. Import `from src.catalog.image_service import ProductImageService`.

- [ ] **Step 5: Run the full backend suite**

Run: `cd backend && .venv/bin/pytest -q`
Expected: all PASS (existing product tests are unaffected because the new fields have defaults).

- [ ] **Step 6: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/mypy src
git add src/catalog/schemas.py src/catalog/image_service.py src/catalog/service.py tests/test_product_images.py
git commit -m "feat(catalog): expose primary_image_id and image_count on products"
```

---

### Task 6: App network layer for upload and bytes

**Files:**
- Modify: `store/app/lib/core/network/api_client.dart`
- Test: `store/app/test/core/network/api_client_multipart_test.dart` (create)

**Interfaces:**
- Produces on `ApiClient`:

```dart
Future<dynamic> postMultipart(
  String path, {
  required String fieldName,
  required List<int> bytes,
  required String filename,
  String contentType = 'image/jpeg',
});

Future<Uint8List> getBytes(String path, {Map<String, String>? queryParams});
```

- [ ] **Step 1: Read first**

Read `store/app/lib/core/network/api_client.dart` in full and an existing `ApiClient` test (`grep -rl "ApiClient(" app/test`) to copy how `http.Client` is faked (`MockClient` from `package:http/testing.dart`).

- [ ] **Step 2: Write the failing test**

Create `store/app/test/core/network/api_client_multipart_test.dart`:

```dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/network/api_client.dart';

ApiClient _client(MockClient mock) => ApiClient(
  config: const AppConfig(apiBaseUrl: 'http://test'),
  tokenProvider: ({bool forceRefresh = false}) async => 'tok',
  storeIdProvider: () => 'store-1',
  httpClient: mock,
);

void main() {
  test('postMultipart sends file part with auth and store headers', () async {
    late http.BaseRequest seen;
    final mock = MockClient((request) async {
      seen = request;
      return http.Response(jsonEncode({'id': 'img-1'}), 201);
    });
    final result = await _client(mock).postMultipart(
      '/api/v1/products/p1/images',
      fieldName: 'file',
      bytes: [1, 2, 3],
      filename: 'p.jpg',
    );
    expect(result['id'], 'img-1');
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(seen.headers['X-Store-ID'], 'store-1');
    expect(seen.headers['content-type'], startsWith('multipart/form-data'));
  });

  test('getBytes returns raw bytes', () async {
    final mock = MockClient(
      (_) async => http.Response.bytes([9, 8, 7], 200),
    );
    final bytes = await _client(mock).getBytes('/api/v1/products/p1/images/i1');
    expect(bytes, Uint8List.fromList([9, 8, 7]));
  });
}
```

If `AppConfig`'s constructor differs, match whatever the existing ApiClient tests use.

- [ ] **Step 3: Run to verify failure**

Run: `cd app && flutter test test/core/network/api_client_multipart_test.dart`
Expected: FAIL, methods not defined.

- [ ] **Step 4: Implement**

In `ApiClient`, factor the header construction at the top of `_sendWithRetry` into a private `Future<Map<String, String>> _authHeaders({bool forceRefresh = false})` returning `Authorization` and `X-Store-ID`, then add:

```dart
Future<dynamic> postMultipart(
  String path, {
  required String fieldName,
  required List<int> bytes,
  required String filename,
  String contentType = 'image/jpeg',
  bool isRetry = false,
}) async {
  final headers = await _authHeaders(forceRefresh: isRetry);
  final request = http.MultipartRequest('POST', _buildUri(path, null))
    ..headers.addAll(headers)
    ..files.add(
      http.MultipartFile.fromBytes(
        fieldName,
        bytes,
        filename: filename,
        contentType: MediaType.parse(contentType),
      ),
    );
  final response = await _sendRaw(request);
  if (response.statusCode == 401 && !isRetry) {
    return postMultipart(
      path,
      fieldName: fieldName,
      bytes: bytes,
      filename: filename,
      contentType: contentType,
      isRetry: true,
    );
  }
  return _decodeOrThrow(response);
}

Future<Uint8List> getBytes(
  String path, {
  Map<String, String>? queryParams,
  bool isRetry = false,
}) async {
  final headers = await _authHeaders(forceRefresh: isRetry);
  final request = http.Request('GET', _buildUri(path, queryParams))
    ..headers.addAll(headers);
  final response = await _sendRaw(request);
  if (response.statusCode == 401 && !isRetry) {
    return getBytes(path, queryParams: queryParams, isRetry: true);
  }
  if (response.statusCode >= 200 && response.statusCode < 300) {
    return response.bodyBytes;
  }
  _handleErrorResponse(response);
  throw const UnexpectedServerException('Unreachable');
}
```

`_sendRaw(http.BaseRequest)` wraps `_httpClient.send(...).timeout(timeout)` plus `Response.fromStream` with the same `SocketException`/`ClientException`/`TimeoutException` mapping used in `_sendWithRetry`; `_decodeOrThrow(response)` is the existing 2xx JSON decode (204/empty → `null`) followed by `_handleErrorResponse`. Extract them from the existing method rather than duplicating, then make `_sendWithRetry` use them. Add `import 'dart:typed_data';` and `import 'package:http_parser/http_parser.dart';` (add `http_parser` to `pubspec.yaml` if it is not already a direct dependency).

- [ ] **Step 5: Run to verify pass, run existing client tests**

Run: `cd app && flutter test test/core/network`
Expected: PASS.

- [ ] **Step 6: Analyze and commit**

```bash
cd app && flutter analyze lib/core/network test/core/network
git add lib/core/network/api_client.dart test/core/network pubspec.yaml pubspec.lock
git commit -m "feat(app): multipart upload and binary GET in ApiClient"
```

---

### Task 7: Product image domain and repository

**Files:**
- Create: `store/app/lib/features/inventory/domain/product_image.dart`, `store/app/lib/features/inventory/data/product_image_repository.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Test: `store/app/test/features/inventory/data/product_image_repository_test.dart`

**Interfaces:**
- Consumes: `ApiClient.postMultipart`, `ApiClient.getBytes`, existing `ApiClient.get/put/delete`.
- Produces:

```dart
final class ProductImageInfo {
  const ProductImageInfo({required this.id, required this.productId, required this.position});
  final String id;
  final String productId;
  final int position;
  factory ProductImageInfo.fromJson(Map<String, dynamic> json);
}

abstract interface class ProductImageRepository {
  Future<List<ProductImageInfo>> list(String productId);
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes);
  Future<Uint8List> fetch(String productId, String imageId, {bool thumbnail = true});
  Future<List<ProductImageInfo>> reorder(String productId, List<String> orderedIds);
  Future<void> delete(String productId, String imageId);
}

final productImageRepositoryProvider = Provider<ProductImageRepository>(...);
```

- [ ] **Step 1: Write the failing test**

Create `store/app/test/features/inventory/data/product_image_repository_test.dart`, building a `RemoteProductImageRepository` over an `ApiClient` backed by `MockClient`, mirroring `remote_product_repository_test.dart` in the same folder for setup. Assert:

```dart
test('list parses items ordered by position', () async { /* GET /images → {'items':[...]} */ });
test('upload posts multipart and returns the created info', () async { /* 201 body → ProductImageInfo */ });
test('upload surfaces the 5-photo cap as a ConflictException-like AppException', () async {
  // 409 {'error': {'code': 'image_limit_reached', 'message': '...'}}
  // expect(() => repo.upload('p1', bytes), throwsA(isA<AppException>()));
});
test('fetch requests size=thumb by default and size=full when asked', () async { /* inspect request.url.queryParameters['size'] */ });
test('reorder PUTs the ordered ids', () async { /* body {'image_ids': [...]} */ });
test('delete issues DELETE and accepts 204', () async {});
```

Write each test body fully using `MockClient`, copying the construction helper from the existing remote repository test.

- [ ] **Step 2: Run to verify failure**

Run: `cd app && flutter test test/features/inventory/data/product_image_repository_test.dart`
Expected: FAIL, files missing.

- [ ] **Step 3: Implement the value object**

Create `store/app/lib/features/inventory/domain/product_image.dart`:

```dart
final class ProductImageInfo {
  const ProductImageInfo({
    required this.id,
    required this.productId,
    required this.position,
  });

  final String id;
  final String productId;
  final int position;

  factory ProductImageInfo.fromJson(Map<String, dynamic> json) {
    return ProductImageInfo(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      position: json['position'] as int,
    );
  }
}
```

- [ ] **Step 4: Implement the repository**

Create `store/app/lib/features/inventory/data/product_image_repository.dart`:

```dart
import 'dart:typed_data';

import 'package:app/core/network/api_client.dart';
import 'package:app/features/inventory/domain/product_image.dart';

abstract interface class ProductImageRepository {
  Future<List<ProductImageInfo>> list(String productId);
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes);
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  });
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  );
  Future<void> delete(String productId, String imageId);
}

final class RemoteProductImageRepository implements ProductImageRepository {
  RemoteProductImageRepository({required this.apiClient});

  final ApiClient apiClient;

  String _base(String productId) => '/api/v1/products/$productId/images';

  List<ProductImageInfo> _items(dynamic json) {
    final items = (json as Map<String, dynamic>)['items'] as List<dynamic>;
    return items
        .map((e) => ProductImageInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<ProductImageInfo>> list(String productId) async =>
      _items(await apiClient.get(_base(productId)));

  @override
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes) async {
    final json = await apiClient.postMultipart(
      _base(productId),
      fieldName: 'file',
      bytes: jpegBytes,
      filename: 'photo.jpg',
    );
    return ProductImageInfo.fromJson(json as Map<String, dynamic>);
  }

  @override
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  }) {
    return apiClient.getBytes(
      '${_base(productId)}/$imageId',
      queryParams: {'size': thumbnail ? 'thumb' : 'full'},
    );
  }

  @override
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  ) async => _items(
    await apiClient.put(
      '${_base(productId)}/order',
      body: {'image_ids': orderedIds},
    ),
  );

  @override
  Future<void> delete(String productId, String imageId) async {
    await apiClient.delete('${_base(productId)}/$imageId');
  }
}
```

- [ ] **Step 5: Provider**

In `store/app/lib/core/providers/repository_providers.dart`, add next to the other repository providers (use whichever provider the file already exposes for the `ApiClient`; find it by `grep -n "ApiClient" lib/core/providers/repository_providers.dart`):

```dart
final productImageRepositoryProvider = Provider<ProductImageRepository>((ref) {
  return RemoteProductImageRepository(apiClient: ref.watch(apiClientProvider));
});
```

- [ ] **Step 6: Run to verify pass, analyze, commit**

```bash
cd app && flutter test test/features/inventory/data/product_image_repository_test.dart && flutter analyze lib/features/inventory lib/core
git add lib/features/inventory/domain/product_image.dart lib/features/inventory/data/product_image_repository.dart lib/core/providers/repository_providers.dart test/features/inventory/data/product_image_repository_test.dart
git commit -m "feat(app): product image repository"
```

---

### Task 8: On-device quality checks and upload preparation

**Files:**
- Modify: `store/app/pubspec.yaml`
- Create: `store/app/lib/features/inventory/application/photo_quality.dart`
- Test: `store/app/test/features/inventory/application/photo_quality_test.dart`

**Interfaces:**
- Produces:

```dart
enum PhotoIssue { blurry, tooDark, tooBright }

final class PhotoAssessment {
  const PhotoAssessment(this.issues);
  final Set<PhotoIssue> issues;
  bool get isAcceptable => issues.isEmpty;
}

PhotoAssessment assessPhoto(Uint8List bytes);          // pure, synchronous
Uint8List preparePhotoForUpload(Uint8List bytes);      // <=1024px long edge, JPEG q85
```

- [ ] **Step 1: Add the dependency**

```bash
cd app && flutter pub add image
```

- [ ] **Step 2: Write the failing tests**

Create `store/app/test/features/inventory/application/photo_quality_test.dart`:

```dart
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:app/features/inventory/application/photo_quality.dart';

Uint8List _jpg(img.Image image) =>
    Uint8List.fromList(img.encodeJpg(image, quality: 95));

img.Image _checkerboard(int size, int cell) {
  final image = img.Image(width: size, height: size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final on = ((x ~/ cell) + (y ~/ cell)).isEven;
      image.setPixelRgb(x, y, on ? 230 : 40, on ? 230 : 40, on ? 230 : 40);
    }
  }
  return image;
}

void main() {
  test('sharp, well-lit photo is acceptable', () {
    final result = assessPhoto(_jpg(_checkerboard(400, 8)));
    expect(result.isAcceptable, isTrue);
  });

  test('flat grey photo is flagged blurry', () {
    final flat = img.Image(width: 400, height: 400)
      ..clear(img.ColorRgb8(128, 128, 128));
    expect(assessPhoto(_jpg(flat)).issues, contains(PhotoIssue.blurry));
  });

  test('very dark photo is flagged too dark', () {
    final dark = _checkerboard(400, 8);
    for (final p in dark) {
      p
        ..r = p.r ~/ 10
        ..g = p.g ~/ 10
        ..b = p.b ~/ 10;
    }
    expect(assessPhoto(_jpg(dark)).issues, contains(PhotoIssue.tooDark));
  });

  test('undecodable bytes are reported as blurry, not thrown', () {
    expect(
      assessPhoto(Uint8List.fromList([1, 2, 3])).issues,
      contains(PhotoIssue.blurry),
    );
  });

  test('prepare shrinks to 1024 on the long edge as JPEG', () {
    final big = img.Image(width: 3000, height: 2000)
      ..clear(img.ColorRgb8(10, 200, 10));
    final out = img.decodeJpg(preparePhotoForUpload(_jpg(big)))!;
    expect(out.width, 1024);
    expect(out.height, lessThan(1024));
  });
}
```

- [ ] **Step 3: Run to verify failure**

Run: `cd app && flutter test test/features/inventory/application/photo_quality_test.dart`
Expected: FAIL, file missing.

- [ ] **Step 4: Implement**

Create `store/app/lib/features/inventory/application/photo_quality.dart`:

```dart
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

enum PhotoIssue { blurry, tooDark, tooBright }

final class PhotoAssessment {
  const PhotoAssessment(this.issues);

  final Set<PhotoIssue> issues;

  bool get isAcceptable => issues.isEmpty;
}

const _analysisEdge = 256;
const _blurVarianceThreshold = 60.0;
const _darkMean = 45.0;
const _brightMean = 225.0;
const _uploadEdge = 1024;

PhotoAssessment assessPhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const PhotoAssessment({PhotoIssue.blurry});

  final small = decoded.width >= decoded.height
      ? img.copyResize(decoded, width: _analysisEdge)
      : img.copyResize(decoded, height: _analysisEdge);
  final gray = img.grayscale(small);
  final w = gray.width;
  final h = gray.height;

  double lum(int x, int y) => gray.getPixel(x, y).r.toDouble();

  var sum = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      sum += lum(x, y);
    }
  }
  final mean = sum / (w * h);

  // Variance of the Laplacian: low variance means few edges, i.e. blur.
  var lapSum = 0.0;
  var lapSqSum = 0.0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final v =
          4 * lum(x, y) -
          lum(x - 1, y) -
          lum(x + 1, y) -
          lum(x, y - 1) -
          lum(x, y + 1);
      lapSum += v;
      lapSqSum += v * v;
      n++;
    }
  }
  final lapMean = lapSum / n;
  final variance = lapSqSum / n - lapMean * lapMean;

  return PhotoAssessment({
    if (variance < _blurVarianceThreshold) PhotoIssue.blurry,
    if (mean < _darkMean) PhotoIssue.tooDark,
    if (mean > _brightMean) PhotoIssue.tooBright,
  });
}

Uint8List preparePhotoForUpload(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  final oriented = img.bakeOrientation(decoded);
  final longEdge = math.max(oriented.width, oriented.height);
  final resized = longEdge <= _uploadEdge
      ? oriented
      : (oriented.width >= oriented.height
            ? img.copyResize(oriented, width: _uploadEdge)
            : img.copyResize(oriented, height: _uploadEdge));
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}
```

- [ ] **Step 5: Run to verify pass**

Run: `cd app && flutter test test/features/inventory/application/photo_quality_test.dart`
Expected: all PASS. If the sharp-photo threshold test flakes on a real device JPEG, adjust `_blurVarianceThreshold` and keep the test green with the synthetic checkerboard; record the final value in the spec's quality-check section.

- [ ] **Step 6: Analyze and commit**

```bash
cd app && flutter analyze lib/features/inventory/application test/features/inventory/application
git add pubspec.yaml pubspec.lock lib/features/inventory/application/photo_quality.dart test/features/inventory/application/photo_quality_test.dart
git commit -m "feat(app): on-device photo quality checks and upload preparation"
```

---

### Task 9: Photos controller and Photos section in the product form

**Files:**
- Create: `store/app/lib/features/inventory/application/product_photos_controller.dart`, `store/app/lib/features/inventory/presentation/product_form/product_photos_section.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`, `store/app/lib/features/inventory/presentation/product_form_page.dart`
- Test: `store/app/test/features/inventory/application/product_photos_controller_test.dart`, `store/app/test/features/inventory/presentation/product_form/product_photos_section_test.dart`

**Interfaces:**
- Consumes: `ProductImageRepository`, `assessPhoto`, `preparePhotoForUpload`, `ProductImageInfo`.
- Produces:

```dart
enum PhotoSlotStatus { pending, uploading, uploaded, failed }

final class PhotoSlot {
  PhotoSlot({required this.status, this.bytes, this.info});
  final PhotoSlotStatus status;
  final Uint8List? bytes;            // local bytes while pending/failed/uploading
  final ProductImageInfo? info;      // set once uploaded
}

class ProductPhotosController extends ChangeNotifier {
  ProductPhotosController({required ProductImageRepository repository, String? productId});
  static const maxPhotos = 5;
  List<PhotoSlot> get slots;
  bool get canAdd;                                   // slots.length < maxPhotos
  Future<void> load();                               // existing product: fetch list
  Future<void> add(Uint8List original);              // existing product -> upload now; new -> pending
  Future<void> uploadPending(String productId);      // after first save; never throws
  Future<void> retry(int index);
  Future<void> remove(int index);                    // uploaded -> repository.delete
  bool get hasFailures;
}

typedef PhotoCapture = Future<Uint8List?> Function({required bool camera});
final photoCaptureProvider = Provider<PhotoCapture?>((ref) => null);
```

`photoCaptureProvider` returns `null` by default so tests and non-camera platforms render no capture button; the app entry point overrides it with an `ImagePicker`-backed implementation (see Step 6).

- [ ] **Step 1: Write the failing controller tests**

Create `store/app/test/features/inventory/application/product_photos_controller_test.dart` using a `FakeProductImageRepository` defined in the test file (records calls, can be told to throw). Cover:

```dart
test('new product: add keeps photo pending and does not call the repository');
test('uploadPending uploads in order and marks slots uploaded');
test('failed upload leaves a failed slot and uploadPending does not throw');
test('retry re-uploads a failed slot and succeeds');
test('canAdd is false at five slots');
test('existing product: add uploads immediately');
test('remove on an uploaded slot calls delete; on a pending slot it does not');
test('a 409 image_limit_reached upload marks the slot failed, not crash');
```

Write full bodies. Use `preparePhotoForUpload`-compatible bytes (a small valid JPEG from `package:image`), because `add` runs the preparation step.

- [ ] **Step 2: Run to verify failure**

Run: `cd app && flutter test test/features/inventory/application/product_photos_controller_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement the controller**

Create `store/app/lib/features/inventory/application/product_photos_controller.dart` implementing exactly the interface above. Rules:

- `add`: ignore when `!canAdd`; `prepared = preparePhotoForUpload(original)`; create a slot `pending`; if `productId != null`, immediately `_upload(slotIndex)`.
- `_upload`: set `uploading`, notify; `try { info = await repository.upload(productId!, slot.bytes!); slot → uploaded(info, bytes dropped) } on Object { slot → failed }`; always `notifyListeners()`.
- `uploadPending(productId)`: store `productId`, iterate slots in order, `await _upload` for each `pending`/`failed`; wrap in try/catch so it never throws.
- `remove`: if the slot is `uploaded`, `await repository.delete(...)` (on failure keep the slot and rethrow nothing; set a `lastError` string), else just remove locally.
- `load`: `repository.list(productId)` → `uploaded` slots ordered by `position`.

- [ ] **Step 4: Run controller tests to verify pass**

Run: `cd app && flutter test test/features/inventory/application/product_photos_controller_test.dart`
Expected: PASS.

- [ ] **Step 5: Write the failing widget tests**

Create `store/app/test/features/inventory/presentation/product_form/product_photos_section_test.dart` with a fake repository and a `photoCaptureProvider` override that returns a fixed JPEG. Cover:

```dart
testWidgets('shows an Add photo tile when editable and under the cap');
testWidgets('hides the Add photo tile at five photos');
testWidgets('is read-only without catalog.write: thumbnails, no add or delete');
testWidgets('blurry photo shows a retake warning with a Use anyway action');
testWidgets('Use anyway adds the photo');
testWidgets('failed upload shows "not uploaded, retry" and retry succeeds');
testWidgets('delete asks for confirmation before removing an uploaded photo');
```

Use `ValueKey`s defined in the section file: `addProductPhotoKey`, `retryProductPhotoKey`, `deleteProductPhotoKey`, `useAnywayPhotoKey`.

- [ ] **Step 6: Implement the section and provider**

Create `store/app/lib/features/inventory/presentation/product_form/product_photos_section.dart`:

- `ProductPhotosSection({required ProductPhotosController controller, required bool canWrite})` — a `ListenableBuilder` over the controller rendering a horizontal row of 72×72 rounded thumbnails (`Image.memory` for local bytes; for uploaded slots a `FutureBuilder` over `repository.fetch(..., thumbnail: true)` kept in a `Map<String, Future<Uint8List>>` cache so rebuilds do not refetch).
- Title "Photos", subtitle "Pack front, filling the frame, plain background if you can." Optional section, no required marker.
- "Add photo" tile (key `addProductPhotoKey`) only when `canWrite && controller.canAdd` and `photoCaptureProvider` is non-null. Tapping opens a bottom sheet "Take photo" / "Choose from gallery" calling `capture(camera: true/false)`; on bytes, run `assessPhoto`; if not acceptable show a dialog "Photo looks blurry/dark/bright" with **Retake** and **Use anyway** (`useAnywayPhotoKey`), then `controller.add(bytes)`.
- Per-slot overlay: `failed` shows a retry icon button (`retryProductPhotoKey`) with text "Not uploaded, retry"; `uploading` shows a small progress indicator; a delete icon (`deleteProductPhotoKey`) when `canWrite`, which confirms with an `AlertDialog` ("Delete this photo?") before `controller.remove(index)`.
- Camera permission denied: the capture callback throws; catch and show a `SnackBar` "Camera not available. Choose from gallery instead."

In `repository_providers.dart` add:

```dart
typedef PhotoCapture = Future<Uint8List?> Function({required bool camera});

/// Null when the platform cannot capture; the app entry point overrides it.
final photoCaptureProvider = Provider<PhotoCapture?>((ref) => null);
```

Wire the real implementation where `ProviderScope` overrides are built (find with `grep -rn "ProviderScope" app/lib`): use `ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 2048)` and return `await file?.readAsBytes()`.

- [ ] **Step 7: Mount in the product form**

In `store/app/lib/features/inventory/presentation/product_form_page.dart`:

1. In `_ProductFormPageState`, create a `late final ProductPhotosController _photos` in `initState` using `ref.read(productImageRepositoryProvider)` and `productId: _currentProduct?.id`; if editing, `unawaited(_photos.load())`. Dispose it in `dispose`.
2. Render `ProductPhotosSection(controller: _photos, canWrite: <catalog.write>)` between the identity fields and the stock-basis step. Read the permission the same way `inventory_page.dart:145` does (`currentStore?.can('catalog.write')`).
3. In `_save`, after a **successful create** returns the new product, call `await _photos.uploadPending(created.id)` before popping; ignore its result (it never throws). If `_photos.hasFailures`, show a `SnackBar` "Product saved. Some photos did not upload; open the product to retry."
4. Photos must not participate in `hasSameValuesAs` / discard-changes detection beyond a pending-photo count (a form with only photos taken should still prompt before discard); add `|| _photos.slots.any((s) => s.status == PhotoSlotStatus.pending)` to `_hasUnsavedChanges`.

- [ ] **Step 8: Run to verify pass**

Run: `cd app && flutter test test/features/inventory/presentation/product_form test/features/inventory/application`
Expected: PASS. Then `flutter test test/features/inventory/presentation/product_form_page_test.dart` still PASS (override `photoCaptureProvider` is null by default, so the Add tile is absent there).

- [ ] **Step 9: Analyze and commit**

```bash
cd app && flutter analyze lib test
git add lib/features/inventory lib/core/providers/repository_providers.dart test/features/inventory
git commit -m "feat(app): Photos section in the product form"
```

---

### Task 10: Thumbnail in the product list

**Files:**
- Modify: `store/app/lib/features/inventory/domain/product.dart`, `store/app/lib/features/inventory/data/remote_product_repository.dart`, `store/app/lib/features/inventory/presentation/inventory_page.dart`
- Test: `store/app/test/features/inventory/data/remote_product_repository_test.dart`, `store/app/test/features/inventory/presentation/inventory_page_test.dart`

**Interfaces:**
- Consumes: `ProductResponse.primary_image_id`, `image_count` (Task 5), `ProductImageRepository.fetch` (Task 7).
- Produces: `Product.primaryImageId` (`String?`) and `Product.imageCount` (`int`, default 0).

- [ ] **Step 1: Write the failing tests**

In `remote_product_repository_test.dart` add a test that a product JSON containing `"primary_image_id": "img-1", "image_count": 2` maps to `product.primaryImageId == 'img-1'` and `product.imageCount == 2`, and that a JSON without the keys maps to `null` and `0`. In `inventory_page_test.dart` add a test that a product with a `primaryImageId` renders an `Image` in its tile and one without renders the existing fallback leading widget.

- [ ] **Step 2: Run to verify failure**

Run: `cd app && flutter test test/features/inventory/data/remote_product_repository_test.dart test/features/inventory/presentation/inventory_page_test.dart`
Expected: the new tests FAIL.

- [ ] **Step 3: Add the fields**

Add `primaryImageId` and `imageCount` (with `imageCount` defaulting to `0` in the constructor) to `Product` in `product.dart`, include both in `copyWith`/equality if the class has them, and map `json['primary_image_id'] as String?` and `(json['image_count'] as int?) ?? 0` in `_mapProductFromJson` in `remote_product_repository.dart` (near line 440 where `imagePath: null` is set).

- [ ] **Step 4: Render the thumbnail**

In `_ProductTile` (`inventory_page.dart:487`), when `product.primaryImageId != null`, use as the `ListTile.leading` a 48×48 `ClipRRect` containing a `FutureBuilder<Uint8List>` over `ref.read(productImageRepositoryProvider).fetch(product.id, product.primaryImageId!)` rendered with `Image.memory(fit: BoxFit.cover)`, falling back to the existing leading widget on error. `_ProductTile` is a `StatelessWidget`; convert it to a `ConsumerWidget` (or pass the repository in) and cache the future per tile id so scrolling does not refetch.

- [ ] **Step 5: Run to verify pass, then the whole app suite**

Run: `cd app && flutter test`
Expected: PASS.

- [ ] **Step 6: Analyze and commit**

```bash
cd app && flutter analyze
git add lib/features/inventory test/features/inventory
git commit -m "feat(app): show primary photo thumbnail in the product list"
```

---

### Task 11: Verification and graph refresh

**Files:**
- Modify: `docs/inventory/specs/2026-10-14-product-images-design.md` (quality threshold value only, if Task 8 changed it)

- [ ] **Step 1: Full backend suite and static checks**

Run: `cd backend && .venv/bin/pytest -q && .venv/bin/ruff check src tests && .venv/bin/mypy src`
Expected: all PASS, no lint or type errors.

- [ ] **Step 2: Full app suite and analysis**

Run: `cd app && flutter test && flutter analyze`
Expected: all PASS, no analyzer issues.

- [ ] **Step 3: Manual smoke test**

With the backend running (`docker compose up -d` then `.venv/bin/uvicorn src.main:app`) and the app on a device or emulator: add a new product with 2 photos, save, reopen, confirm 2 thumbnails; delete one; confirm the list thumbnail shows the first photo; turn off the network, add a photo to an existing product and confirm "Not uploaded, retry", then retry online.

- [ ] **Step 4: Refresh the knowledge graph**

Run: `graphify update .` from the repo root (AST-only, per `AGENTS.md`).

- [ ] **Step 5: Commit any final doc adjustments**

```bash
git add -A docs/inventory/specs/2026-10-14-product-images-design.md
git commit -m "docs(inventory): record final photo quality threshold" || true
```

---

## Self-Review

**Spec coverage**
- Table, constraints, cascade, no tag, hard delete → Task 1, 4.
- Five endpoints, permissions, error table → Tasks 3, 4 (`422 invalid_image`, `409 image_limit_reached`, idempotent duplicate `200`, cross-store `404`, delete `204`).
- Re-encode, metadata strip, thumbnail, limits → Task 2.
- Inactive product images not served → Task 3 test.
- `primary_image_id` / `image_count` → Task 5, 10.
- Capture flow, quality warnings with "Use anyway", resize to 1024 → Tasks 8, 9.
- New product uploads after save; existing uploads immediately; failure never blocks save; retry → Task 9.
- Read-only without `catalog.write`, camera-denied fallback → Task 9.
- List thumbnail → Task 10.
- Infrastructure: spec lists the `pgvector` image change in `docker-compose.yml`; the spec itself says A does not require it, so it is deliberately **not** in this plan and belongs to sub-project B.

**Placeholder scan:** Task 4's last test and Task 9 Step 1/5 list test names with the instruction to write full bodies; each states the exact assertions required. The cashier 403 test in Task 4 uses the join-code and approve flow copied from `tests/test_store_access_and_rbac.py`.

**Type consistency:** `ProductImageInfo`, `ProductImageRepository` methods (`list`, `upload`, `fetch`, `reorder`, `delete`), `PhotoSlot`, `PhotoSlotStatus`, `ProductPhotosController` methods, `assessPhoto`, `preparePhotoForUpload` and the backend `ProductImageService` method names are used identically across tasks.

**Open points surfaced for the reviewer**
1. The legacy single-photo control (`selectedImagePath`) is left in place and disabled; removing it is a follow-up.
2. Task 8's blur threshold (`60.0`) is a starting value and must be tuned on real shop photos.
3. `GET` image responses use `Cache-Control: private, max-age=3600`; once a photo is deleted a stale cached copy can survive for up to an hour on a device.
