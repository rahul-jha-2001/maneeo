import base64
import gzip
import json
import uuid
from collections.abc import MutableMapping
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text

from src.catalog.image_models import ProductImage
from src.main import app
from src.shared.database import async_session_factory
from src.sync.models import StoreSyncState
from src.visual.embedder import EMBEDDING_DIM, MODEL_ID, pack_vector, unpack_vector
from tests.conftest import bootstrap_test_store
from tests.visual_helpers import jpeg, upload_photo

EMBEDDING_ITEM_KEYS = {"image_id", "product_id", "vector"}


def known_vector_bytes() -> bytes:
    """A recognisable little-endian Float32 vector of the advertised dimension."""
    return pack_vector([float((index % 7) + 1) for index in range(EMBEDDING_DIM)])


async def create_product(
    client: AsyncClient,
    headers: dict[str, str],
    *,
    name: str,
    barcode: str | None = None,
    options: list[dict[str, object]] | None = None,
) -> dict[str, Any]:
    """Create a product through the domain API and return its full response."""
    if options is None:
        options = [
            {
                "label": "1 unit",
                "base_units_per_input_unit": 1,
                "price_paise": 200,
                "priced_base_quantity": 1,
            }
        ]
    body: dict[str, object] = {
        "name": name,
        "cost_price_paise": 100,
        "default_selling_price_paise": 200,
        "base_unit": "piece",
        "opening_stock_base_quantity": 0,
        "selling_options": options,
    }
    if barcode is not None:
        body["barcode"] = barcode
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json=body,
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


async def upload_and_embed(
    client: AsyncClient,
    headers: dict[str, str],
    product_id: str,
    color: tuple[int, int, int],
    *,
    vector: bytes | None = None,
    model: str = MODEL_ID,
) -> str:
    """Upload a photo and write the given embedding bytes directly.

    Writing the embedding column directly bypasses the upload-time barcode
    eligibility rule so the snapshot's own predicate is what is under test.
    """
    uploaded = await upload_photo(client, headers, product_id, jpeg(color))
    assert uploaded.status_code == 201, uploaded.text
    image_id = str(uploaded.json()["id"])
    if vector is not None:
        async with async_session_factory() as session:
            image_row = await session.get(ProductImage, uuid.UUID(image_id))
            assert image_row is not None
            image_row.embedding = vector
            image_row.embedding_model = model
            await session.commit()
    return image_id


async def set_embedding_revision(store_id: str, revision: int) -> None:
    """Write an explicit embedding revision so the snapshot revision is pinned."""
    async with async_session_factory() as session:
        state = await session.get(StoreSyncState, uuid.UUID(store_id))
        if state is None:
            state = StoreSyncState(store_id=uuid.UUID(store_id))
            session.add(state)
        state.embedding_revision = revision
        await session.commit()


async def stored_image_bytes(image_id: str) -> tuple[bytes, bytes]:
    """Return the stored (content, thumbnail) blobs for one image."""
    async with async_session_factory() as session:
        row = await session.execute(
            text("SELECT content, thumbnail FROM product_images WHERE id = :i"),
            {"i": image_id},
        )
        content, thumbnail = row.one()
        return bytes(content), bytes(thumbnail)


