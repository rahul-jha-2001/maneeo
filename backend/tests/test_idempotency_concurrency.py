import asyncio
import uuid
from typing import Any, cast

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
        return cast(dict[str, Any], res.json())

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
        return cast(int, res.json()["stock_base_quantity"])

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
async def test_concurrent_same_key_stock_receipt_executes_once(
    api_harness: ApiHarness,
) -> None:
    product = await api_harness.create_product("Concurrent Receipt Item")
    option_id = product["selling_options"][0]["id"]
    key = uuid.uuid4()

    async def receive() -> Response:
        return await api_harness.client.post(
            f"/api/v1/products/{product['id']}/stock-adjustments",
            headers={**api_harness.headers, "Idempotency-Key": str(key)},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "pack",
                    "selling_option_id": option_id,
                    "pack_count": 5,
                    "total_cost_paise": 5000,
                    "selling_price_paise": 2000,
                },
            },
        )

    first, second = await asyncio.gather(receive(), receive())

    assert first.status_code == second.status_code == 200
    assert first.json() == second.json()
    assert first.json()["new_stock_base_quantity"] == 5

    product_after = (
        await api_harness.client.get(
            f"/api/v1/products/{product['id']}", headers=api_harness.headers
        )
    ).json()
    assert product_after["stock_base_quantity"] == 5
    assert product_after["cost_price_paise"] == 5000
    assert product_after["cost_basis_base_quantity"] == 5
    assert product_after["default_selling_price_paise"] == 2000
    assert product_after["selling_options"][0]["price_paise"] == 2000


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


