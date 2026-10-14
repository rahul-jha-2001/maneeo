import asyncio
import io
import threading
import uuid

import pytest
from httpx import ASGITransport, AsyncClient, Response
from PIL import Image
from sqlalchemy import inspect, text

from src.catalog import image_service
from src.catalog.image_models import ProductImage
from src.catalog.image_processing import ProcessedImage
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_product_images_table_has_expected_constraints() -> None:
    async with async_session_factory() as session:
        rows = await session.execute(
            text("SELECT conname FROM pg_constraint WHERE conrelid = 'product_images'::regclass")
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
        assert thumb.content != full.content
        assert full.headers["x-content-type-options"] == "nosniff"
        assert thumb.headers["x-content-type-options"] == "nosniff"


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

        async with async_session_factory() as session:
            await session.execute(
                text("UPDATE products SET is_active = false WHERE id = :id"), {"id": pid}
            )
            await session.commit()

        res = await client.get(f"/api/v1/products/{pid}/images/{img['id']}", headers=headers)
        assert res.status_code == 404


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
            assert (
                await _upload(client, headers, pid, _jpeg_bytes((i * 40, 5, 5)))
            ).status_code == 201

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
            ids.append(
                (await _upload(client, headers, pid, _jpeg_bytes((i * 60, 9, 9)))).json()["id"]
            )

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
    client: AsyncClient,
    owner_headers: dict[str, str],
    store_id: str,
    uid: str,
    phone: str,
    role: str,
) -> dict[str, str]:
    token = f"fake-token:{uid}:{phone}"
    boot = await client.post(
        "/api/v1/auth/bootstrap",
        headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
        json={"display_name": "Staff"},
    )
    assert boot.status_code == 200, boot.text
    code = (await client.get("/api/v1/stores/current/join-code", headers=owner_headers)).json()[
        "join_code"
    ]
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
        cashier = await _join_as(client, owner, store_id, "cashier-uid", "+919800000010", "cashier")

        assert (
            await client.get(f"/api/v1/products/{pid}/images", headers=cashier)
        ).status_code == 200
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


@pytest.mark.asyncio
async def test_deleting_primary_photo_promotes_next_in_summary() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        first = (await _upload(client, headers, pid, _jpeg_bytes((9, 9, 200)))).json()
        second = (await _upload(client, headers, pid, _jpeg_bytes((9, 200, 9)))).json()

        res = await client.delete(f"/api/v1/products/{pid}/images/{first['id']}", headers=headers)
        assert res.status_code == 204

        got = (await client.get(f"/api/v1/products/{pid}", headers=headers)).json()
        assert got["image_count"] == 1
        assert got["primary_image_id"] == second["id"]


def test_image_blob_columns_are_deferred() -> None:
    attrs = inspect(ProductImage).column_attrs
    assert attrs["content"].deferred
    assert attrs["thumbnail"].deferred
    assert not attrs["content_type"].deferred


@pytest.mark.asyncio
async def test_image_processing_runs_off_the_event_loop_thread(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    threads: list[int] = []
    real = image_service.process_image

    def spy(raw: bytes) -> ProcessedImage:
        threads.append(threading.get_ident())
        return real(raw)

    monkeypatch.setattr(image_service, "process_image", spy)
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        res = await _upload(client, headers, pid, _jpeg_bytes())
        assert res.status_code == 201, res.text
    assert threads and threads[0] != threading.get_ident()


@pytest.mark.asyncio
async def test_permanently_deleting_product_removes_its_photos() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Accidental",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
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
        assert created.status_code == 201, created.text
        product = created.json()
        pid = product["id"]
        assert (await _upload(client, headers, pid, _jpeg_bytes())).status_code == 201

        res = await client.delete(
            f"/api/v1/products/{pid}",
            headers={
                **headers,
                "If-Match": f'"{product["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert res.status_code == 204, res.text

    async with async_session_factory() as session:
        remaining = await session.scalar(
            text("SELECT count(*) FROM product_images WHERE product_id = :id"), {"id": pid}
        )
    assert remaining == 0


@pytest.mark.asyncio
async def test_inactive_product_summary_does_not_advertise_photos() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client)
        pid = await _create_product(client, headers)
        assert (await _upload(client, headers, pid, _jpeg_bytes())).status_code == 201

        async with async_session_factory() as session:
            await session.execute(
                text("UPDATE products SET is_active = false WHERE id = :id"), {"id": pid}
            )
            await session.commit()

        got = (await client.get(f"/api/v1/products/{pid}", headers=headers)).json()
        assert got["is_active"] is False
        assert got["image_count"] == 0
        assert got["primary_image_id"] is None