@pytest.mark.asyncio
async def test_embedding_snapshot_mirrors_matcher_eligibility() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="embed-eligibility-owner",
            phone="+919801000001",
            store_name="Embedding Eligibility Store",
        )
        vector = known_vector_bytes()

        eligible = await create_product(client, headers, name="Loose Onion")
        eligible_image = await upload_and_embed(
            client, headers, eligible["id"], (10, 20, 30), vector=vector
        )

        inactive = await create_product(client, headers, name="Retired Item")
        inactive_image = await upload_and_embed(
            client, headers, inactive["id"], (20, 30, 40), vector=vector
        )
        deactivated = await client.post(
            f"/api/v1/products/{inactive['id']}/deactivate",
            headers={
                **headers,
                "If-Match": f'"{inactive["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert deactivated.status_code == 200, deactivated.text

        product_barcode = await create_product(
            client, headers, name="Coded Biscuit", barcode="8900000011111"
        )
        await upload_and_embed(client, headers, product_barcode["id"], (30, 40, 50), vector=vector)

        pack_barcode = await create_product(
            client,
            headers,
            name="Pack Rice",
            options=[
                {
                    "label": "1 kg pack",
                    "kind": "fixed",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 11000,
                    "priced_base_quantity": 1000,
                    "barcode": "8900000022222",
                }
            ],
        )
        await upload_and_embed(client, headers, pack_barcode["id"], (40, 50, 60), vector=vector)

        missing_vector = await create_product(client, headers, name="Not Embedded Yet")
        missing_image = await upload_and_embed(client, headers, missing_vector["id"], (50, 60, 70))

        stale_model = await create_product(client, headers, name="Stale Embedding")
        stale_image = await upload_and_embed(
            client, headers, stale_model["id"], (60, 70, 80), vector=vector, model="some-old-model"
        )

        res = await client.get("/api/v1/sync/embeddings", headers=headers)
        assert res.status_code == 200, res.text
        body = res.json()

        assert body["store_id"] == store_id
        assert set(body.keys()) == {
            "store_id",
            "revision",
            "model_id",
            "dimension",
            "encoding",
            "items",
        }
        for item in body["items"]:
            assert set(item.keys()) == EMBEDDING_ITEM_KEYS

        returned_images = {item["image_id"] for item in body["items"]}
        assert returned_images == {eligible_image}
        # Deterministic ordering by image id.
        assert [item["image_id"] for item in body["items"]] == sorted(returned_images)
        assert body["items"][0]["product_id"] == eligible["id"]

        # Each excluded case is absent for its own reason.
        for excluded in (inactive_image, missing_image, stale_image):
            assert excluded not in returned_images
        assert all(
            item["product_id"] not in {inactive["id"], product_barcode["id"], pack_barcode["id"]}
            for item in body["items"]
        )


@pytest.mark.asyncio
async def test_embedding_snapshot_encoding_and_model_contract() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="embed-contract-owner",
            phone="+919801000002",
            store_name="Embedding Contract Store",
        )
        vector = known_vector_bytes()
        product = await create_product(client, headers, name="Loose Onion")
        image_id = await upload_and_embed(
            client, headers, product["id"], (11, 22, 33), vector=vector
        )

        await set_embedding_revision(store_id, 7)
        res = await client.get("/api/v1/sync/embeddings", headers=headers)
        assert res.status_code == 200, res.text
        body = res.json()

        assert body["revision"] == 7
        assert body["model_id"] == MODEL_ID
        assert body["dimension"] == EMBEDDING_DIM
        assert body["dimension"] == 384
        assert body["encoding"] == "float32_le_base64"

        item = body["items"][0]
        assert item["image_id"] == image_id
        assert item["product_id"] == product["id"]

        decoded = base64.b64decode(item["vector"])
        assert len(decoded) == EMBEDDING_DIM * 4
        # The stored bytes travel unchanged; only the Base64 envelope is added.
        assert decoded == vector
        unpacked = unpack_vector(decoded)
        assert unpacked.shape == (EMBEDDING_DIM,)
        assert unpacked.tolist() == unpack_vector(vector).tolist()


@pytest.mark.asyncio
async def test_embedding_snapshot_is_store_isolated() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_a, headers_a = await bootstrap_test_store(
            client=client,
            uid="embed-iso-a",
            phone="+919801000003",
            store_name="Embedding Store A",
        )
        _, store_b, headers_b = await bootstrap_test_store(
            client=client,
            uid="embed-iso-b",
            phone="+919801000004",
            store_name="Embedding Store B",
        )
        vector = known_vector_bytes()

        product_a = await create_product(client, headers_a, name="Only In A")
        image_a = await upload_and_embed(
            client, headers_a, product_a["id"], (12, 34, 56), vector=vector
        )

        product_b = await create_product(client, headers_b, name="Only In B")
        image_b = await upload_and_embed(
            client, headers_b, product_b["id"], (56, 34, 12), vector=vector
        )

        res_a = await client.get("/api/v1/sync/embeddings", headers=headers_a)
        res_b = await client.get("/api/v1/sync/embeddings", headers=headers_b)

        assert res_a.status_code == 200, res_a.text
        assert res_b.status_code == 200, res_b.text
        assert res_a.json()["store_id"] == store_a
        assert {item["image_id"] for item in res_a.json()["items"]} == {image_a}
        assert res_b.json()["store_id"] == store_b
        assert {item["image_id"] for item in res_b.json()["items"]} == {image_b}
        # Another store's vector is never returned.
        assert image_b not in {item["image_id"] for item in res_a.json()["items"]}
        assert image_a not in {item["image_id"] for item in res_b.json()["items"]}


@pytest.mark.asyncio
async def test_embedding_snapshot_never_carries_image_bytes() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="embed-bytes-owner",
            phone="+919801000005",
            store_name="Embedding Bytes Store",
        )
        product = await create_product(client, headers, name="Loose Onion")
        image_id = await upload_and_embed(
            client, headers, product["id"], (99, 88, 77), vector=known_vector_bytes()
        )

        res = await client.get("/api/v1/sync/embeddings", headers=headers)
        assert res.status_code == 200, res.text
        raw_body = res.text

        content, thumbnail = await stored_image_bytes(image_id)
        assert content and thumbnail
        # Neither the stored content nor its thumbnail leaks through, and the
        # item contract exposes only image id, product id, and the vector.
        assert base64.b64encode(thumbnail).decode("ascii") not in raw_body
        assert base64.b64encode(content).decode("ascii") not in raw_body
        assert "thumbnail" not in raw_body
        assert "content" not in raw_body
        for item in res.json()["items"]:
            assert set(item.keys()) == EMBEDDING_ITEM_KEYS


