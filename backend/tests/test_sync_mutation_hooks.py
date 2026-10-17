"""Domain mutation-to-dataset revision matrix.

Each test seeds a store's revision-1 sync state row, performs the mutation under
test, and asserts exactly which dataset revisions moved. Revisions are opaque
counters, so every assertion is expressed as a delta from the state captured
immediately before the mutation.
"""

import uuid
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from src.main import app
from src.shared.database import async_session_factory
from src.sync.models import StoreSyncState
from src.visual.matcher import index_image
from tests.conftest import bootstrap_test_store
from tests.visual_helpers import FakeEmbedder, jpeg, upload_photo


def _key() -> dict[str, str]:
    return {"Idempotency-Key": str(uuid.uuid4())}


async def _store(client: AsyncClient, uid: str, phone: str) -> tuple[str, dict[str, str]]:
    _, store_id, headers = await bootstrap_test_store(
        client=client, uid=uid, phone=phone, store_name=f"Hooks {uid}"
    )
    return store_id, headers


async def _seed_state(store_id: str) -> None:
    async with async_session_factory() as db:
        db.add(StoreSyncState(store_id=uuid.UUID(store_id)))
        await db.commit()


async def _revisions(store_id: str) -> tuple[int, int, int]:
    async with async_session_factory() as db:
        state = await db.scalar(
            select(StoreSyncState).where(StoreSyncState.store_id == uuid.UUID(store_id))
        )
    assert state is not None
    return state.catalog_revision, state.stock_revision, state.embedding_revision


async def _assert_advances(
    store_id: str,
    before: tuple[int, int, int],
    *,
    catalog: int = 0,
    stock: int = 0,
    embeddings: int = 0,
) -> None:
    after = await _revisions(store_id)
    assert after == (
        before[0] + catalog,
        before[1] + stock,
        before[2] + embeddings,
    )


def _product_body(
    *,
    name: str = "Choco Pie",
    barcode: str | None = None,
    box_barcode: str | None = None,
    opening_stock: int = 0,
) -> dict[str, Any]:
    options: list[dict[str, Any]] = [
        {
            "label": "Single",
            "base_units_per_input_unit": 1,
            "price_paise": 1500,
            "priced_base_quantity": 1,
            "sort_order": 0,
            "kind": "fixed",
        },
        {
            "label": "Box of 12",
            "base_units_per_input_unit": 12,
            "price_paise": 16000,
            "priced_base_quantity": 12,
            "sort_order": 1,
            "kind": "fixed",
        },
    ]
    if box_barcode is not None:
        options[1]["barcode"] = box_barcode
    body: dict[str, Any] = {
        "name": name,
        "base_unit": "piece",
        "cost_price_paise": 1000,
        "default_selling_price_paise": 1500,
        "opening_stock_base_quantity": opening_stock,
        "selling_options": options,
    }
    if barcode is not None:
        body["barcode"] = barcode
    return body


async def _create(client: AsyncClient, headers: dict[str, str], **kwargs: Any) -> dict[str, Any]:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, **_key()},
        json=_product_body(**kwargs),
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


def _options_payload(product: dict[str, Any]) -> list[dict[str, Any]]:
    return [
        {
            "id": option["id"],
            "label": option["label"],
            "base_units_per_input_unit": option["base_units_per_input_unit"],
            "price_paise": option["price_paise"],
            "priced_base_quantity": option["priced_base_quantity"],
            "sort_order": option["sort_order"],
            "kind": option["kind"],
            "is_active": option["is_active"],
        }
        for option in product["selling_options"]
    ]


async def _patch(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    body: dict[str, Any],
) -> Any:
    return await client.patch(
        f"/api/v1/products/{product['id']}",
        headers={**headers, "If-Match": f'"{product["version"]}"', **_key()},
        json=body,
    )


async def _change(
    client: AsyncClient,
    headers: dict[str, str],
    product: dict[str, Any],
    body: dict[str, Any],
    *,
    key: str | None = None,
) -> Any:
    return await client.put(
        f"/api/v1/products/{product['id']}/barcode",
        headers={
            **headers,
            "If-Match": f'"{product["version"]}"',
            "Idempotency-Key": key or str(uuid.uuid4()),
        },
        json=body,
    )


async def _deactivate(client: AsyncClient, headers: dict[str, str], product: dict[str, Any]) -> Any:
    return await client.post(
        f"/api/v1/products/{product['id']}/deactivate",
        headers={**headers, "If-Match": f'"{product["version"]}"', **_key()},
    )


async def _restore(
    client: AsyncClient, headers: dict[str, str], product_id: str, version: int
) -> Any:
    return await client.post(
        f"/api/v1/products/{product_id}/restore",
        headers={**headers, "If-Match": f'"{version}"', **_key()},
    )


