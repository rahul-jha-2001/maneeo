import asyncio
import uuid
from datetime import datetime
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient

from src.catalog.image_models import ProductImage
from src.main import app
from src.shared.database import async_session_factory
from src.sync import service as sync_service
from src.sync.models import StoreSyncState
from src.visual.embedder import EMBEDDING_DIM, MODEL_ID
from tests.conftest import bootstrap_test_store
from tests.visual_helpers import jpeg, upload_photo

MANIFEST_KEYS = {
    "store_id",
    "catalog_revision",
    "stock_revision",
    "embedding_revision",
    "embedding_model",
    "generated_at",
}

CATALOG_PRODUCT_KEYS = {
    "id",
    "name",
    "barcode",
    "category",
    "hsn_code",
    "cost_price_paise",
    "cost_basis_base_quantity",
    "default_selling_price_paise",
    "base_unit",
    "low_stock_threshold",
    "version",
    "is_active",
    "deactivated_at",
    "primary_image_id",
    "image_count",
    "created_at",
    "updated_at",
    "selling_options",
}

CATALOG_OPTION_KEYS = {
    "id",
    "label",
    "kind",
    "base_units_per_input_unit",
    "price_paise",
    "priced_base_quantity",
    "sort_order",
    "version",
    "is_active",
    "barcode",
}

STOCK_ITEM_KEYS = {
    "product_id",
    "stock_base_quantity",
    "committed_base_quantity",
    "product_version",
    "updated_at",
}


async def create_product(
    client: AsyncClient,
    headers: dict[str, str],
    *,
    name: str,
    base_unit: str = "piece",
    barcode: str | None = None,
    opening_stock_base_quantity: int = 0,
    cost_basis_base_quantity: int | None = None,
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
        "base_unit": base_unit,
        "opening_stock_base_quantity": opening_stock_base_quantity,
        "selling_options": options,
    }
    if barcode is not None:
        body["barcode"] = barcode
    if cost_basis_base_quantity is not None:
        body["cost_basis_base_quantity"] = cost_basis_base_quantity
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json=body,
    )
    assert res.status_code == 201, res.text
    return cast(dict[str, Any], res.json())


async def set_revisions(
    store_id: str,
    *,
    catalog: int,
    stock: int,
    embedding: int,
) -> None:
    """Write explicit dataset revisions for ``store_id``.

    The manifest endpoint only reads ``store_sync_states``; these tests set the
    counters directly so they do not depend on domain mutation hooks.
    """
    async with async_session_factory() as session:
        state = await session.get(StoreSyncState, uuid.UUID(store_id))
        if state is None:
            state = StoreSyncState(store_id=uuid.UUID(store_id))
            session.add(state)
        state.catalog_revision = catalog
        state.stock_revision = stock
        state.embedding_revision = embedding
        await session.commit()


async def register_cashier(
    client: AsyncClient,
    *,
    owner_headers: dict[str, str],
    uid: str,
    phone: str,
) -> dict[str, str]:
    """Create a non-owner cashier membership and return its store headers."""
    token = f"fake-token:{uid}:{phone}"
    auth = {"Authorization": f"Bearer {token}"}
    await client.post(
        "/api/v1/auth/bootstrap",
        headers={**auth, "Idempotency-Key": str(uuid.uuid4())},
        json={"display_name": "Cashier User"},
    )
    join_code = (
        await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
    ).json()["join_code"]
    request = await client.post(
        "/api/v1/store-access-requests",
        headers={**auth, "Idempotency-Key": str(uuid.uuid4())},
        json={"join_code": join_code},
    )
    await client.post(
        f"/api/v1/stores/current/access-requests/{request.json()['id']}/approve",
        headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"role_codes": ["cashier"]},
    )
    return {**auth, "X-Store-ID": owner_headers["X-Store-ID"]}