@pytest.mark.asyncio
async def test_large_embedding_snapshot_is_gzip_compressed() -> None:
    """Prove GZipMiddleware is active, not just that the JSON parses.

    httpx transparently decompresses gzip, so a header check alone is weak. This
    test calls the ASGI app directly and inspects the raw wire bytes: a gzip
    magic number plus a body that decodes back to the JSON payload is direct
    proof that GZipMiddleware compressed the response.
    """
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="embed-gzip-owner",
            phone="+919801000006",
            store_name="Embedding Gzip Store",
        )
        vector = known_vector_bytes()
        product = await create_product(client, headers, name="Many Photos")
        # Three 384-dim vectors base64 to ~6 KiB of JSON, well over the 1 KiB
        # middleware threshold, and compress to a tiny fraction.
        for color in ((200, 10, 10), (10, 200, 10), (10, 10, 200)):
            await upload_and_embed(client, headers, product["id"], color, vector=vector)

        res = await client.get("/api/v1/sync/embeddings", headers=headers)
        assert res.status_code == 200, res.text
        assert len(res.json()["items"]) == 3
        assert res.headers.get("content-encoding") == "gzip"

        status, response_headers, raw_body = await raw_asgi_get("/api/v1/sync/embeddings", headers)
        assert status == 200
        assert response_headers.get("content-encoding") == "gzip"
        # gzip streams start with the 0x1f8b magic number.
        assert raw_body.startswith(b"\x1f\x8b")
        assert len(raw_body) < len(res.content)
        decompressed = json.loads(gzip.decompress(raw_body))
        assert len(decompressed["items"]) == 3
        assert decompressed == res.json()


async def raw_asgi_get(path: str, headers: dict[str, str]) -> tuple[int, dict[str, str], bytes]:
    """Call the ASGI app directly and return raw, undecoded response bytes.

    httpx decodes ``Content-Encoding`` transparently, so this bypasses the HTTP
    client to observe exactly what GZipMiddleware put on the wire.
    """
    scope: Any = {
        "type": "http",
        "asgi": {"version": "3.0", "spec_version": "2.3"},
        "http_version": "1.1",
        "method": "GET",
        "scheme": "http",
        "path": path,
        "raw_path": path.encode(),
        "query_string": b"",
        "root_path": "",
        "headers": [
            (name.lower().encode(), value.encode())
            for name, value in {**headers, "accept-encoding": "gzip"}.items()
        ],
        "client": ("testclient", 12345),
        "server": ("testserver", 80),
    }
    request_sent = False

    async def receive() -> MutableMapping[str, Any]:
        nonlocal request_sent
        if not request_sent:
            request_sent = True
            return {"type": "http.request", "body": b"", "more_body": False}
        return {"type": "http.disconnect"}

    captured_status = 0
    captured_headers: dict[str, str] = {}
    chunks: list[bytes] = []

    async def send(message: MutableMapping[str, Any]) -> None:
        nonlocal captured_status, captured_headers
        if message["type"] == "http.response.start":
            captured_status = int(message["status"])
            captured_headers = {name.decode(): value.decode() for name, value in message["headers"]}
        elif message["type"] == "http.response.body":
            chunks.append(bytes(message.get("body", b"")))

    await app(scope, receive, send)
    return captured_status, captured_headers, b"".join(chunks)
