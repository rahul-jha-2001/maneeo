import io
import uuid

import pytest
from httpx import ASGITransport, AsyncClient, Response
from PIL import Image
from sqlalchemy import text

from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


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
) -> Response:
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

        async with async_session_factory() as session:
            await session.execute(
                text("UPDATE products SET is_active = false WHERE id = :id"), {"id": pid}
            )
            await session.commit()

        res = await client.get(f"/api/v1/products/{pid}/images/{img['id']}", headers=headers)
        assert res.status_code == 404