@pytest.mark.asyncio
async def test_manifest_exposes_exact_contract_shape() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="manifest-owner",
            phone="+919800000001",
            store_name="Manifest Store",
        )

        res = await client.get("/api/v1/sync/manifest", headers=headers)

        assert res.status_code == 200, res.text
        body = res.json()
        assert set(body.keys()) == MANIFEST_KEYS
        assert body["store_id"] == store_id
        # A brand new store has no state row yet, so the manifest creates one at 1.
        assert body["catalog_revision"] == 1
        assert body["stock_revision"] == 1
        assert body["embedding_revision"] == 1
        assert set(body["embedding_model"].keys()) == {"id", "dimension", "encoding"}
        assert body["embedding_model"] == {
            "id": MODEL_ID,
            "dimension": EMBEDDING_DIM,
            "encoding": "float32_le_base64",
        }
        generated_at = datetime.fromisoformat(body["generated_at"].replace("Z", "+00:00"))
        assert generated_at.tzinfo is not None


@pytest.mark.asyncio
async def test_manifest_creates_missing_state_row_defensively() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="manifest-defensive-owner",
            phone="+919800000002",
            store_name="Defensive Store",
        )

        # No row exists until the manifest is first read.
        async with async_session_factory() as session:
            assert await session.get(StoreSyncState, uuid.UUID(store_id)) is None

        res = await client.get("/api/v1/sync/manifest", headers=headers)
        assert res.status_code == 200, res.text

        async with async_session_factory() as session:
            state = await session.get(StoreSyncState, uuid.UUID(store_id))
            assert state is not None
            assert state.catalog_revision == 1
            assert state.stock_revision == 1
            assert state.embedding_revision == 1


@pytest.mark.asyncio
async def test_manifest_reflects_current_store_revisions() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="manifest-revisions-owner",
            phone="+919800000003",
            store_name="Revision Store",
        )
        await set_revisions(store_id, catalog=42, stock=193, embedding=7)

        res = await client.get("/api/v1/sync/manifest", headers=headers)

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["catalog_revision"] == 42
        assert body["stock_revision"] == 193
        assert body["embedding_revision"] == 7


@pytest.mark.asyncio
async def test_manifest_is_store_isolated() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_a_id, headers_a = await bootstrap_test_store(
            client=client,
            uid="manifest-iso-owner-a",
            phone="+919800000004",
            store_name="Isolation Store A",
        )
        _, store_b_id, headers_b = await bootstrap_test_store(
            client=client,
            uid="manifest-iso-owner-b",
            phone="+919800000005",
            store_name="Isolation Store B",
        )
        await set_revisions(store_a_id, catalog=11, stock=12, embedding=13)
        await set_revisions(store_b_id, catalog=21, stock=22, embedding=23)

        res_a = await client.get("/api/v1/sync/manifest", headers=headers_a)
        res_b = await client.get("/api/v1/sync/manifest", headers=headers_b)

        assert res_a.json()["store_id"] == store_a_id
        assert res_a.json()["catalog_revision"] == 11
        assert res_a.json()["stock_revision"] == 12
        assert res_a.json()["embedding_revision"] == 13
        assert res_b.json()["store_id"] == store_b_id
        assert res_b.json()["catalog_revision"] == 21
        assert res_b.json()["stock_revision"] == 22
        assert res_b.json()["embedding_revision"] == 23


@pytest.mark.asyncio
async def test_manifest_requires_store_context() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, _, _ = await bootstrap_test_store(
            client=client,
            uid="manifest-no-store-owner",
            phone="+919800000006",
            store_name="No Store Header Store",
        )

        res = await client.get(
            "/api/v1/sync/manifest",
            headers={"Authorization": f"Bearer {token}"},
        )

        assert res.status_code == 400
        assert res.json()["error"]["code"] == "invalid_store_context"


@pytest.mark.asyncio
async def test_cashier_can_read_manifest() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="manifest-cashier-owner",
            phone="+919800000007",
            store_name="Cashier Manifest Store",
        )
        await set_revisions(store_id, catalog=5, stock=6, embedding=7)
        cashier_headers = await register_cashier(
            client,
            owner_headers=owner_headers,
            uid="manifest-cashier-uid",
            phone="+919800000008",
        )

        res = await client.get("/api/v1/sync/manifest", headers=cashier_headers)

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["store_id"] == store_id
        assert body["catalog_revision"] == 5
        assert body["stock_revision"] == 6
        assert body["embedding_revision"] == 7


