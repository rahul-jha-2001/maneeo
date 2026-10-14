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
