import asyncio
import uuid
from typing import Any

import pytest
from httpx import ASGITransport, AsyncClient, Response
from sqlalchemy import func, select

from src.catalog.models import Product
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


class ApiHarness:
    def __init__(self, client: AsyncClient, headers: dict[str, str], store_id: str) -> None:
        self.client = client
        self.headers = headers
        self.store_id = store_id

    async def create_product(self, name: str, opening_stock: int = 0) -> dict[str, Any]:
        key = str(uuid.uuid4())
        res = await self.client.post(
            "/api/v1/products",
            headers={**self.headers, "Idempotency-Key": key},
            json={
                "name": name,
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": opening_stock,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1500,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert res.status_code == 201, res.text
        return res.json()

    async def create_product_response(self, name: str, key: uuid.UUID) -> Response:
        return await self.client.post(
            "/api/v1/products",
            headers={**self.headers, "Idempotency-Key": str(key)},
            json={
                "name": name,
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 10,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1500,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )

    async def adjust_stock(self, product_id: str, key: uuid.UUID, delta: int) -> Response:
        return await self.client.post(
            f"/api/v1/products/{product_id}/stock-adjustments",
            headers={**self.headers, "Idempotency-Key": str(key)},
            json={
                "delta_base_quantity": delta,
                "type": "addition",
                "reason": "Test adjustment",
            },
        )

    async def stock(self, product_id: str) -> int:
        res = await self.client.get(f"/api/v1/products/{product_id}", headers=self.headers)
        assert res.status_code == 200
        return res.json()["stock_base_quantity"]

    async def product_count(self, name: str) -> int:
        async with async_session_factory() as session:
            count = await session.scalar(select(func.count(Product.id)).where(Product.name == name))
            return int(count or 0)

    async def import_snapshot(
        self, import_id: uuid.UUID, key: uuid.UUID, product_name: str
    ) -> Response:
        prod_id = str(uuid.uuid4())
        opt_id = str(uuid.uuid4())
        tx_id = str(uuid.uuid4())
        payload = {
            "import_id": str(import_id),
            "products": [
                {
                    "id": prod_id,
                    "name": product_name,
                    "cost_price_paise": 100,
                    "default_selling_price_paise": 200,
                    "base_unit": "piece",
                    "stock_base_quantity": 10,
                }
            ],
            "selling_options": [
                {
                    "id": opt_id,
                    "product_id": prod_id,
                    "label": "1 pc",
                    "base_units_per_input_unit": 1,
                    "price_paise": 200,
                    "priced_base_quantity": 1,
                }
            ],
            "stock_transactions": [
                {
                    "id": tx_id,
                    "product_id": prod_id,
                    "delta_base_quantity": 10,
                    "type": "opening",
                }
            ],
            "bills": [],
            "bill_lines": [],
        }
        return await self.client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**self.headers, "Idempotency-Key": str(key)},
            json=payload,
        )


@pytest.fixture
async def api_harness() -> ApiHarness:
    client = AsyncClient(transport=ASGITransport(app=app), base_url="http://test")
    _, store_id, headers = await bootstrap_test_store(
        client=client,
        uid=f"user-{uuid.uuid4().hex[:8]}",
        phone=f"+9198{uuid.uuid4().int % 100000000:08d}",
        store_name="Api Test Store",
    )
    return ApiHarness(client=client, headers=headers, store_id=store_id)


@pytest.mark.asyncio
async def test_same_key_on_two_products_returns_idempotency_conflict(
    api_harness: ApiHarness,
) -> None:
    product_a = await api_harness.create_product("Product A")
    product_b = await api_harness.create_product("Product B")
    key = uuid.uuid4()
    first = await api_harness.adjust_stock(product_a["id"], key, 5)
    second = await api_harness.adjust_stock(product_b["id"], key, 5)
    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "idempotency_conflict"
    assert await api_harness.stock(product_b["id"]) == 0


@pytest.mark.asyncio
async def test_concurrent_same_key_product_creation_returns_same_product(
    api_harness: ApiHarness,
) -> None:
    key = uuid.uuid4()
    first, second = await asyncio.gather(
        api_harness.create_product_response("Concurrent Item", key),
        api_harness.create_product_response("Concurrent Item", key),
    )
    assert first.status_code == second.status_code == 201
    assert first.json()["id"] == second.json()["id"]
    assert await api_harness.product_count(name="Concurrent Item") == 1


@pytest.mark.asyncio
async def test_same_import_id_and_key_with_changed_snapshot_conflicts(
    api_harness: ApiHarness,
) -> None:
    # Need a fresh empty store for snapshot import
    _, _, empty_headers = await bootstrap_test_store(
        client=api_harness.client,
        uid=f"user-empty-{uuid.uuid4().hex[:8]}",
        phone=f"+9198{uuid.uuid4().int % 100000000:08d}",
        store_name="Empty Store For Import",
    )
    harness = ApiHarness(client=api_harness.client, headers=empty_headers, store_id="")
    import_id = uuid.uuid4()
    key = uuid.uuid4()
    first = await harness.import_snapshot(import_id, key, product_name="Rice")
    second = await harness.import_snapshot(import_id, key, product_name="Changed Rice")
    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "idempotency_conflict"
