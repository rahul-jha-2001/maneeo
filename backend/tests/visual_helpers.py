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
        result: list[float] = (vec / norm).tolist() if norm else vec.tolist()
        return result


async def create_product(
    client: AsyncClient,
    headers: dict[str, str],
    name: str = "Loose Onion",
    barcode: str | None = None,
) -> tuple[str, str]:
    """Returns (product_id, version)."""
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
    loop = asyncio.get_event_loop()
    deadline = loop.time() + timeout
    while loop.time() < deadline:
        if await check():
            return True
        await asyncio.sleep(interval)
    return await check()