async def _delete(client: AsyncClient, headers: dict[str, str], product: dict[str, Any]) -> Any:
    return await client.delete(
        f"/api/v1/products/{product['id']}",
        headers={**headers, "If-Match": f'"{product["version"]}"', **_key()},
    )


async def _adjust(
    client: AsyncClient,
    headers: dict[str, str],
    product_id: str,
    body: dict[str, Any],
    *,
    key: str | None = None,
) -> Any:
    return await client.post(
        f"/api/v1/products/{product_id}/stock-adjustments",
        headers={**headers, "Idempotency-Key": key or str(uuid.uuid4())},
        json=body,
    )


async def _add_line(
    client: AsyncClient,
    headers: dict[str, str],
    bill_id: str,
    version: int,
    selling_option_id: str,
    base_quantity: int,
) -> int:
    res = await client.post(
        f"/api/v1/bills/{bill_id}/lines",
        headers={**headers, "If-Match": f'"{version}"', **_key()},
        json={"selling_option_id": selling_option_id, "base_quantity": base_quantity},
    )
    assert res.status_code == 200, res.text
    return cast(int, res.json()["version"])


async def _upload_image(
    client: AsyncClient, headers: dict[str, str], product_id: str, data: bytes
) -> str:
    res = await upload_photo(client, headers, product_id, data)
    assert res.status_code == 201, res.text
    return cast(str, res.json()["id"])


@pytest.mark.asyncio
async def test_create_product_advances_catalog_and_stock() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-create", "+919811220001")
        await _seed_state(store_id)
        before = await _revisions(store_id)

        await _create(client, headers)

        await _assert_advances(store_id, before, catalog=1, stock=1)


@pytest.mark.asyncio
async def test_ordinary_edit_advances_catalog_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-edit", "+919811220002")
        await _seed_state(store_id)
        product = await _create(client, headers)
        before = await _revisions(store_id)

        res = await _patch(client, headers, product, {"name": "Renamed Pie"})

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, catalog=1)


@pytest.mark.asyncio
async def test_textual_option_edit_advances_catalog_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-option-text", "+919811220003")
        await _seed_state(store_id)
        product = await _create(client, headers)
        payload = _options_payload(product)
        payload[0]["price_paise"] = 1700
        before = await _revisions(store_id)

        res = await _patch(client, headers, product, {"selling_options": payload})

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, catalog=1)


@pytest.mark.asyncio
async def test_option_barcode_eligibility_advances_catalog_and_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-option-barcode", "+919811220004")
        await _seed_state(store_id)
        product = await _create(client, headers)
        payload = _options_payload(product)
        payload[1]["barcode"] = "890700010001"
        before = await _revisions(store_id)

        res = await _patch(client, headers, product, {"selling_options": payload})

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, catalog=1, embeddings=1)


@pytest.mark.asyncio
async def test_deactivate_and_restore_advance_catalog_and_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-lifecycle", "+919811220005")
        await _seed_state(store_id)
        product = await _create(client, headers)
        before = await _revisions(store_id)

        deactivated = await _deactivate(client, headers, product)

        assert deactivated.status_code == 200, deactivated.text
        await _assert_advances(store_id, before, catalog=1, embeddings=1)

        rest_before = await _revisions(store_id)
        restored = await _restore(client, headers, product["id"], deactivated.json()["version"])

        assert restored.status_code == 200, restored.text
        await _assert_advances(store_id, rest_before, catalog=1, embeddings=1)


@pytest.mark.asyncio
async def test_permanent_delete_advances_catalog_stock_and_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-delete", "+919811220006")
        await _seed_state(store_id)
        product = await _create(client, headers)
        before = await _revisions(store_id)

        res = await _delete(client, headers, product)

        assert res.status_code == 204, res.text
        await _assert_advances(store_id, before, catalog=1, stock=1, embeddings=1)


@pytest.mark.asyncio
async def test_product_barcode_set_and_clear_advance_catalog_and_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-product-barcode", "+919811220007")
        await _seed_state(store_id)
        product = await _create(client, headers)
        before = await _revisions(store_id)

        set_res = await _change(client, headers, product, {"code": "890700020001"})

        assert set_res.status_code == 200, set_res.text
        await _assert_advances(store_id, before, catalog=1, embeddings=1)

        clear_before = await _revisions(store_id)
        clear_res = await _change(client, headers, set_res.json(), {"code": None})

        assert clear_res.status_code == 200, clear_res.text
        assert clear_res.json()["barcode"] is None
        await _assert_advances(store_id, clear_before, catalog=1, embeddings=1)