@pytest.mark.asyncio
async def test_same_key_cannot_complete_two_different_bills(
    api_harness: ApiHarness,
) -> None:
    # Create product with stock
    prod = await api_harness.create_product("Apple", opening_stock=100)
    opt_id = prod["selling_options"][0]["id"]

    # Create bill 1 and add line
    b1_res = await api_harness.client.post(
        "/api/v1/bills",
        headers={**api_harness.headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert b1_res.status_code == 201
    b1_id = b1_res.json()["id"]

    l1_res = await api_harness.client.post(
        f"/api/v1/bills/{b1_id}/lines",
        headers={**api_harness.headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"selling_option_id": opt_id, "base_quantity": 5},
    )
    assert l1_res.status_code == 200

    # Create bill 2 and add line
    b2_res = await api_harness.client.post(
        "/api/v1/bills",
        headers={**api_harness.headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert b2_res.status_code == 201
    b2_id = b2_res.json()["id"]

    l2_res = await api_harness.client.post(
        f"/api/v1/bills/{b2_id}/lines",
        headers={**api_harness.headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"selling_option_id": opt_id, "base_quantity": 5},
    )
    assert l2_res.status_code == 200

    complete_key = uuid.uuid4()
    checkout_payload = {"method": "cash", "amount_tendered_paise": 50000}
    # Complete bill 1
    c1 = await api_harness.client.post(
        f"/api/v1/bills/{b1_id}/checkout",
        headers={**api_harness.headers, "If-Match": '"2"', "Idempotency-Key": str(complete_key)},
        json=checkout_payload,
    )
    assert c1.status_code == 200
    assert c1.json()["status"] == "completed"

    # Attempt to complete bill 2 with same key
    c2 = await api_harness.client.post(
        f"/api/v1/bills/{b2_id}/checkout",
        headers={**api_harness.headers, "If-Match": '"2"', "Idempotency-Key": str(complete_key)},
        json=checkout_payload,
    )
    assert c2.status_code == 409
    assert c2.json()["error"]["code"] == "idempotency_conflict"

    # Bill 2 must still be draft
    b2_check = await api_harness.client.get(
        f"/api/v1/bills/{b2_id}",
        headers=api_harness.headers,
    )
    assert b2_check.json()["status"] == "draft"


@pytest.mark.asyncio
async def test_concurrent_same_key_line_addition_executes_once(
    api_harness: ApiHarness,
) -> None:
    prod = await api_harness.create_product("Banana", opening_stock=100)
    opt_id = prod["selling_options"][0]["id"]

    b_res = await api_harness.client.post(
        "/api/v1/bills",
        headers={**api_harness.headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert b_res.status_code == 201
    bill_id = b_res.json()["id"]

    line_key = uuid.uuid4()
    payload = {"selling_option_id": opt_id, "base_quantity": 5}

    first, second = await asyncio.gather(
        api_harness.client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**api_harness.headers, "If-Match": '"1"', "Idempotency-Key": str(line_key)},
            json=payload,
        ),
        api_harness.client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**api_harness.headers, "If-Match": '"1"', "Idempotency-Key": str(line_key)},
            json=payload,
        ),
    )

    assert first.status_code == second.status_code == 200
    b1_body = first.json()
    b2_body = second.json()
    assert b1_body["version"] == b2_body["version"] == 2
    assert len(b1_body["lines"]) == len(b2_body["lines"]) == 1
    assert b1_body["lines"][0]["base_quantity"] == 5

    # Check bill from API
    b_check = await api_harness.client.get(
        f"/api/v1/bills/{bill_id}",
        headers=api_harness.headers,
    )
    bill = b_check.json()
    assert bill["version"] == 2
    assert len(bill["lines"]) == 1
    assert bill["lines"][0]["base_quantity"] == 5


@pytest.mark.asyncio
async def test_delete_line_records_delete_route_not_patch(
    api_harness: ApiHarness,
) -> None:
    from src.shared.idempotency_models import IdempotencyRecord
    from src.shared.request_hash import canonical_request_hash

    prod = await api_harness.create_product("Orange", opening_stock=100)
    opt_id = prod["selling_options"][0]["id"]

    b_res = await api_harness.client.post(
        "/api/v1/bills",
        headers={**api_harness.headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert b_res.status_code == 201
    bill_id = b_res.json()["id"]

    l_res = await api_harness.client.post(
        f"/api/v1/bills/{bill_id}/lines",
        headers={**api_harness.headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"selling_option_id": opt_id, "base_quantity": 5},
    )
    assert l_res.status_code == 200
    line_id = l_res.json()["lines"][0]["id"]

    del_key = uuid.uuid4()
    del_res = await api_harness.client.delete(
        f"/api/v1/bills/{bill_id}/lines/{line_id}",
        headers={**api_harness.headers, "If-Match": '"2"', "Idempotency-Key": str(del_key)},
    )
    assert del_res.status_code == 200
    assert len(del_res.json()["lines"]) == 0

    async with async_session_factory() as session:
        record = await session.scalar(
            select(IdempotencyRecord).where(IdempotencyRecord.idempotency_key == del_key)
        )
        assert record is not None
        assert record.http_method == "DELETE"
        assert record.route_template == "/api/v1/bills/{bill_id}/lines/{line_id}"
        expected_hash = canonical_request_hash(
            path_params={"bill_id": bill_id, "line_id": line_id},
            body={},
            preconditions={"if_match": 2},
        )
        assert record.request_hash == expected_hash


async def _replacement_bill(harness: ApiHarness) -> tuple[str, str, str, str]:
    """Returns (bill_id, line_id, loose_option_id, sack_option_id); bill is at version 2."""
    res = await harness.client.post(
        "/api/v1/products",
        headers={**harness.headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": f"Rice {uuid.uuid4()}",
            "cost_price_paise": 1000,
            "default_selling_price_paise": 6000,
            "base_unit": "gram",
            "opening_stock_base_quantity": 200000,
            "selling_options": [
                {
                    "label": "per kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 6000,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                    "kind": "measured",
                },
                {
                    "label": "25 kg sack",
                    "base_units_per_input_unit": 25000,
                    "price_paise": 135000,
                    "priced_base_quantity": 25000,
                    "sort_order": 1,
                    "kind": "fixed",
                },
            ],
        },
    )
    assert res.status_code == 201, res.text
    loose_id, sack_id = (o["id"] for o in res.json()["selling_options"])
    bill = await harness.client.post(
        "/api/v1/bills", headers={**harness.headers, "Idempotency-Key": str(uuid.uuid4())}
    )
    bill_id = bill.json()["id"]
    added = await harness.client.post(
        f"/api/v1/bills/{bill_id}/lines",
        headers={**harness.headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"selling_option_id": loose_id, "base_quantity": 25000},
    )
    assert added.status_code == 200, added.text
    return bill_id, added.json()["lines"][0]["id"], loose_id, sack_id


@pytest.mark.asyncio
async def test_option_replacement_retry_with_same_key_returns_same_response(
    api_harness: ApiHarness,
) -> None:
    bill_id, line_id, _, sack_id = await _replacement_bill(api_harness)
    key = uuid.uuid4()
    body = {"base_quantity": 25000, "selling_option_id": sack_id}
    headers = {**api_harness.headers, "If-Match": '"2"', "Idempotency-Key": str(key)}
    url = f"/api/v1/bills/{bill_id}/lines/{line_id}"

    first = await api_harness.client.patch(url, headers=headers, json=body)
    retry = await api_harness.client.patch(url, headers=headers, json=body)

    assert first.status_code == retry.status_code == 200
    assert retry.json() == first.json()
    assert retry.json()["version"] == 3
    current = (
        await api_harness.client.get(f"/api/v1/bills/{bill_id}", headers=api_harness.headers)
    ).json()
    assert current["version"] == 3
    assert len(current["lines"]) == 1


@pytest.mark.asyncio
async def test_option_replacement_key_reused_with_other_payload_conflicts(
    api_harness: ApiHarness,
) -> None:
    bill_id, line_id, loose_id, sack_id = await _replacement_bill(api_harness)
    key = uuid.uuid4()
    headers = {**api_harness.headers, "If-Match": '"2"', "Idempotency-Key": str(key)}
    url = f"/api/v1/bills/{bill_id}/lines/{line_id}"

    first = await api_harness.client.patch(
        url, headers=headers, json={"base_quantity": 25000, "selling_option_id": sack_id}
    )
    assert first.status_code == 200

    other_option = await api_harness.client.patch(
        url, headers=headers, json={"base_quantity": 25000, "selling_option_id": loose_id}
    )
    other_qty = await api_harness.client.patch(
        url, headers=headers, json={"base_quantity": 50000, "selling_option_id": sack_id}
    )

    for res in (other_option, other_qty):
        assert res.status_code == 409
        assert res.json()["error"]["code"] == "idempotency_conflict"
    current = (
        await api_harness.client.get(f"/api/v1/bills/{bill_id}", headers=api_harness.headers)
    ).json()
    assert current["lines"][0]["selling_option_id"] == sack_id
    assert current["lines"][0]["base_quantity"] == 25000


@pytest.mark.asyncio
async def test_failed_option_replacement_leaves_line_and_total_unchanged(
    api_harness: ApiHarness,
) -> None:
    bill_id, line_id, loose_id, sack_id = await _replacement_bill(api_harness)
    before = (
        await api_harness.client.get(f"/api/v1/bills/{bill_id}", headers=api_harness.headers)
    ).json()

    res = await api_harness.client.patch(
        f"/api/v1/bills/{bill_id}/lines/{line_id}",
        headers={**api_harness.headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
        json={"base_quantity": 30000, "selling_option_id": sack_id},
    )

    assert res.status_code == 422
    after = (
        await api_harness.client.get(f"/api/v1/bills/{bill_id}", headers=api_harness.headers)
    ).json()
    assert after["lines"] == before["lines"]
    assert after["total_paise"] == before["total_paise"]
    assert after["version"] == before["version"]
    assert after["lines"][0]["selling_option_id"] == loose_id