@pytest.mark.asyncio
async def test_catalog_snapshot_matches_spec_contract() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="catalog-snapshot-owner",
            phone="+919800000101",
            store_name="Catalogue Snapshot Store",
        )

        active = await create_product(
            client,
            headers,
            name="Basmati Rice",
            base_unit="gram",
            barcode="8900000000001",
            cost_basis_base_quantity=1000,
            options=[
                {
                    "label": "Loose 100 g",
                    "kind": "measured",
                    "base_units_per_input_unit": 100,
                    "price_paise": 1200,
                    "priced_base_quantity": 100,
                    "sort_order": 0,
                },
                {
                    "label": "1 kg pack",
                    "kind": "fixed",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 11000,
                    "priced_base_quantity": 1000,
                    "sort_order": 1,
                    "barcode": "8900000000002",
                },
            ],
        )

        uploaded = await upload_photo(client, headers, active["id"], jpeg((200, 30, 30)))
        assert uploaded.status_code == 201, uploaded.text
        image_id = uploaded.json()["id"]

        # Store a vector on the image; the catalogue snapshot must summarise the
        # image without ever exposing content or embedding bytes.
        async with async_session_factory() as session:
            image_row = await session.get(ProductImage, uuid.UUID(image_id))
            assert image_row is not None
            image_row.embedding = b"\x00" * (EMBEDDING_DIM * 4)
            image_row.embedding_model = MODEL_ID
            await session.commit()

        # Retire the measured option so the snapshot must include an inactive one.
        option_payload = [
            {
                "id": option["id"],
                "label": option["label"],
                "base_units_per_input_unit": option["base_units_per_input_unit"],
                "price_paise": option["price_paise"],
                "priced_base_quantity": option["priced_base_quantity"],
                "sort_order": option["sort_order"],
                "is_active": option["label"] != "Loose 100 g",
            }
            for option in active["selling_options"]
        ]
        patched_res = await client.patch(
            f"/api/v1/products/{active['id']}",
            headers={
                **headers,
                "If-Match": f'"{active["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": option_payload},
        )
        assert patched_res.status_code == 200, patched_res.text
        patched = patched_res.json()

        inactive = await create_product(client, headers, name="Retired Soap", base_unit="piece")
        deactivated = await client.post(
            f"/api/v1/products/{inactive['id']}/deactivate",
            headers={
                **headers,
                "If-Match": f'"{inactive["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert deactivated.status_code == 200, deactivated.text

        res = await client.get("/api/v1/sync/catalog", headers=headers)
        assert res.status_code == 200, res.text
        body = res.json()

        assert body["store_id"] == store_id
        assert set(body.keys()) == {"store_id", "revision", "products"}
        products = body["products"]
        # Deterministic ordering by product id.
        assert [p["id"] for p in products] == sorted(p["id"] for p in products)
        assert {p["id"] for p in products} == {active["id"], inactive["id"]}

        # The snapshot revision is the committed catalogue revision, not the
        # earlier manifest value.
        manifest = (await client.get("/api/v1/sync/manifest", headers=headers)).json()
        assert body["revision"] == manifest["catalog_revision"]
        assert body["revision"] >= 1

        by_id = {p["id"]: p for p in products}
        product = by_id[active["id"]]
        assert set(product.keys()) == CATALOG_PRODUCT_KEYS
        assert product["barcode"] == "8900000000001"
        assert product["version"] == patched["version"]
        assert product["is_active"] is True
        assert product["primary_image_id"] == image_id
        assert product["image_count"] == 1
        # Stock is owned by the stock snapshot; image/vector bytes are never sent.
        assert "stock_base_quantity" not in product

        assert [o["id"] for o in product["selling_options"]] == [
            o["id"] for o in patched["selling_options"]
        ]
        snapshot_options = {o["label"]: o for o in product["selling_options"]}
        api_options = {o["label"]: o for o in patched["selling_options"]}
        for option in product["selling_options"]:
            assert set(option.keys()) == CATALOG_OPTION_KEYS
        assert snapshot_options["Loose 100 g"]["is_active"] is False
        assert snapshot_options["Loose 100 g"]["kind"] == "measured"
        assert snapshot_options["Loose 100 g"]["barcode"] is None
        assert snapshot_options["1 kg pack"]["is_active"] is True
        assert snapshot_options["1 kg pack"]["barcode"] == "8900000000002"
        # Option versions are carried so the device can issue correct If-Match.
        for label, option in snapshot_options.items():
            assert option["version"] == api_options[label]["version"]

        retired = by_id[inactive["id"]]
        assert set(retired.keys()) == CATALOG_PRODUCT_KEYS
        assert retired["is_active"] is False
        assert retired["deactivated_at"] is not None
        assert retired["image_count"] == 0
        assert retired["primary_image_id"] is None
        assert len(retired["selling_options"]) == 1


@pytest.mark.asyncio
async def test_stock_snapshot_includes_every_product_with_current_version() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="stock-snapshot-owner",
            phone="+919800000102",
            store_name="Stock Snapshot Store",
        )

        active = await create_product(
            client,
            headers,
            name="Wheat Flour",
            base_unit="piece",
            opening_stock_base_quantity=10,
        )
        inactive = await create_product(
            client,
            headers,
            name="Old Biscuits",
            base_unit="piece",
            opening_stock_base_quantity=3,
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

        adjusted = await client.post(
            f"/api/v1/products/{active['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={"delta_base_quantity": 5, "type": "addition", "reason": "Restock"},
        )
        assert adjusted.status_code == 200, adjusted.text

        res = await client.get("/api/v1/sync/stock", headers=headers)
        assert res.status_code == 200, res.text
        body = res.json()

        assert body["store_id"] == store_id
        assert set(body.keys()) == {"store_id", "revision", "items"}
        manifest = (await client.get("/api/v1/sync/manifest", headers=headers)).json()
        assert body["revision"] == manifest["stock_revision"]

        items = body["items"]
        assert [i["product_id"] for i in items] == sorted(i["product_id"] for i in items)
        assert {i["product_id"] for i in items} == {active["id"], inactive["id"]}
        for item in items:
            assert set(item.keys()) == STOCK_ITEM_KEYS
            assert datetime.fromisoformat(item["updated_at"]).tzinfo is not None

        by_id = {i["product_id"]: i for i in items}
        current = (await client.get(f"/api/v1/products/{active['id']}", headers=headers)).json()
        assert by_id[active["id"]]["stock_base_quantity"] == 15
        assert by_id[active["id"]]["stock_base_quantity"] == current["stock_base_quantity"]
        assert by_id[active["id"]]["product_version"] == current["version"]
        # Inactive products are still included so the snapshot is authoritative.
        assert by_id[inactive["id"]]["stock_base_quantity"] == 3
        assert by_id[inactive["id"]]["product_version"] == 2


@pytest.mark.asyncio
async def test_snapshots_are_store_isolated() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_a, headers_a = await bootstrap_test_store(
            client=client,
            uid="snapshot-iso-a",
            phone="+919800000103",
            store_name="Snapshot Store A",
        )
        _, store_b, headers_b = await bootstrap_test_store(
            client=client,
            uid="snapshot-iso-b",
            phone="+919800000104",
            store_name="Snapshot Store B",
        )

        product_a = await create_product(
            client, headers_a, name="Only In A", opening_stock_base_quantity=7
        )
        product_b = await create_product(
            client, headers_b, name="Only In B", opening_stock_base_quantity=9
        )

        catalog_a = (await client.get("/api/v1/sync/catalog", headers=headers_a)).json()
        catalog_b = (await client.get("/api/v1/sync/catalog", headers=headers_b)).json()
        assert catalog_a["store_id"] == store_a
        assert {p["id"] for p in catalog_a["products"]} == {product_a["id"]}
        assert catalog_b["store_id"] == store_b
        assert {p["id"] for p in catalog_b["products"]} == {product_b["id"]}

        stock_a = (await client.get("/api/v1/sync/stock", headers=headers_a)).json()
        stock_b = (await client.get("/api/v1/sync/stock", headers=headers_b)).json()
        assert {i["product_id"] for i in stock_a["items"]} == {product_a["id"]}
        assert {i["product_id"] for i in stock_b["items"]} == {product_b["id"]}
        assert stock_a["items"][0]["stock_base_quantity"] == 7
        assert stock_b["items"][0]["stock_base_quantity"] == 9


@pytest.mark.asyncio
async def test_snapshot_endpoints_require_store_context() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, _, _ = await bootstrap_test_store(
            client=client,
            uid="snapshot-no-store-owner",
            phone="+919800000105",
            store_name="Snapshot No Store Header",
        )

        for path in ("/api/v1/sync/catalog", "/api/v1/sync/stock"):
            res = await client.get(path, headers={"Authorization": f"Bearer {token}"})
            assert res.status_code == 400
            assert res.json()["error"]["code"] == "invalid_store_context"


@pytest.mark.asyncio
async def test_cashier_can_read_snapshots() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="snapshot-cashier-owner",
            phone="+919800000106",
            store_name="Cashier Snapshot Store",
        )
        product = await create_product(
            client, owner_headers, name="Cashier Item", opening_stock_base_quantity=4
        )
        cashier_headers = await register_cashier(
            client,
            owner_headers=owner_headers,
            uid="snapshot-cashier-uid",
            phone="+919800000107",
        )

        catalog = await client.get("/api/v1/sync/catalog", headers=cashier_headers)
        stock = await client.get("/api/v1/sync/stock", headers=cashier_headers)

        assert catalog.status_code == 200, catalog.text
        assert catalog.json()["store_id"] == store_id
        assert {p["id"] for p in catalog.json()["products"]} == {product["id"]}
        assert stock.status_code == 200, stock.text
        assert stock.json()["store_id"] == store_id
        assert {i["product_id"] for i in stock.json()["items"]} == {product["id"]}


@pytest.mark.asyncio
async def test_catalog_snapshot_repeatable_read_race(monkeypatch: pytest.MonkeyPatch) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(
            client=client,
            uid="snapshot-race-owner",
            phone="+919800000108",
            store_name="Race Snapshot Store",
        )
        first = await create_product(
            client, headers, name="Before Race", opening_stock_base_quantity=1
        )

        before = (await client.get("/api/v1/sync/catalog", headers=headers)).json()
        before_revision = before["revision"]
        before_ids = {p["id"] for p in before["products"]}
        assert before_ids == {first["id"]}

        reached = asyncio.Event()
        release = asyncio.Event()

        async def paused_seam() -> None:
            reached.set()
            await release.wait()

        # Pause the snapshot after it has read its revision but before it reads rows.
        monkeypatch.setattr(sync_service, "_snapshot_seam", paused_seam)

        snapshot_task = asyncio.create_task(client.get("/api/v1/sync/catalog", headers=headers))
        await asyncio.wait_for(reached.wait(), timeout=5)

        # A concurrent mutation commits while the snapshot's transaction is open.
        during = await create_product(
            client, headers, name="During Race", opening_stock_base_quantity=1
        )
        after_revision = (await client.get("/api/v1/sync/manifest", headers=headers)).json()[
            "catalog_revision"
        ]
        assert after_revision == before_revision + 1

        release.set()
        response = await snapshot_task
        assert response.status_code == 200, response.text
        body = response.json()
        assert body["store_id"] == store_id
        ids = {p["id"] for p in body["products"]}

        if body["revision"] == before_revision:
            # Complete before-state: the snapshot transaction never saw the new row.
            assert ids == before_ids
            assert during["id"] not in ids
        else:
            # Or the complete after-state, with the matching new revision.
            assert body["revision"] == after_revision
            assert ids == before_ids | {during["id"]}