@pytest.mark.asyncio
async def test_fixed_option_barcode_set_and_clear_advance_catalog_and_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-pack-barcode", "+919811220008")
        await _seed_state(store_id)
        product = await _create(client, headers)
        payload = _options_payload(product)
        payload[1]["barcode"] = "890700030001"
        before = await _revisions(store_id)

        set_res = await _patch(client, headers, product, {"selling_options": payload})

        assert set_res.status_code == 200, set_res.text
        await _assert_advances(store_id, before, catalog=1, embeddings=1)

        updated = set_res.json()
        box = next(o for o in updated["selling_options"] if o["label"] == "Box of 12")
        clear_before = await _revisions(store_id)
        clear_res = await _change(
            client, headers, updated, {"code": None, "selling_option_id": box["id"]}
        )

        assert clear_res.status_code == 200, clear_res.text
        await _assert_advances(store_id, clear_before, catalog=1, embeddings=1)


@pytest.mark.asyncio
async def test_ineligible_to_ineligible_barcode_change_skips_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-barcode-swap", "+919811220009")
        await _seed_state(store_id)
        product = await _create(client, headers, barcode="890700040001")
        before = await _revisions(store_id)

        res = await _change(client, headers, product, {"code": "890700040002"})

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, catalog=1)


@pytest.mark.asyncio
async def test_idempotent_replay_does_not_advance_revisions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-replay", "+919811220010")
        await _seed_state(store_id)
        product = await _create(client, headers)
        key = str(uuid.uuid4())
        first = await _change(client, headers, product, {"code": "890700050001"}, key=key)
        assert first.status_code == 200, first.text
        before = await _revisions(store_id)

        replay = await _change(client, headers, product, {"code": "890700050001"}, key=key)

        assert replay.status_code == 200, replay.text
        assert replay.json() == first.json()
        assert await _revisions(store_id) == before


@pytest.mark.asyncio
async def test_failed_mutation_leaves_revisions_and_rows_unchanged() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-failed", "+919811220011")
        await _seed_state(store_id)
        product = await _create(client, headers, barcode="890700060001")
        other = await _create(client, headers, barcode="890700060002", name="Other")
        before = await _revisions(store_id)

        # A duplicate code raises deep inside the barcode assignment after the
        # existing assignment was already deactivated in the transaction.
        conflict = await _change(client, headers, product, {"code": other["barcode"]})

        assert conflict.status_code == 409
        assert conflict.json()["error"]["code"] == "duplicate_barcode"
        assert await _revisions(store_id) == before

        # A validation error on the ordinary edit path must change nothing either.
        validation_before = await _revisions(store_id)
        refused = await _patch(client, headers, product, {"barcode": "890700060099"})

        assert refused.status_code == 422
        assert refused.json()["error"]["code"] == "barcode_change_not_allowed"
        assert await _revisions(store_id) == validation_before

        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["barcode"] == "890700060001"
        assert current["version"] == product["version"]
        resolved = (
            await client.get("/api/v1/barcodes/resolve?code=890700060001", headers=headers)
        ).json()
        assert resolved["resolution"] == "store_assignment"
        assert resolved["product"]["id"] == product["id"]


@pytest.mark.asyncio
async def test_stock_adjustment_advances_stock_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-stock-add", "+919811220012")
        await _seed_state(store_id)
        product = await _create(client, headers, opening_stock=0)
        before = await _revisions(store_id)

        res = await _adjust(
            client,
            headers,
            product["id"],
            {"delta_base_quantity": 5, "type": "addition", "reason": "Restock"},
        )

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, stock=1)


@pytest.mark.asyncio
async def test_failed_stock_adjustment_does_not_advance_revision() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-stock-fail", "+919811220013")
        await _seed_state(store_id)
        product = await _create(client, headers, opening_stock=0)
        before = await _revisions(store_id)

        res = await _adjust(
            client,
            headers,
            product["id"],
            {"delta_base_quantity": -5, "type": "correction", "reason": "Oversold"},
        )

        assert res.status_code == 422, res.text
        assert await _revisions(store_id) == before


@pytest.mark.asyncio
async def test_multi_product_checkout_advances_stock_once() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-checkout-multi", "+919811220014")
        await _seed_state(store_id)
        first = await _create(client, headers, name="Alpha", opening_stock=100)
        second = await _create(client, headers, name="Beta", opening_stock=100)

        draft = await client.post("/api/v1/bills", headers={**headers, **_key()})
        assert draft.status_code == 201, draft.text
        bill_id = draft.json()["id"]

        version = await _add_line(
            client, headers, bill_id, draft.json()["version"], first["selling_options"][0]["id"], 10
        )
        version = await _add_line(
            client,
            headers,
            bill_id,
            version,
            second["selling_options"][0]["id"],
            20,
        )

        before = await _revisions(store_id)
        res = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": f'"{version}"', **_key()},
            json={"method": "cash", "amount_tendered_paise": 100000},
        )

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, stock=1)


