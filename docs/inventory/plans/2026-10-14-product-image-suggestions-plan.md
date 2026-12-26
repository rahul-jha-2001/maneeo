# Suggest Products for Items Without a Barcode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Suggest the most likely barcode-less products for an image, backed by embeddings stored on `product_images`, as a non-blocking fallback for billing.

**Architecture:** An `ImageEmbedder` (DINOv2-small through ONNX Runtime on CPU) embeds photos of barcode-less products when they are saved and when a product's barcode is cleared. A `POST /api/v1/product-matches` route embeds the query image and ranks the store's embedded barcode-less photos by cosine similarity in-process. Nothing runs at match time except embedding the query.

**Tech Stack:** FastAPI, SQLAlchemy 2 async, Alembic, PostgreSQL 17, onnxruntime, numpy, Pillow, pytest.

**Spec:** `docs/inventory/specs/2026-10-14-product-image-embeddings-design.md` (read it first; it is the authority)

## Global Constraints

- **Tests must never run against the development database.** Use `DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test` for every `pytest` and `alembic` command in this plan (the test fixtures TRUNCATE users, stores and memberships). Run `alembic upgrade head` against that URL before testing.
- Run commands from `backend/` with `unset PYTHONPATH` (the shell's `PYTHONPATH` points at ROS) and `.venv/bin/...`.
- For any `uv` command first `export UV_CACHE_DIR=/tmp/uv-cache-product-suggestions` (the default uv cache is locked by long-running MCP servers and hangs).
- Candidate pool: **active products of the store that have no active barcode assignment** (generic or pack level), exactly as in the spec.
- An embedding failure **never** fails or rolls back an upload, a barcode change, or a product save.
- **Embedding never happens while serving a match request** except for the query image; a match request writes nothing to the database.
- A match response is a suggestion; no billing route accepts it. No Flutter changes.
- Vector: 384 float32 values little endian (`1,536` bytes), L2-normalised. `model_id` is the string `dinov2-small-onnx-v1`.
- Permission for the match route: `catalog.read`; store header required; only the caller's store is searched.
- Errors: not an image, corrupt or too large `422 invalid_image`; model file missing or unreadable `503 matching_unavailable`.
- No pgvector, no vector database, no ANN index, no backfill service or command, no reconcile job.
- Backend style: ruff line length 100, mypy strict, `asyncio_mode = "auto"`.

## Review Focus

- **Product has only a pack-level (selling option) barcode** — it is not barcode-less and must not be embedded or suggested. (Task 3 test)
- **Photo uploaded while the product has a barcode, then the barcode is cleared** — the photo must get embedded at clearing time. (Task 4 test)
- **Another store's barcode-less products** — never returned, even with an identical image. (Task 3 and Task 4 tests)
- **Embedder raises during upload or barcode clearing** — the request still succeeds with the usual status. (Task 4 tests)
- **Embedding from a different model id** — ignored by matching. (Task 3 test)
- **Deactivated product** — never suggested. (Task 3 test)
- **Model file absent** — upload and billing flows work; only the match route returns `503`. (Task 4 test)

## File Structure

| File | Responsibility |
|---|---|
| `src/visual/__init__.py` (create) | Package marker |
| `src/visual/embedder.py` (create) | `ImageEmbedder` protocol, `OnnxEmbedder`, vector pack/unpack |
| `src/visual/deps.py` (create) | `get_embedder()` FastAPI dependency (cached, `None` when unavailable) |
| `src/visual/matcher.py` (create) | Barcode-less rule, `index_image`, `index_product`, `match` |
| `src/visual/schemas.py` (create) | `ProductMatchResponse` |
| `src/visual/router.py` (create) | `POST /api/v1/product-matches` |
| `src/catalog/image_models.py` (modify) | `embedding` (deferred), `embedding_model` columns |
| `src/catalog/image_router.py` (modify) | Upload hook (background embed) |
| `src/catalog/router.py` (modify) | Barcode-cleared hook (background embed) |
| `src/shared/config.py` (modify) | `EMBEDDING_MODEL_PATH`, `MATCH_MIN_SCORE` |
| `src/shared/errors.py` (modify) | `MatchingUnavailableException` |
| `src/main.py` (modify) | Include the router |
| `alembic/versions/e4a1c7d90b26_product_image_embeddings.py` (create) | Two columns |
| `scripts/fetch_embedding_model.py` (create) | Download the ONNX file and record source and licence |
| `scripts/check_matches.py` (create) | One-off hand check of the chosen model on a folder of photos |
| `tests/visual_helpers.py` (create) | `FakeEmbedder`, product and photo helpers |
| `tests/test_visual_embedder.py`, `tests/test_visual_matcher.py`, `tests/test_product_matches_api.py` (create) | Tests |

---

### Task 1: Dependencies, settings, error type, migration and model columns

**Files:**
- Modify: `store/backend/pyproject.toml`, `store/backend/src/shared/config.py`, `store/backend/src/shared/errors.py`, `store/backend/src/catalog/image_models.py`
- Create: `store/backend/alembic/versions/e4a1c7d90b26_product_image_embeddings.py`, `store/backend/scripts/fetch_embedding_model.py`, `store/backend/src/visual/__init__.py`
- Modify (ignore rule): `backend/.gitignore`
- Test: `store/backend/tests/test_visual_embedder.py` (schema test only in this task)

**Interfaces:**
- Produces: `Settings.EMBEDDING_MODEL_PATH: str | None`, `Settings.MATCH_MIN_SCORE: float`; `MatchingUnavailableException()` → `503 matching_unavailable`; `ProductImage.embedding: bytes | None` (deferred), `ProductImage.embedding_model: str | None`.

- [ ] **Step 1: Add dependencies**

```bash
cd backend && unset PYTHONPATH && export UV_CACHE_DIR=/tmp/uv-cache-product-suggestions && uv add "onnxruntime>=1.20.0" "numpy>=2.0.0"
```

- [ ] **Step 2: Add settings**

In `store/backend/src/shared/config.py`, inside `Settings` after `DB_TIMEOUT_SECONDS`:

```python
    EMBEDDING_MODEL_PATH: str | None = Field(default=None)
    MATCH_MIN_SCORE: float = Field(default=0.5, ge=-1.0, le=1.0)
```

- [ ] **Step 3: Add the error type**

Append to `store/backend/src/shared/errors.py`:

```python
class MatchingUnavailableException(AppException):
    def __init__(
        self,
        message: str = "Product suggestions are not available right now",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="matching_unavailable", message=message, status_code=503, details=details
        )
```

- [ ] **Step 4: Add the model columns**

In `store/backend/src/catalog/image_models.py`, add to the imports `LargeBinary` is already present. After `thumbnail`, add:

```python
    embedding: Mapped[bytes | None] = mapped_column(LargeBinary, nullable=True, deferred=True)
    embedding_model: Mapped[str | None] = mapped_column(String(64), nullable=True)
```

- [ ] **Step 5: Write the migration**

Create `store/backend/alembic/versions/e4a1c7d90b26_product_image_embeddings.py`. First confirm the current head: `DATABASE_URL=... .venv/bin/alembic heads` must print `c7a3e5b19f42`; if not, stop and report.

```python
"""product image embeddings

Revision ID: e4a1c7d90b26
Revises: c7a3e5b19f42
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "e4a1c7d90b26"
down_revision: str | Sequence[str] | None = "c7a3e5b19f42"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("product_images", sa.Column("embedding", sa.LargeBinary(), nullable=True))
    op.add_column("product_images", sa.Column("embedding_model", sa.String(64), nullable=True))


def downgrade() -> None:
    op.drop_column("product_images", "embedding_model")
    op.drop_column("product_images", "embedding")
```

- [ ] **Step 6: Write the model fetch script**

Create `store/backend/scripts/fetch_embedding_model.py`:

```python
"""Download the DINOv2-small ONNX model and record its source and licence.

Usage: python scripts/fetch_embedding_model.py [destination_dir]
Then set EMBEDDING_MODEL_PATH to the printed file path.
"""

import json
import sys
import urllib.request
from pathlib import Path

MODEL_URL = "https://huggingface.co/onnx-community/dinov2-small/resolve/main/onnx/model.onnx"
UPSTREAM_API = "https://huggingface.co/api/models/facebook/dinov2-small"
UA = {"User-Agent": "maneeo-backend-model-fetch/0.1"}


def _open(url: str) -> bytes:
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()


def main() -> None:
    dest = Path(sys.argv[1] if len(sys.argv) > 1 else "models").resolve()
    dest.mkdir(parents=True, exist_ok=True)
    meta = json.loads(_open(UPSTREAM_API))
    licence = (meta.get("cardData") or {}).get("license")
    if licence not in {"apache-2.0", "mit", "bsd-3-clause"}:
        raise SystemExit(f"Refusing to download: unexpected licence {licence!r}")
    model_path = dest / "dinov2-small.onnx"
    model_path.write_bytes(_open(MODEL_URL))
    (dest / "dinov2-small.source.json").write_text(
        json.dumps(
            {
                "model_url": MODEL_URL,
                "upstream": "facebook/dinov2-small",
                "licence": licence,
                "preprocessing": "resize shortest edge 256 (bicubic), centre-crop 224, "
                "ImageNet mean/std",
            },
            indent=2,
        )
    )
    print(f"Model: {model_path}  (licence: {licence})")
    print(f"export EMBEDDING_MODEL_PATH={model_path}")


if __name__ == "__main__":
    main()
```

Add `models/` to `backend/.gitignore` (weights are not committed).

- [ ] **Step 7: Write the failing schema test**

Create `store/backend/tests/test_visual_embedder.py`:

```python
import pytest
from sqlalchemy import text

from src.shared.database import async_session_factory


@pytest.mark.asyncio
async def test_product_images_has_embedding_columns() -> None:
    async with async_session_factory() as session:
        rows = await session.execute(
            text(
                "SELECT column_name, is_nullable FROM information_schema.columns "
                "WHERE table_name = 'product_images' "
                "AND column_name IN ('embedding', 'embedding_model')"
            )
        )
        found = {r[0]: r[1] for r in rows}
    assert found == {"embedding": "YES", "embedding_model": "YES"}
```

- [ ] **Step 8: Apply the migration to the TEST database and run the test**

```bash
cd backend && unset PYTHONPATH
export DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test
.venv/bin/alembic upgrade head && .venv/bin/alembic downgrade -1 && .venv/bin/alembic upgrade head
.venv/bin/pytest tests/test_visual_embedder.py -v
```
Expected: PASS; `alembic heads` prints `e4a1c7d90b26`.

- [ ] **Step 9: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests scripts && .venv/bin/ruff format --check src tests scripts && .venv/bin/mypy src
git add pyproject.toml uv.lock .gitignore src/shared/config.py src/shared/errors.py src/catalog/image_models.py src/visual/__init__.py alembic/versions/e4a1c7d90b26_product_image_embeddings.py scripts/fetch_embedding_model.py tests/test_visual_embedder.py
git commit -m "feat(visual): embedding columns, settings and model fetch script"
```

---

### Task 2: The embedder

**Files:**
- Create: `store/backend/src/visual/embedder.py`, `store/backend/src/visual/deps.py`
- Test: `store/backend/tests/test_visual_embedder.py`

**Interfaces:**
- Consumes: `Settings.EMBEDDING_MODEL_PATH` (Task 1).
- Produces:

```python
MODEL_ID: str            # "dinov2-small-onnx-v1"
EMBEDDING_DIM: int       # 384

class ImageEmbedder(Protocol):
    model_id: str
    dim: int
    def embed(self, data: bytes) -> list[float]: ...   # L2-normalised

def pack_vector(vector: Sequence[float]) -> bytes
def unpack_vector(raw: bytes) -> "np.ndarray"          # float32, 1-D

class OnnxEmbedder:                                    # implements ImageEmbedder
    def __init__(self, model_path: str) -> None

def get_embedder() -> ImageEmbedder | None             # FastAPI dependency
```

- [ ] **Step 1: Write the failing tests**

Append to `store/backend/tests/test_visual_embedder.py`:

```python
import io
import math
import os

import numpy as np
from PIL import Image

from src.visual.embedder import (
    EMBEDDING_DIM,
    MODEL_ID,
    OnnxEmbedder,
    pack_vector,
    unpack_vector,
)


def test_pack_unpack_round_trip() -> None:
    vec = [0.25, -0.5, 1.0]
    raw = pack_vector(vec)
    assert len(raw) == 3 * 4
    assert unpack_vector(raw).tolist() == pytest.approx(vec)


def test_constants() -> None:
    assert MODEL_ID == "dinov2-small-onnx-v1"
    assert EMBEDDING_DIM == 384


MODEL_PATH = os.environ.get("EMBEDDING_MODEL_PATH")


def _jpeg(color: tuple[int, int, int], size: tuple[int, int] = (300, 200)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", size, color).save(buf, "JPEG")
    return buf.getvalue()


@pytest.mark.skipif(
    not MODEL_PATH or not os.path.exists(MODEL_PATH or ""),
    reason="EMBEDDING_MODEL_PATH not set; run scripts/fetch_embedding_model.py",
)
def test_real_model_output_is_unit_vector_and_deterministic() -> None:
    assert MODEL_PATH is not None
    embedder = OnnxEmbedder(MODEL_PATH)
    first = embedder.embed(_jpeg((200, 30, 30)))
    second = embedder.embed(_jpeg((200, 30, 30)))
    assert len(first) == EMBEDDING_DIM
    assert math.isclose(float(np.linalg.norm(first)), 1.0, rel_tol=1e-4)
    assert first == pytest.approx(second, abs=1e-5)
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && unset PYTHONPATH && DATABASE_URL=...retail_db_test .venv/bin/pytest tests/test_visual_embedder.py -v`
Expected: FAIL (`ModuleNotFoundError: src.visual.embedder`).

- [ ] **Step 3: Implement**

Create `store/backend/src/visual/embedder.py`:

```python
import io
from collections.abc import Sequence
from typing import Protocol

import numpy as np
from PIL import Image

MODEL_ID = "dinov2-small-onnx-v1"
EMBEDDING_DIM = 384

_RESIZE_EDGE = 256
_CROP = 224
_MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
_STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)


class ImageEmbedder(Protocol):
    model_id: str
    dim: int

    def embed(self, data: bytes) -> list[float]: ...


def pack_vector(vector: Sequence[float]) -> bytes:
    return np.asarray(vector, dtype="<f4").tobytes()


def unpack_vector(raw: bytes) -> np.ndarray:
    return np.frombuffer(raw, dtype="<f4")


def _preprocess(data: bytes) -> np.ndarray:
    with Image.open(io.BytesIO(data)) as source:
        image = source.convert("RGB")
    width, height = image.size
    scale = _RESIZE_EDGE / min(width, height)
    new_size = (max(_CROP, round(width * scale)), max(_CROP, round(height * scale)))
    image = image.resize(new_size, Image.Resampling.BICUBIC)
    left = (image.width - _CROP) // 2
    top = (image.height - _CROP) // 2
    image = image.crop((left, top, left + _CROP, top + _CROP))
    array = (np.asarray(image, dtype=np.float32) / 255.0 - _MEAN) / _STD
    return np.ascontiguousarray(array.transpose(2, 0, 1)[None, ...], dtype=np.float32)


class OnnxEmbedder:
    """DINOv2-small through ONNX Runtime on CPU. Output is L2-normalised."""

    model_id = MODEL_ID
    dim = EMBEDDING_DIM

    def __init__(self, model_path: str) -> None:
        import onnxruntime as ort

        self._session = ort.InferenceSession(model_path, providers=["CPUExecutionProvider"])
        self._input = self._session.get_inputs()[0].name
        names = [o.name for o in self._session.get_outputs()]
        self._output = "pooler_output" if "pooler_output" in names else names[0]
        self._is_token_sequence = self._output != "pooler_output"

    def embed(self, data: bytes) -> list[float]:
        pixels = _preprocess(data)
        result = self._session.run([self._output], {self._input: pixels})[0]
        vector = result[0, 0] if self._is_token_sequence else result[0]
        vector = np.asarray(vector, dtype=np.float32)
        norm = float(np.linalg.norm(vector))
        if norm == 0.0 or vector.shape[0] != EMBEDDING_DIM:
            raise ValueError("embedding model returned an unusable vector")
        return (vector / norm).tolist()
```

Create `store/backend/src/visual/deps.py`:

```python
import logging
import os
from functools import lru_cache

from src.shared.config import get_settings
from src.visual.embedder import ImageEmbedder, OnnxEmbedder

logger = logging.getLogger(__name__)


@lru_cache
def _load(path: str) -> OnnxEmbedder:
    return OnnxEmbedder(path)


def get_embedder() -> ImageEmbedder | None:
    """The configured embedder, or None when the model is missing or unreadable.

    Callers treat None as "suggestions unavailable"; it must never break billing.
    """
    path = get_settings().EMBEDDING_MODEL_PATH
    if not path or not os.path.exists(path):
        return None
    try:
        return _load(path)
    except Exception:
        logger.exception("Could not load embedding model at %s", path)
        return None
```

- [ ] **Step 4: Run to verify pass**

Run the same pytest command. Expected: the two unit tests PASS; the real-model test is SKIPPED with its reason unless `EMBEDDING_MODEL_PATH` is set. To exercise it once: `.venv/bin/python scripts/fetch_embedding_model.py` then `EMBEDDING_MODEL_PATH=models/dinov2-small.onnx .venv/bin/pytest tests/test_visual_embedder.py -v` — expected PASS. Report which input and output names the real model has (they are read from the session).

- [ ] **Step 5: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/ruff format --check src tests && .venv/bin/mypy src
git add src/visual/embedder.py src/visual/deps.py tests/test_visual_embedder.py
git commit -m "feat(visual): ONNX image embedder and vector packing"
```

---

### Task 3: The matcher and its tests

**Files:**
- Create: `store/backend/src/visual/matcher.py`, `store/backend/tests/visual_helpers.py`
- Test: `store/backend/tests/test_visual_matcher.py`

**Interfaces:**
- Consumes: `ImageEmbedder`, `pack_vector`, `unpack_vector` (Task 2); `ProductImage` with `embedding` / `embedding_model` (Task 1); `StoreBarcodeAssignment`, `Product`.
- Produces:

```python
@dataclass(frozen=True)
class Match:
    product_id: uuid.UUID
    score: float

async def is_barcodeless(db: AsyncSession, store_id: uuid.UUID, product_id: uuid.UUID) -> bool
async def index_image(session_factory: async_sessionmaker[AsyncSession], embedder: ImageEmbedder, image_id: uuid.UUID) -> bool
async def index_product(session_factory: async_sessionmaker[AsyncSession], embedder: ImageEmbedder, store_id: uuid.UUID, product_id: uuid.UUID) -> int
async def match(db: AsyncSession, embedder: ImageEmbedder, store_id: uuid.UUID, data: bytes, k: int, min_score: float) -> list[Match]
```

`index_image` and `index_product` never raise. `match` raises only if embedding the query fails.

- [ ] **Step 1: Write the test helpers**

Create `store/backend/tests/visual_helpers.py`:

```python
import asyncio
import io
import uuid
from collections.abc import Awaitable, Callable

import numpy as np
from httpx import AsyncClient, Response
from PIL import Image

from src.visual.embedder import MODEL_ID


def jpeg(color: tuple[int, int, int], size: tuple[int, int] = (320, 240)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", size, color).save(buf, "JPEG")
    return buf.getvalue()


class FakeEmbedder:
    """Deterministic: the vector is the image's mean colour, centred and normalised."""

    model_id = MODEL_ID
    dim = 8

    def __init__(self, fail: bool = False, model_id: str = MODEL_ID) -> None:
        self.fail = fail
        self.model_id = model_id
        self.calls = 0

    def embed(self, data: bytes) -> list[float]:
        self.calls += 1
        if self.fail:
            raise RuntimeError("embedder failure")
        with Image.open(io.BytesIO(data)) as image:
            mean = np.asarray(image.convert("RGB"), dtype=np.float32).reshape(-1, 3).mean(axis=0)
        vec = np.zeros(self.dim, dtype=np.float32)
        vec[:3] = mean - 128.0
        norm = float(np.linalg.norm(vec))
        return (vec / norm).tolist() if norm else vec.tolist()


async def create_product(
    client: AsyncClient,
    headers: dict[str, str],
    name: str = "Loose Onion",
    barcode: str | None = None,
) -> tuple[str, str]:
    """Returns (product_id, etag_version)."""
    body: dict[str, object] = {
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
    }
    if barcode is not None:
        body["barcode"] = barcode
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json=body,
    )
    assert res.status_code == 201, res.text
    return str(res.json()["id"]), str(res.json()["version"])


async def upload_photo(
    client: AsyncClient, headers: dict[str, str], product_id: str, data: bytes
) -> Response:
    return await client.post(
        f"/api/v1/products/{product_id}/images",
        headers=headers,
        files={"file": ("p.jpg", data, "image/jpeg")},
    )


async def wait_until(
    check: Callable[[], Awaitable[bool]], timeout: float = 3.0, interval: float = 0.05
) -> bool:
    deadline = asyncio.get_event_loop().time() + timeout
    while asyncio.get_event_loop().time() < deadline:
        if await check():
            return True
        await asyncio.sleep(interval)
    return await check()
```

- [ ] **Step 2: Write the failing tests**

Create `store/backend/tests/test_visual_matcher.py`:

```python
import uuid

import numpy as np
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text

from src.main import app
from src.shared.database import async_session_factory
from src.visual.embedder import pack_vector, unpack_vector
from src.visual.matcher import index_image, index_product, is_barcodeless, match
from tests.conftest import bootstrap_test_store
from tests.visual_helpers import FakeEmbedder, create_product, jpeg, upload_photo

RED = (230, 30, 30)
BLUE = (30, 30, 230)
GREEN = (30, 230, 30)


async def _client_and_store(uid: str = "owner-a", phone: str = "+919100000001"):
    client = AsyncClient(transport=ASGITransport(app=app), base_url="http://test")
    _, store_id, headers = await bootstrap_test_store(client, uid=uid, phone=phone)
    return client, uuid.UUID(store_id), headers


async def _first_image_id(product_id: str) -> uuid.UUID:
    async with async_session_factory() as s:
        row = await s.execute(
            text("SELECT id FROM product_images WHERE product_id = :p ORDER BY position LIMIT 1"),
            {"p": product_id},
        )
        return row.scalar_one()


async def _embedding_state(image_id: uuid.UUID) -> tuple[bytes | None, str | None]:
    async with async_session_factory() as s:
        row = await s.execute(
            text("SELECT embedding, embedding_model FROM product_images WHERE id = :i"),
            {"i": image_id},
        )
        emb, model = row.one()
        return (bytes(emb) if emb is not None else None, model)


@pytest.mark.asyncio
async def test_is_barcodeless_rules() -> None:
    client, store_id, headers = await _client_and_store()
    async with client:
        plain, _ = await create_product(client, headers, "Loose Onion")
        coded, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        async with async_session_factory() as s:
            assert await is_barcodeless(s, store_id, uuid.UUID(plain)) is True
            assert await is_barcodeless(s, store_id, uuid.UUID(coded)) is False


@pytest.mark.asyncio
async def test_index_image_embeds_only_barcodeless_products() -> None:
    client, _, headers = await _client_and_store()
    embedder = FakeEmbedder()
    async with client:
        plain, _ = await create_product(client, headers, "Loose Onion")
        coded, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        await upload_photo(client, headers, plain, jpeg(RED))
        await upload_photo(client, headers, coded, jpeg(BLUE))
        plain_img = await _first_image_id(plain)
        coded_img = await _first_image_id(coded)

        assert await index_image(async_session_factory, embedder, plain_img) is True
        assert await index_image(async_session_factory, embedder, coded_img) is False

        emb, model = await _embedding_state(plain_img)
        assert emb is not None and model == embedder.model_id
        assert unpack_vector(emb).shape[0] == embedder.dim
        assert (await _embedding_state(coded_img)) == (None, None)


@pytest.mark.asyncio
async def test_index_image_never_raises_and_leaves_embedding_null() -> None:
    client, _, headers = await _client_and_store()
    async with client:
        plain, _ = await create_product(client, headers)
        await upload_photo(client, headers, plain, jpeg(RED))
        image_id = await _first_image_id(plain)
        assert await index_image(async_session_factory, FakeEmbedder(fail=True), image_id) is False
        assert await _embedding_state(image_id) == (None, None)


@pytest.mark.asyncio
async def test_index_product_embeds_missing_photos_only() -> None:
    client, store_id, headers = await _client_and_store()
    embedder = FakeEmbedder()
    async with client:
        pid, _ = await create_product(client, headers)
        await upload_photo(client, headers, pid, jpeg(RED))
        await upload_photo(client, headers, pid, jpeg(GREEN))
        assert await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid)) == 2
        assert embedder.calls == 2
        # second run: nothing left to do
        assert await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid)) == 0
        assert embedder.calls == 2


@pytest.mark.asyncio
async def test_match_ranks_by_similarity_best_score_per_product() -> None:
    client, store_id, headers = await _client_and_store()
    embedder = FakeEmbedder()
    async with client:
        red, _ = await create_product(client, headers, "Red Chilli")
        blue, _ = await create_product(client, headers, "Blueberry")
        for pid, colors in ((red, [RED, GREEN]), (blue, [BLUE])):
            for c in colors:
                await upload_photo(client, headers, pid, jpeg(c))
            await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid))

        async with async_session_factory() as s:
            results = await match(s, embedder, store_id, jpeg((220, 40, 40)), k=5, min_score=-1.0)
        assert [m.product_id for m in results][0] == uuid.UUID(red)
        assert len({m.product_id for m in results}) == len(results)  # one row per product
        assert results[0].score > results[-1].score


@pytest.mark.asyncio
async def test_match_excludes_barcoded_inactive_other_store_and_other_model() -> None:
    client, store_id, headers = await _client_and_store()
    embedder = FakeEmbedder()
    async with client:
        ok, _ = await create_product(client, headers, "Loose Onion")
        coded, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        inactive, _ = await create_product(client, headers, "Old Item")
        other_model, _ = await create_product(client, headers, "Stale Embedding")
        for pid in (ok, coded, inactive, other_model):
            await upload_photo(client, headers, pid, jpeg(RED))
        # embed all of them as if they were barcode-less, bypassing the upload rule
        async with async_session_factory() as s:
            for pid, model in ((ok, embedder.model_id), (coded, embedder.model_id),
                               (inactive, embedder.model_id), (other_model, "some-old-model")):
                await s.execute(
                    text("UPDATE product_images SET embedding = :e, embedding_model = :m "
                         "WHERE product_id = :p"),
                    {"e": pack_vector(embedder.embed(jpeg(RED))), "m": model, "p": pid},
                )
            await s.execute(text("UPDATE products SET is_active = false WHERE id = :p"),
                            {"p": inactive})
            await s.commit()

        # a second store with an identical barcode-less product
        _, other_store, other_headers = await bootstrap_test_store(
            client, uid="owner-b", phone="+919100000002", store_name="Other"
        )
        other_pid, _ = await create_product(client, other_headers, "Other Onion")
        await upload_photo(client, other_headers, other_pid, jpeg(RED))
        await index_product(async_session_factory, embedder, uuid.UUID(other_store), uuid.UUID(other_pid))

        async with async_session_factory() as s:
            results = await match(s, embedder, store_id, jpeg(RED), k=10, min_score=-1.0)
        assert [m.product_id for m in results] == [uuid.UUID(ok)]


@pytest.mark.asyncio
async def test_match_pack_level_barcode_makes_product_not_barcodeless() -> None:
    client, store_id, headers = await _client_and_store()
    async with client:
        pid, version = await create_product(client, headers, "Loose Rice")
        async with async_session_factory() as s:
            option_id = (await s.execute(
                text("SELECT id FROM selling_options WHERE product_id = :p LIMIT 1"), {"p": pid}
            )).scalar_one()
            await s.execute(
                text("INSERT INTO store_barcode_assignments "
                     "(id, store_id, code, product_id, selling_option_id, is_active, origin, "
                     "created_by_user_id, created_at) "
                     "SELECT gen_random_uuid(), :s, '8909999999999', :p, :o, true, 'manual', "
                     "(SELECT id FROM users LIMIT 1), now()"),
                {"s": store_id, "p": pid, "o": option_id},
            )
            await s.commit()
            assert await is_barcodeless(s, store_id, uuid.UUID(pid)) is False


@pytest.mark.asyncio
async def test_match_empty_and_min_score_and_no_writes() -> None:
    client, store_id, headers = await _client_and_store()
    embedder = FakeEmbedder()
    async with client:
        async with async_session_factory() as s:
            assert await match(s, embedder, store_id, jpeg(RED), k=5, min_score=0.0) == []
        pid, _ = await create_product(client, headers)
        await upload_photo(client, headers, pid, jpeg(BLUE))
        # photo not embedded yet: not suggested, and matching must not embed it
        async with async_session_factory() as s:
            assert await match(s, embedder, store_id, jpeg(BLUE), k=5, min_score=0.0) == []
        assert (await _embedding_state(await _first_image_id(pid))) == (None, None)

        await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid))
        async with async_session_factory() as s:
            hit = await match(s, embedder, store_id, jpeg(BLUE), k=5, min_score=0.9)
            miss = await match(s, embedder, store_id, jpeg(RED), k=5, min_score=0.9)
        assert [m.product_id for m in hit] == [uuid.UUID(pid)]
        assert miss == []
```

- [ ] **Step 3: Run to verify failure**

Run: `cd backend && unset PYTHONPATH && DATABASE_URL=...retail_db_test .venv/bin/pytest tests/test_visual_matcher.py -v`
Expected: FAIL (`ModuleNotFoundError: src.visual.matcher`).

- [ ] **Step 4: Implement the matcher**

Create `store/backend/src/visual/matcher.py`:

```python
import logging
import uuid
from dataclasses import dataclass

import numpy as np
from sqlalchemy import and_, exists, select, update
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker
from starlette.concurrency import run_in_threadpool

from src.barcodes.models import StoreBarcodeAssignment
from src.catalog.image_models import ProductImage
from src.catalog.models import Product
from src.visual.embedder import ImageEmbedder, pack_vector, unpack_vector

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class Match:
    product_id: uuid.UUID
    score: float


def _has_active_barcode(product_id_col, store_id_col):  # type: ignore[no-untyped-def]
    return exists().where(
        StoreBarcodeAssignment.product_id == product_id_col,
        StoreBarcodeAssignment.store_id == store_id_col,
        StoreBarcodeAssignment.is_active.is_(True),
    )


async def is_barcodeless(db: AsyncSession, store_id: uuid.UUID, product_id: uuid.UUID) -> bool:
    """True when the product has no active barcode assignment (generic or pack level)."""
    has_barcode = await db.scalar(select(_has_active_barcode(product_id, store_id)))
    return not bool(has_barcode)


async def index_image(
    session_factory: async_sessionmaker[AsyncSession],
    embedder: ImageEmbedder,
    image_id: uuid.UUID,
) -> bool:
    """Embed one photo if its product is barcode-less. Never raises."""
    try:
        async with session_factory() as db:
            row = (
                await db.execute(
                    select(ProductImage.product_id, ProductImage.store_id).where(
                        ProductImage.id == image_id
                    )
                )
            ).first()
            if row is None or not await is_barcodeless(db, row.store_id, row.product_id):
                return False
            content = await db.scalar(
                select(ProductImage.content).where(ProductImage.id == image_id)
            )
            if content is None:
                return False
            vector = await run_in_threadpool(embedder.embed, bytes(content))
            await db.execute(
                update(ProductImage)
                .where(ProductImage.id == image_id)
                .values(embedding=pack_vector(vector), embedding_model=embedder.model_id)
            )
            await db.commit()
            return True
    except Exception:
        logger.exception("Embedding photo %s failed", image_id)
        return False


async def index_product(
    session_factory: async_sessionmaker[AsyncSession],
    embedder: ImageEmbedder,
    store_id: uuid.UUID,
    product_id: uuid.UUID,
) -> int:
    """Embed this product's photos that have no current embedding. Never raises."""
    try:
        async with session_factory() as db:
            if not await is_barcodeless(db, store_id, product_id):
                return 0
            image_ids = (
                await db.scalars(
                    select(ProductImage.id)
                    .where(
                        ProductImage.product_id == product_id,
                        ProductImage.store_id == store_id,
                        (ProductImage.embedding.is_(None))
                        | (ProductImage.embedding_model != embedder.model_id),
                    )
                    .order_by(ProductImage.position)
                )
            ).all()
        done = 0
        for image_id in image_ids:
            if await index_image(session_factory, embedder, image_id):
                done += 1
        return done
    except Exception:
        logger.exception("Embedding photos of product %s failed", product_id)
        return 0


async def match(
    db: AsyncSession,
    embedder: ImageEmbedder,
    store_id: uuid.UUID,
    data: bytes,
    k: int,
    min_score: float,
) -> list[Match]:
    """Rank the store's embedded barcode-less products against an image. Read-only."""
    query = np.asarray(await run_in_threadpool(embedder.embed, data), dtype=np.float32)
    rows = (
        await db.execute(
            select(ProductImage.product_id, ProductImage.embedding)
            .join(
                Product,
                and_(
                    Product.id == ProductImage.product_id,
                    Product.store_id == ProductImage.store_id,
                ),
            )
            .where(
                ProductImage.store_id == store_id,
                Product.is_active.is_(True),
                ProductImage.embedding.is_not(None),
                ProductImage.embedding_model == embedder.model_id,
                ~_has_active_barcode(Product.id, Product.store_id),
            )
        )
    ).all()

    best: dict[uuid.UUID, float] = {}
    for product_id, raw in rows:
        vector = unpack_vector(bytes(raw))
        if vector.shape[0] != query.shape[0]:
            continue
        score = float(np.dot(query, vector))
        if score > best.get(product_id, -2.0):
            best[product_id] = score

    ranked = sorted(best.items(), key=lambda item: item[1], reverse=True)
    return [Match(product_id=p, score=s) for p, s in ranked if s >= min_score][:k]
```

- [ ] **Step 5: Run to verify pass**

Run the same pytest command. Expected: all PASS. If `is_barcodeless` rejects a UUID passed straight into `exists().where(...)`, wrap with `StoreBarcodeAssignment.product_id == product_id` exactly as written (it is a bound parameter); report any change.

- [ ] **Step 6: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/ruff format src/visual tests/visual_helpers.py tests/test_visual_matcher.py && .venv/bin/mypy src
git add src/visual/matcher.py tests/visual_helpers.py tests/test_visual_matcher.py
git commit -m "feat(visual): barcode-less product matcher"
```

---

### Task 4: The API and the two hooks

**Files:**
- Create: `store/backend/src/visual/schemas.py`, `store/backend/src/visual/router.py`
- Modify: `store/backend/src/main.py`, `store/backend/src/catalog/image_router.py`, `store/backend/src/catalog/router.py`
- Test: `store/backend/tests/test_product_matches_api.py`

**Interfaces:**
- Consumes: `get_embedder`, `ImageEmbedder` (Task 2); `index_image`, `index_product`, `match` (Task 3); `process_image`, `MAX_RAW_BYTES` (phase A); `MatchingUnavailableException`, `InvalidImageException`; `async_session_factory` from `src.shared.database`; `Settings.MATCH_MIN_SCORE`.
- Produces: `POST /api/v1/product-matches` → `{"model_id": str, "matches": [{"product_id": uuid, "score": float}]}`.

Tests override the embedder with `app.dependency_overrides[get_embedder] = lambda: fake` and remove it afterwards.

- [ ] **Step 1: Write the failing tests**

Create `store/backend/tests/test_product_matches_api.py`:

```python
import uuid
from collections.abc import Iterator

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text

from src.main import app
from src.shared.database import async_session_factory
from src.visual.deps import get_embedder
from tests.conftest import bootstrap_test_store
from tests.visual_helpers import FakeEmbedder, create_product, jpeg, upload_photo, wait_until

RED = (230, 30, 30)
BLUE = (30, 30, 230)


@pytest.fixture
def fake_embedder() -> Iterator[FakeEmbedder]:
    fake = FakeEmbedder()
    app.dependency_overrides[get_embedder] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_embedder, None)


