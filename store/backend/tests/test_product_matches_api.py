import uuid
from collections.abc import Iterator

import pytest
from httpx import ASGITransport, AsyncClient, Response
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
            text(
                "SELECT count(*) FROM product_images "
                "WHERE product_id = :p AND embedding IS NOT NULL"
            ),
            {"p": product_id},
        )
        return bool(n)


async def _post_match(client: AsyncClient, headers: dict[str, str], data: bytes) -> Response:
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

        async def embedded() -> bool:
            return await _embedded(pid)

        assert await wait_until(embedded)

        res = await _post_match(client, headers, jpeg((220, 40, 40)))
        assert res.status_code == 200, res.text
        body = res.json()
        assert body["model_id"] == fake_embedder.model_id
        first = body["matches"][0]
        assert first["name"] == "Loose Onion"
        assert first["primary_image_id"] is not None
        assert [m["product_id"] for m in body["matches"]][:1] == [pid]
        assert 0.0 < body["matches"][0]["score"] <= 1.0001


@pytest.mark.asyncio
async def test_upload_of_barcoded_product_is_not_embedded(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        pid, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        assert (await upload_photo(client, headers, pid, jpeg(RED))).status_code == 201

        async def embedded() -> bool:
            return await _embedded(pid)

        assert not await wait_until(embedded, timeout=0.6)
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

            async def embedded() -> bool:
                return await _embedded(pid)

            assert not await wait_until(embedded, timeout=0.6)
    finally:
        app.dependency_overrides.pop(get_embedder, None)


@pytest.mark.asyncio
async def test_clearing_a_barcode_embeds_existing_photos(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        pid, version = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        await upload_photo(client, headers, pid, jpeg(RED))

        async def embedded() -> bool:
            return await _embedded(pid)

        assert not await wait_until(embedded, timeout=0.5)

        res = await client.put(
            f"/api/v1/products/{pid}/barcode",
            headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": str(uuid.uuid4())},
            json={"code": None},
        )
        assert res.status_code == 200, res.text
        assert await wait_until(embedded)
        matched = (await _post_match(client, headers, jpeg(RED))).json()["matches"]
        assert matched[0]["product_id"] == pid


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
                headers={
                    **headers,
                    "If-Match": f'"{version}"',
                    "Idempotency-Key": str(uuid.uuid4()),
                },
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

        async def embedded() -> bool:
            return await _embedded(pid)

        assert await wait_until(embedded)
        assert (await _post_match(client, headers_b, jpeg(RED))).json()["matches"] == []


@pytest.mark.asyncio
async def test_match_rejects_non_images(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        _, _, headers = await bootstrap_test_store(client)
        res = await _post_match(client, headers, b"definitely not an image")
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_image"


@pytest.mark.asyncio
async def test_match_returns_503_when_model_unavailable_and_uploads_still_work() -> None:
    app.dependency_overrides[get_embedder] = lambda: None
    try:
        async with _client() as client:
            _, _, headers = await bootstrap_test_store(client)
            res = await _post_match(client, headers, jpeg(RED))
            assert res.status_code == 503
            assert res.json()["error"]["code"] == "matching_unavailable"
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

        async def embedded() -> bool:
            return await _embedded(pid)

        assert await wait_until(embedded)
        res = await client.delete(f"/api/v1/products/{pid}/images/{image['id']}", headers=headers)
        assert res.status_code == 204
        assert (await _post_match(client, headers, jpeg(BLUE))).json()["matches"] == []


@pytest.mark.asyncio
async def test_match_requires_authentication(fake_embedder: FakeEmbedder) -> None:
    async with _client() as client:
        await bootstrap_test_store(client)
        res = await client.post(
            "/api/v1/product-matches",
            files={"file": ("q.jpg", jpeg(RED), "image/jpeg")},
        )
        assert res.status_code == 401