@pytest.mark.asyncio
async def test_checkout_idempotent_replay_does_not_advance_again() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-checkout-replay", "+919811220015")
        await _seed_state(store_id)
        product = await _create(client, headers, opening_stock=100)

        draft = await client.post("/api/v1/bills", headers={**headers, **_key()})
        assert draft.status_code == 201, draft.text
        bill_id = draft.json()["id"]
        version = await _add_line(
            client,
            headers,
            bill_id,
            draft.json()["version"],
            product["selling_options"][0]["id"],
            10,
        )

        key = str(uuid.uuid4())
        payload = {"method": "cash", "amount_tendered_paise": 100000}
        first = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": key},
            json=payload,
        )
        assert first.status_code == 200, first.text
        before = await _revisions(store_id)

        replay = await client.post(
            f"/api/v1/bills/{bill_id}/checkout",
            headers={**headers, "If-Match": f'"{version}"', "Idempotency-Key": key},
            json=payload,
        )

        assert replay.status_code == 200, replay.text
        assert replay.json() == first.json()
        assert await _revisions(store_id) == before


@pytest.mark.asyncio
async def test_image_upload_advances_catalog_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-upload", "+919811220021")
        await _seed_state(store_id)
        product = await _create(client, headers)
        before = await _revisions(store_id)

        await _upload_image(client, headers, product["id"], jpeg((210, 20, 20)))

        await _assert_advances(store_id, before, catalog=1)


@pytest.mark.asyncio
async def test_duplicate_image_upload_does_not_advance_revisions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-duplicate", "+919811220022")
        await _seed_state(store_id)
        product = await _create(client, headers)
        data = jpeg((20, 200, 20))
        await _upload_image(client, headers, product["id"], data)
        before = await _revisions(store_id)

        res = await upload_photo(client, headers, product["id"], data)

        assert res.status_code == 200, res.text
        assert await _revisions(store_id) == before


@pytest.mark.asyncio
async def test_reorder_images_advances_catalog_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-reorder", "+919811220023")
        await _seed_state(store_id)
        product = await _create(client, headers)
        first = await _upload_image(client, headers, product["id"], jpeg((10, 10, 210)))
        second = await _upload_image(client, headers, product["id"], jpeg((10, 210, 10)))
        before = await _revisions(store_id)

        res = await client.put(
            f"/api/v1/products/{product['id']}/images/order",
            headers=headers,
            json={"image_ids": [second, first]},
        )

        assert res.status_code == 200, res.text
        await _assert_advances(store_id, before, catalog=1)


@pytest.mark.asyncio
async def test_delete_image_without_vector_advances_catalog_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-delete-plain", "+919811220024")
        await _seed_state(store_id)
        product = await _create(client, headers)
        image_id = await _upload_image(client, headers, product["id"], jpeg((30, 30, 220)))
        before = await _revisions(store_id)

        res = await client.delete(
            f"/api/v1/products/{product['id']}/images/{image_id}", headers=headers
        )

        assert res.status_code == 204, res.text
        await _assert_advances(store_id, before, catalog=1)


@pytest.mark.asyncio
async def test_delete_image_with_vector_advances_catalog_and_embeddings() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-delete-vector", "+919811220025")
        await _seed_state(store_id)
        product = await _create(client, headers)
        image_id = await _upload_image(client, headers, product["id"], jpeg((220, 30, 30)))
        assert await index_image(async_session_factory, FakeEmbedder(), uuid.UUID(image_id)) is True
        before = await _revisions(store_id)

        res = await client.delete(
            f"/api/v1/products/{product['id']}/images/{image_id}", headers=headers
        )

        assert res.status_code == 204, res.text
        await _assert_advances(store_id, before, catalog=1, embeddings=1)


@pytest.mark.asyncio
async def test_index_image_advances_embeddings_only() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-index", "+919811220026")
        await _seed_state(store_id)
        product = await _create(client, headers)
        image_id = await _upload_image(client, headers, product["id"], jpeg((40, 40, 150)))
        before = await _revisions(store_id)

        assert await index_image(async_session_factory, FakeEmbedder(), uuid.UUID(image_id)) is True

        await _assert_advances(store_id, before, embeddings=1)


@pytest.mark.asyncio
async def test_failed_embedding_never_advances_revisions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        store_id, headers = await _store(client, "hook-image-index-fail", "+919811220027")
        await _seed_state(store_id)
        product = await _create(client, headers)
        image_id = await _upload_image(client, headers, product["id"], jpeg((150, 40, 40)))
        before = await _revisions(store_id)

        result = await index_image(
            async_session_factory, FakeEmbedder(fail=True), uuid.UUID(image_id)
        )

        assert result is False
        assert await _revisions(store_id) == before