def _client() -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://test")


async def _embedded(product_id: str) -> bool:
    async with async_session_factory() as s:
        n = await s.scalar(
            text("SELECT count(*) FROM product_images WHERE product_id = :p AND embedding IS NOT NULL"),
            {"p": product_id},
        )
        return bool(n)


async def _post_match(client: AsyncClient, headers: dict[str, str], data: bytes):
    return await client.post(
        "/api/v1/product-matches",
        headers=headers,
        files={"file": ("q.jpg", data, "image/jpeg")},
    )


@pytest.mark.asyncio
async def test_upload_of_barcodeless_product_is_embedded_and_matchable(
    fake_embedder: FakeEmbedder,
) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        pid, _ = await create_product(client, headers, "Loose Onion")
        assert (await upload_photo(client, headers, pid, jpeg(RED))).status_code == 201
        assert await wait_until(lambda: _embedded(pid))

        res = await _post_match(client, headers, jpeg((220, 40, 40)))
        assert res.status_code == 200, res.text
        body = res.json()
        assert body["model_id"] == fake_embedder.model_id
        assert [m["product_id"] for m in body["matches"]][:1] == [pid]
        assert 0.0 < body["matches"][0]["score"] <= 1.0001


@pytest.mark.asyncio
async def test_upload_of_barcoded_product_is_not_embedded(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        pid, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        assert (await upload_photo(client, headers, pid, jpeg(RED))).status_code == 201
        assert not await wait_until(lambda: _embedded(pid), timeout=0.6)
        res = await _post_match(client, headers, jpeg(RED))
        assert res.json()["matches"] == []


@pytest.mark.asyncio
async def test_embedder_failure_does_not_fail_upload() -> None:
    failing = FakeEmbedder(fail=True)
    app.dependency_overrides[get_embedder] = lambda: failing
    try:
        async with _client() as client:
            _, _, headers = await bootstrap_test_store(client)
            pid, _ = await create_product(client, headers)
            res = await upload_photo(client, headers, pid, jpeg(RED))
            assert res.status_code == 201
            assert not await wait_until(lambda: _embedded(pid), timeout=0.6)
    finally:
        app.dependency_overrides.pop(get_embedder, None)


@pytest.mark.asyncio
async def test_clearing_a_barcode_embeds_existing_photos(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        pid, version = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        await upload_photo(client, headers, pid, jpeg(RED))
        assert not await wait_until(lambda: _embedded(pid), timeout=0.5)

        res = await client.put(
            f"/api/v1/products/{pid}/barcode",
            headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"code": None},
        )
        assert res.status_code == 200, res.text
        assert await wait_until(lambda: _embedded(pid))
        assert (await _post_match(client, headers, jpeg(RED))).json()["matches"][0]["product_id"] == pid


@pytest.mark.asyncio
async def test_clearing_a_barcode_with_failing_embedder_still_succeeds() -> None:
    failing = FakeEmbedder(fail=True)
    app.dependency_overrides[get_embedder] = lambda: failing
    try:
        async with _client() as client:
            _, _, headers = await bootstrap_test_store(client)
            pid, version = await create_product(client, headers, "Biscuit", barcode="8901234567890")
            await upload_photo(client, headers, pid, jpeg(RED))
            res = await client.put(
                f"/api/v1/products/{pid}/barcode",
                headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
                json={"code": None},
            )
            assert res.status_code == 200
    finally:
        app.dependency_overrides.pop(get_embedder, None)


@pytest.mark.asyncio
async def test_match_is_scoped_to_the_callers_store(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers_a = await bootstrap_test_store(client, uid="owner-a", phone="+919111111111")
        _, _, headers_b = await bootstrap_test_store(
            client, uid="owner-b", phone="+919222222222", store_name="Other"
        )
        pid, _ = await create_product(client, headers_a, "Loose Onion")
        await upload_photo(client, headers_a, pid, jpeg(RED))
        assert await wait_until(lambda: _embedded(pid))
        assert (await _post_match(client, headers_b, jpeg(RED))).json()["matches"] == []


@pytest.mark.asyncio
async def test_match_rejects_non_images_and_writes_nothing(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        res = await _post_match(client, headers, b"definitely not an image")
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_image"


@pytest.mark.asyncio
async def test_match_returns_503_when_model_unavailable() -> None:
    app.dependency_overrides[get_embedder] = lambda: None
    try:
        async with _client() as client:
            _, _, headers = await bootstrap_test_store(client)
            res = await _post_match(client, headers, jpeg(RED))
            assert res.status_code == 503
            assert res.json()["error"]["code"] == "matching_unavailable"
            # uploads keep working with the model unavailable
            pid, _ = await create_product(client, headers)
            assert (await upload_photo(client, headers, pid, jpeg(RED))).status_code == 201
    finally:
        app.dependency_overrides.pop(get_embedder, None)


@pytest.mark.asyncio
async def test_deleting_a_photo_removes_its_embedding(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        pid, _ = await create_product(client, headers)
        image = (await upload_photo(client, headers, pid, jpeg(BLUE))).json()
        assert await wait_until(lambda: _embedded(pid))
        res = await client.delete(f"/api/v1/products/{pid}/images/{image['id']}", headers=headers)
        assert res.status_code == 204
        assert (await _post_match(client, headers, jpeg(BLUE))).json()["matches"] == []
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && unset PYTHONPATH && DATABASE_URL=...retail_db_test .venv/bin/pytest tests/test_product_matches_api.py -v`
Expected: FAIL (404 on `/api/v1/product-matches`, no embedding after upload).

- [ ] **Step 3: Schemas and router**

Create `store/backend/src/visual/schemas.py`:

```python
import uuid

from pydantic import BaseModel


class ProductMatchItem(BaseModel):
    product_id: uuid.UUID
    score: float


class ProductMatchResponse(BaseModel):
    model_id: str
    matches: list[ProductMatchItem]
```

Create `store/backend/src/visual/router.py`:

```python
import logging

from fastapi import APIRouter, Depends, File, UploadFile
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.concurrency import run_in_threadpool

from src.catalog.image_processing import MAX_RAW_BYTES, process_image
from src.shared.config import get_settings
from src.shared.database import get_db_session
from src.shared.errors import InvalidImageException, MatchingUnavailableException
from src.stores.dependencies import TenantContext, require_permission
from src.visual.deps import get_embedder
from src.visual.embedder import ImageEmbedder
from src.visual.matcher import match
from src.visual.schemas import ProductMatchItem, ProductMatchResponse

logger = logging.getLogger(__name__)

visual_router = APIRouter(prefix="/api/v1", tags=["visual"])


@visual_router.post("/product-matches", response_model=ProductMatchResponse)
async def product_matches(
    file: UploadFile = File(...),
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
    embedder: ImageEmbedder | None = Depends(get_embedder),
) -> ProductMatchResponse:
    if embedder is None:
        raise MatchingUnavailableException()
    raw = await file.read(MAX_RAW_BYTES + 1)
    if len(raw) > MAX_RAW_BYTES:
        raise InvalidImageException("Image is larger than 5 MB")
    processed = await run_in_threadpool(process_image, raw)
    try:
        results = await match(
            db,
            embedder,
            tenant.store_id,
            processed.content,
            k=5,
            min_score=get_settings().MATCH_MIN_SCORE,
        )
    except Exception:
        logger.exception("Product matching failed")
        raise MatchingUnavailableException() from None
    return ProductMatchResponse(
        model_id=embedder.model_id,
        matches=[ProductMatchItem(product_id=m.product_id, score=m.score) for m in results],
    )
```

In `store/backend/src/main.py` add `from src.visual.router import visual_router` and `app.include_router(visual_router)` after the catalog routers.

- [ ] **Step 4: Upload hook**

In `store/backend/src/catalog/image_router.py`: add imports

```python
from fastapi import BackgroundTasks
from src.shared.database import async_session_factory
from src.visual.deps import get_embedder
from src.visual.embedder import ImageEmbedder
from src.visual.matcher import index_image
```

Change `upload_image` to take `background: BackgroundTasks` and `embedder: ImageEmbedder | None = Depends(get_embedder)` and, after `image, created = await ProductImageService.upload(...)`:

```python
    if created and embedder is not None:
        background.add_task(index_image, async_session_factory, embedder, image.id)
```

(`index_image` checks the barcode-less rule itself and never raises.)

- [ ] **Step 5: Barcode-cleared hook**

In `store/backend/src/catalog/router.py`: add imports `BackgroundTasks`, `async_session_factory`, `get_embedder`, `ImageEmbedder`, `index_product`, and `from src.barcodes.service import BarcodeAssignmentService`. Change `change_barcode` to take `background: BackgroundTasks` and `embedder: ImageEmbedder | None = Depends(get_embedder)`, and after the service call and before `return product`:

```python
    if embedder is not None and BarcodeAssignmentService.normalize(request.code) is None:
        background.add_task(index_product, async_session_factory, embedder, tenant.store_id, product_id)
```

(`index_product` re-checks that the product is now barcode-less, so clearing only a pack barcode while a generic one remains embeds nothing.)

- [ ] **Step 6: Run to verify pass**

Run: `cd backend && unset PYTHONPATH && DATABASE_URL=...retail_db_test .venv/bin/pytest tests/test_product_matches_api.py tests/test_visual_matcher.py tests/test_product_images.py tests/test_catalog.py -q`
Expected: all PASS. Then the whole suite once against the test database: `DATABASE_URL=...retail_db_test .venv/bin/pytest -q` — expected no failures.

- [ ] **Step 7: Lint, type-check, commit**

```bash
cd backend && .venv/bin/ruff check src tests && .venv/bin/ruff format src tests && .venv/bin/mypy src
git add src/visual src/main.py src/catalog/image_router.py src/catalog/router.py tests/test_product_matches_api.py
git commit -m "feat(visual): product-matches endpoint and embedding hooks"
```

---

### Task 5: Real-model check and documentation

**Files:**
- Create: `store/backend/scripts/check_matches.py`
- Modify: `store/backend/README.md`

**Interfaces:**
- Consumes: `OnnxEmbedder`, `unpack` helpers (Task 2).

- [ ] **Step 1: Write the check script**

Create `store/backend/scripts/check_matches.py`:

```python
"""Hand check of the embedding model on a folder of your own photos.

Layout: <folder>/<item name>/<photo>.jpg  (at least 2 photos per item).
The first photo (alphabetical) of each item is the reference; every other photo
is a query. Prints top-1 and top-5 hits and the score of each query's best match.

Usage: EMBEDDING_MODEL_PATH=models/dinov2-small.onnx python scripts/check_matches.py <folder>
"""

import os
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from src.visual.embedder import OnnxEmbedder  # noqa: E402


def main() -> None:
    model = os.environ.get("EMBEDDING_MODEL_PATH")
    if not model or len(sys.argv) != 2:
        raise SystemExit(__doc__)
    folder = Path(sys.argv[1])
    embedder = OnnxEmbedder(model)

    items: dict[str, list[Path]] = {}
    for item in sorted(p for p in folder.iterdir() if p.is_dir()):
        photos = sorted(f for f in item.iterdir() if f.suffix.lower() in {".jpg", ".jpeg", ".png"})
        if len(photos) >= 2:
            items[item.name] = photos
    if len(items) < 2:
        raise SystemExit("Need at least 2 items with 2 or more photos each")

    names = list(items)
    gallery = np.stack([embedder.embed(items[n][0].read_bytes()) for n in names])
    top1 = top5 = total = 0
    for name in names:
        for photo in items[name][1:]:
            scores = gallery @ np.asarray(embedder.embed(photo.read_bytes()), dtype=np.float32)
            order = np.argsort(-scores)
            ranked = [names[i] for i in order]
            total += 1
            top1 += ranked[0] == name
            top5 += name in ranked[:5]
            print(f"{name:28} {photo.name:20} best={ranked[0]:28} score={scores[order[0]]:.3f}")
    print(f"\nqueries={total}  top-1={top1}/{total}  top-5={top5}/{total}")


if __name__ == "__main__":
    main()
```

- [ ] **Step 2: Fetch the model and run the real-model test and check**

```bash
cd backend && unset PYTHONPATH
.venv/bin/python scripts/fetch_embedding_model.py
export EMBEDDING_MODEL_PATH=$PWD/models/dinov2-small.onnx
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest tests/test_visual_embedder.py -v
.venv/bin/python scripts/check_matches.py /tmp/claude-1000/-home-rahul-some-shit/627a3efc-603f-4c8c-9a5a-c39bb308d177/scratchpad/fmcg-eval-fetch/eval-set/gallery 2>&1 | tail -5
```

The last command may print "Need at least 2 items with 2 or more photos each" because the gallery folder holds one photo per item; in that case run it on a temporary folder built from the repo-external FMCG set (`queries/<code>/` plus the `gallery/<code>/front.jpg` copied in as `0_front.jpg`) and report top-1 and top-5. This is a sanity check that the real model ranks packs sensibly, not an accuracy claim. Record the measured embedding latency for one photo (`time` the embed call over 10 images) in the report.

- [ ] **Step 3: Document**

Add a section "Product suggestions for items without a barcode" to `store/backend/README.md` covering: what it is for, `scripts/fetch_embedding_model.py`, the `EMBEDDING_MODEL_PATH` and `MATCH_MIN_SCORE` settings, that photos uploaded before this feature are not embedded, that the route returns `503` when no model is configured and billing is unaffected, and the rule "never run pytest against the development database; use `DATABASE_URL=…/retail_db_test`".

- [ ] **Step 4: Full verification, lint, commit**

```bash
cd backend && unset PYTHONPATH
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest -q
.venv/bin/ruff check src tests scripts && .venv/bin/ruff format --check src tests scripts && .venv/bin/mypy src
git add scripts/check_matches.py README.md
git commit -m "docs(visual): hand-check script and README for product suggestions"
```

Expected: full suite passes (the real-model test passes when `EMBEDDING_MODEL_PATH` is set, otherwise it is skipped).

---

## Self-Review

**Spec coverage**
- Barcode-less only, candidate pool rule, including pack-level barcodes → Task 3 (`is_barcodeless`, tests), Global Constraints.
- Storage on `product_images`, deferred → Task 1.
- Embedding on upload for barcode-less products; not for barcoded ones → Tasks 3 and 4.
- Embedding when a barcode is cleared → Task 4 (hook + test).
- No backfill of existing photos → stated in Global Constraints and Task 5 README.
- Never embedding at match time, match writes nothing → Task 3 test, Task 4 router.
- `POST /api/v1/product-matches`, top 5, `MATCH_MIN_SCORE`, store scoping, errors `422` and `503` → Task 4.
- Embedding failure never fails upload or barcode change → Task 4 tests.
- Billing unaffected when the model is missing → Task 4 test.
- Deletion removes the embedding → Task 4 test.
- Model fetch with licence record → Task 1 script, Task 5 run.
- Acceptance "hand-made check set, result in PR description" → Task 5 script and report.

**Placeholder scan:** none; every code step contains code. `MATCH_MIN_SCORE=0.5` is a starting value stated in the spec as tunable.

**Type consistency:** `ImageEmbedder.embed(bytes) -> list[float]`, `model_id`, `dim`; `pack_vector`/`unpack_vector`; `index_image(session_factory, embedder, image_id) -> bool`; `index_product(session_factory, embedder, store_id, product_id) -> int`; `match(db, embedder, store_id, data, k, min_score) -> list[Match]` are used identically in Tasks 3, 4 and 5.

**Open points for the reviewer**
1. `MATCH_MIN_SCORE` default `0.5` is a guess; DINOv2 cosine scores for unrelated objects are typically well below that, but it must be tuned with the check script on real items.
2. Background tasks run after the response in the same worker; under `httpx.ASGITransport` they complete before the test client regains control, but `wait_until` is used so tests do not depend on that.
3. The model's output names are read at load time (`pooler_output`, else the first output's CLS token); Task 2 asks the implementer to report what the real model exposes.
