import uuid
from typing import Any, cast

import pytest
from httpx import ASGITransport, AsyncClient
from pydantic import ValidationError
from sqlalchemy import update

from src.catalog.models import SellingOption
from src.inventory.schemas import CustomStockReceiptInput, PackStockReceiptInput
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


def test_receipt_requires_non_negative_primary_selling_price() -> None:
    with pytest.raises(ValidationError):
        PackStockReceiptInput.model_validate(
            {
                "kind": "pack",
                "selling_option_id": uuid.uuid4(),
                "pack_count": 1,
                "total_cost_paise": 1000,
            }
        )
    with pytest.raises(ValidationError):
        CustomStockReceiptInput.model_validate(
            {
                "kind": "custom",
                "input_quantity": "10",
                "input_unit": "piece",
                "selling_price_paise": 150,
            }
        )
    with pytest.raises(ValidationError):
        CustomStockReceiptInput(
            kind="custom",
            input_quantity="10",
            input_unit="piece",
            total_cost_paise=1000,
            selling_price_paise=-1,
        )

    receipt = CustomStockReceiptInput(
        kind="custom",
        input_quantity="10",
        input_unit="piece",
        total_cost_paise=1000,
        selling_price_paise=150,
    )
    assert receipt.selling_price_paise == 150
    assert receipt.total_cost_paise == 1000


@pytest.mark.asyncio
async def test_stock_adjustments_and_idempotency() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap owner & store
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner",
            phone="+919777777777",
            store_name="Inventory Test Store",
        )

        # Create product with 10 pieces opening stock
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Organic Soap",
                "barcode": "SOAP001",
                "cost_price_paise": 800,
                "default_selling_price_paise": 1000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 10,
                "selling_options": [
                    {
                        "label": "1 piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod_id = prod_res.json()["id"]

        # Missing Idempotency-Key -> 400
        no_key_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers=headers,
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert no_key_res.status_code == 400
        assert no_key_res.json()["error"]["code"] == "idempotency_key_required"

        # Invalid Idempotency-Key -> 400
        bad_key_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": "not-a-uuid"},
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert bad_key_res.status_code == 400
        assert bad_key_res.json()["error"]["code"] == "invalid_idempotency_key"

        # 1. Addition of 5 pieces with Idempotency Key 1
        key1 = str(uuid.uuid4())
        add_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": key1},
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert add_res.status_code == 200
        add_data = add_res.json()
        assert add_data["previous_stock_base_quantity"] == 10
        assert add_data["new_stock_base_quantity"] == 15
        assert add_data["ledger_entry"]["type"] == "addition"
        assert add_data["ledger_entry"]["receipt_selling_price_paise"] is None
        assert add_data["ledger_entry"]["receipt_selling_price_basis_base_quantity"] is None
        assert add_data["ledger_entry"]["receipt_primary_selling_option_id"] is None

        # 2. Replay with exact same key1 and payload -> returns same result without double add
        replay_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": key1},
            json={
                "delta_base_quantity": 5,
                "type": "addition",
                "reason": "Restocked shipment",
            },
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["new_stock_base_quantity"] == 15

        # 3. Reusing key1 with DIFFERENT payload -> 409 idempotency conflict
        conflict_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": key1},
            json={
                "delta_base_quantity": 8,
                "type": "addition",
                "reason": "Different payload",
            },
        )
        assert conflict_res.status_code == 409
        assert conflict_res.json()["error"]["code"] == "idempotency_conflict"

        # 4. Negative correction without reason -> rejected with 422
        bad_corr = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -2,
                "type": "correction",
                "reason": "",
            },
        )
        assert bad_corr.status_code == 422

        # Positive corrections are audit events too and require an explanation.
        positive_corr_without_reason = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": 2,
                "type": "correction",
                "reason": "   ",
            },
        )
        assert positive_corr_without_reason.status_code == 422

        # Database-backed text limits must be enforced at the API boundary.
        # Otherwise an oversized mobile payload reaches PostgreSQL as a 500.
        oversized_reason = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": 1,
                "type": "addition",
                "reason": "x" * 256,
            },
        )
        assert oversized_reason.status_code == 422

        # 5. Negative correction with reason -> reduces stock
        corr_res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -3,
                "type": "correction",
                "reason": "Damaged items discarded",
            },
        )
        assert corr_res.status_code == 200
        assert corr_res.json()["previous_stock_base_quantity"] == 15
        assert corr_res.json()["new_stock_base_quantity"] == 12

        # 6. Adjustment resulting in negative stock -> rejected, leaves stock at 12
        excessive = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -20,
                "type": "correction",
                "reason": "Trying to reduce beyond zero",
            },
        )
        assert excessive.status_code == 422
        assert "negative stock" in excessive.json()["error"]["message"]

        # 7. Check ledger history
        ledger_res = await client.get(
            f"/api/v1/products/{prod_id}/ledger",
            headers=headers,
        )
        assert ledger_res.status_code == 200
        entries = ledger_res.json()
        assert len(entries) == 3  # opening (10), addition (5), correction (-3)
        assert entries[0]["type"] == "correction"
        assert entries[0]["delta_base_quantity"] == -3
        assert entries[1]["type"] == "addition"
        assert entries[1]["delta_base_quantity"] == 5
        assert entries[2]["type"] == "opening"
        assert entries[2]["delta_base_quantity"] == 10


@pytest.mark.asyncio
async def test_pack_receipt_computes_delta_and_records_input() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-pack",
            phone="+919777777701",
            store_name="Pack Receipt Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Basmati Rice",
                "base_unit": "gram",
                "cost_price_paise": 5000,
                "cost_basis_base_quantity": 1000,
                "default_selling_price_paise": 6000,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "kind": "measured",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 6000,
                        "priced_base_quantity": 1000,
                    },
                    {
                        "label": "25 kg sack",
                        "kind": "fixed",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 135000,
                        "priced_base_quantity": 25000,
                    },
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        prod_id = prod["id"]
        sack_opt = next(o for o in prod["selling_options"] if o["label"] == "25 kg sack")

        receipt_key = str(uuid.uuid4())
        receipt_body = {
            "type": "addition",
            "receipt": {
                "kind": "pack",
                "selling_option_id": sack_opt["id"],
                "pack_count": 2,
                "total_cost_paise": 200000,
                "selling_price_paise": 6500,
            },
        }
        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": receipt_key},
            json=receipt_body,
        )
        assert res.status_code == 200
        data = res.json()
        assert data["previous_stock_base_quantity"] == 0
        assert data["new_stock_base_quantity"] == 50000

        entry = data["ledger_entry"]
        assert entry["delta_base_quantity"] == 50000
        assert entry["type"] == "addition"
        assert entry["receipt_kind"] == "pack"
        assert entry["receipt_selling_option_id"] == sack_opt["id"]
        assert entry["receipt_input_quantity"] in ("2", "2.0", "2.000000")
        assert entry["receipt_unit_label"] == "25 kg sack"
        assert entry["receipt_unit_base_quantity"] == 25000
        assert entry["receipt_total_cost_paise"] == 200000
        primary_opt = next(o for o in prod["selling_options"] if o["label"] == "1 kg")
        assert entry["receipt_selling_price_paise"] == 6500
        assert entry["receipt_selling_price_basis_base_quantity"] == 1000
        assert entry["receipt_primary_selling_option_id"] == primary_opt["id"]

        replay = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": receipt_key},
            json=receipt_body,
        )
        assert replay.status_code == 200
        assert replay.json() == data

        current = (await client.get(f"/api/v1/products/{prod_id}", headers=headers)).json()
        assert current["stock_base_quantity"] == 50000
        assert current["cost_price_paise"] == 200000
        assert current["cost_basis_base_quantity"] == 50000
        assert current["default_selling_price_paise"] == 6500
        options = {option["label"]: option for option in current["selling_options"]}
        assert options["1 kg"]["price_paise"] == 6500
        assert options["25 kg sack"]["price_paise"] == 135000


@pytest.mark.asyncio
async def test_custom_receipt_converts_exact_decimal() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-custom",
            phone="+919777777702",
            store_name="Custom Receipt Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Wheat Flour",
                "base_unit": "gram",
                "cost_price_paise": 3000,
                "cost_basis_base_quantity": 1000,
                "default_selling_price_paise": 4000,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "kind": "measured",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 4000,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        product = prod_res.json()
        prod_id = product["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "7.5",
                    "input_unit": "kilogram",
                    "total_cost_paise": 30000,
                    "selling_price_paise": 4500,
                },
            },
        )
        assert res.status_code == 200
        data = res.json()
        assert data["new_stock_base_quantity"] == 7500
        entry = data["ledger_entry"]
        assert entry["delta_base_quantity"] == 7500
        assert entry["receipt_kind"] == "custom"
        assert entry["receipt_input_quantity"] == "7.5"
        assert entry["receipt_input_unit"] == "kilogram"
        assert entry["receipt_total_cost_paise"] == 30000
        assert entry["receipt_selling_price_paise"] == 4500
        assert entry["receipt_selling_price_basis_base_quantity"] == 1000
        assert entry["receipt_primary_selling_option_id"] == product["selling_options"][0]["id"]

        current = (await client.get(f"/api/v1/products/{prod_id}", headers=headers)).json()
        assert current["cost_price_paise"] == 30000
        assert current["cost_basis_base_quantity"] == 7500
        assert current["default_selling_price_paise"] == 4500
        assert current["selling_options"][0]["price_paise"] == 4500


@pytest.mark.asyncio
async def test_receipt_rejected_on_correction() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-corr",
            phone="+919777777703",
            store_name="Correction Receipt Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Correction Item",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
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
        prod_id = prod_res.json()["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "correction",
                "reason": "Stock take",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "5",
                    "input_unit": "piece",
                    "total_cost_paise": 500,
                    "selling_price_paise": 150,
                },
            },
        )
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_receipt_rejects_client_supplied_delta() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-delta",
            phone="+919777777704",
            store_name="Delta Receipt Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Delta Item",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "opening_stock_base_quantity": 0,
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
        prod_id = prod_res.json()["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "delta_base_quantity": 5,
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "5",
                    "input_unit": "piece",
                    "total_cost_paise": 500,
                    "selling_price_paise": 150,
                },
            },
        )
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_custom_receipt_rejects_unrepresentable_quantity() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-unrep",
            phone="+919777777705",
            store_name="Unrepresentable Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Spices",
                "base_unit": "gram",
                "cost_price_paise": 1000,
                "cost_basis_base_quantity": 100,
                "default_selling_price_paise": 1200,
                "opening_stock_base_quantity": 1000,
                "selling_options": [
                    {
                        "label": "100 g",
                        "kind": "measured",
                        "base_units_per_input_unit": 100,
                        "price_paise": 1200,
                        "priced_base_quantity": 100,
                    }
                ],
            },
        )
        prod_id = prod_res.json()["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "0.0005",
                    "input_unit": "kilogram",
                    "total_cost_paise": 1,
                    "selling_price_paise": 1,
                },
            },
        )
        assert res.status_code == 422

        get_res = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert get_res.json()["stock_base_quantity"] == 1000


@pytest.mark.asyncio
async def test_piece_receipt_rejects_fraction() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-fraction",
            phone="+919777777706",
            store_name="Fraction Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Biscuits",
                "base_unit": "piece",
                "cost_price_paise": 10,
                "default_selling_price_paise": 20,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 20,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        prod_id = prod_res.json()["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "1.5",
                    "input_unit": "piece",
                    "total_cost_paise": 150,
                    "selling_price_paise": 200,
                },
            },
        )
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_custom_receipt_rejects_wrong_unit_family() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-family",
            phone="+919777777707",
            store_name="Family Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Sugar",
                "base_unit": "gram",
                "cost_price_paise": 40,
                "default_selling_price_paise": 50,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "kind": "measured",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 50,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        prod_id = prod_res.json()["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "2",
                    "input_unit": "litre",
                    "total_cost_paise": 200,
                    "selling_price_paise": 300,
                },
            },
        )
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_receipt_rejects_option_of_another_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-other-prod",
            phone="+919777777708",
            store_name="Other Prod Store",
        )

        p1_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Product 1",
                "base_unit": "piece",
                "cost_price_paise": 10,
                "default_selling_price_paise": 20,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 20,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        p1_id = p1_res.json()["id"]

        p2_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Product 2",
                "base_unit": "piece",
                "cost_price_paise": 10,
                "default_selling_price_paise": 20,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Pack 10",
                        "kind": "fixed",
                        "base_units_per_input_unit": 10,
                        "price_paise": 180,
                        "priced_base_quantity": 10,
                    }
                ],
            },
        )
        p2_opt = p2_res.json()["selling_options"][0]

        res = await client.post(
            f"/api/v1/products/{p1_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "pack",
                    "selling_option_id": p2_opt["id"],
                    "pack_count": 1,
                    "total_cost_paise": 100,
                    "selling_price_paise": 200,
                },
            },
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_stock_receipt"


@pytest.mark.asyncio
async def test_receipt_rejects_inactive_pack_option() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-inactive",
            phone="+919777777709",
            store_name="Inactive Opt Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Product Inactive",
                "base_unit": "piece",
                "cost_price_paise": 10,
                "default_selling_price_paise": 20,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 20,
                        "priced_base_quantity": 1,
                    },
                    {
                        "label": "Pack 5",
                        "kind": "fixed",
                        "base_units_per_input_unit": 5,
                        "price_paise": 90,
                        "priced_base_quantity": 5,
                    },
                ],
            },
        )
        prod = prod_res.json()
        opt_1pc = next(o for o in prod["selling_options"] if o["label"] == "1 pc")
        opt_pack = next(o for o in prod["selling_options"] if o["label"] == "Pack 5")

        # Update product to retire Pack 5
        upd_res = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_options": [
                    {
                        "id": opt_1pc["id"],
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 20,
                        "priced_base_quantity": 1,
                        "is_active": True,
                    },
                    {**opt_pack, "is_active": False},
                ]
            },
        )
        assert upd_res.status_code == 200

        res = await client.post(
            f"/api/v1/products/{prod['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "pack",
                    "selling_option_id": opt_pack["id"],
                    "pack_count": 1,
                    "total_cost_paise": 100,
                    "selling_price_paise": 200,
                },
            },
        )
        assert res.status_code == 422


@pytest.mark.asyncio
async def test_receipt_without_active_primary_option_changes_nothing() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-no-primary",
            phone="+919777777711",
            store_name="No Primary Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Unpriced Item",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 0,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert created.status_code == 201
        product = created.json()
        async with async_session_factory() as session:
            await session.execute(
                update(SellingOption)
                .where(SellingOption.product_id == uuid.UUID(product["id"]))
                .values(is_active=False)
            )
            await session.commit()

        receipt = await client.post(
            f"/api/v1/products/{product['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "10",
                    "input_unit": "piece",
                    "total_cost_paise": 50000,
                    "selling_price_paise": 6000,
                },
            },
        )
        assert receipt.status_code == 422
        assert receipt.json()["error"]["code"] == "invalid_stock_receipt"

        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["stock_base_quantity"] == 0
        assert current["cost_price_paise"] == 0
        assert current["default_selling_price_paise"] == 0


@pytest.mark.asyncio
async def test_receipt_updates_cost_basis_and_correction_keeps_latest_prices() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-owner-cost",
            phone="+919777777710",
            store_name="Cost Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Tea",
                "base_unit": "gram",
                "cost_price_paise": 1000,
                "cost_basis_base_quantity": 1000,
                "default_selling_price_paise": 1200,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "kind": "measured",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 1200,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        prod = prod_res.json()
        prod_id = prod["id"]

        res = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "10",
                    "input_unit": "kilogram",
                    "total_cost_paise": 50000,
                    "selling_price_paise": 60000,
                },
            },
        )
        assert res.status_code == 200

        get_res = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert get_res.status_code == 200
        pdata = get_res.json()
        assert pdata["cost_price_paise"] == 50000
        assert pdata["cost_basis_base_quantity"] == 10000
        assert pdata["default_selling_price_paise"] == 60000
        assert pdata["selling_options"][0]["price_paise"] == 60000

        correction = await client.post(
            f"/api/v1/products/{prod_id}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "correction",
                "delta_base_quantity": -1000,
                "reason": "Damaged stock",
            },
        )
        assert correction.status_code == 200
        corrected = (await client.get(f"/api/v1/products/{prod_id}", headers=headers)).json()
        assert corrected["cost_price_paise"] == 50000
        assert corrected["cost_basis_base_quantity"] == 10000
        assert corrected["default_selling_price_paise"] == 60000
        assert corrected["selling_options"][0]["price_paise"] == 60000


@pytest.mark.asyncio
async def test_receipt_onto_negative_stock_and_removal_refusal() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="inv-neg-owner",
            phone="+919777777799",
            store_name="Negative Stock Inventory Store",
        )

        async def _create_zero_piece(name: str) -> dict[str, Any]:
            res = await client.post(
                "/api/v1/products",
                headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
                json={
                    "name": name,
                    "base_unit": "piece",
                    "cost_price_paise": 500,
                    "default_selling_price_paise": 1000,
                    "opening_stock_base_quantity": 0,
                    "selling_options": [
                        {
                            "label": "1 piece",
                            "kind": "fixed",
                            "base_units_per_input_unit": 1,
                            "price_paise": 1000,
                            "priced_base_quantity": 1,
                        }
                    ],
                },
            )
            assert res.status_code == 201, res.text
            return cast(dict[str, Any], res.json())

        async def _sell(option_id: str, qty: int) -> None:
            bill = (
                await client.post(
                    "/api/v1/bills",
                    headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
                )
            ).json()
            line_res = await client.post(
                f"/api/v1/bills/{bill['id']}/lines",
                headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
                json={"selling_option_id": option_id, "base_quantity": qty},
            )
            assert line_res.status_code == 200, line_res.text
            chk_res = await client.post(
                f"/api/v1/bills/{bill['id']}/checkout",
                headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
                json={"method": "cash", "amount_tendered_paise": qty * 1000},
            )
            assert chk_res.status_code == 200, chk_res.text

        prod_a = await _create_zero_piece("Soap A")
        prod_b = await _create_zero_piece("Soap B")
        await _sell(prod_a["selling_options"][0]["id"], 3)
        await _sell(prod_b["selling_options"][0]["id"], 5)

        # Removal starting below zero is refused
        refused_neg = await client.post(
            f"/api/v1/products/{prod_a['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "correction",
                "delta_base_quantity": -1,
                "reason": "Damaged unit",
            },
        )
        assert refused_neg.status_code == 422
        assert "negative stock" in refused_neg.json()["error"]["message"]

        # Receipt of 10 onto -3 gives 7
        receipt_positive = await client.post(
            f"/api/v1/products/{prod_a['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "10",
                    "input_unit": "piece",
                    "total_cost_paise": 8000,
                    "selling_price_paise": 1000,
                },
            },
        )
        assert receipt_positive.status_code == 200, receipt_positive.text
        assert receipt_positive.json()["previous_stock_base_quantity"] == -3
        assert receipt_positive.json()["new_stock_base_quantity"] == 7

        # Removal past zero from positive stock (7 - 10) is still refused
        refused_past_zero = await client.post(
            f"/api/v1/products/{prod_a['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "correction",
                "delta_base_quantity": -10,
                "reason": "Count mismatch",
            },
        )
        assert refused_past_zero.status_code == 422
        assert "negative stock" in refused_past_zero.json()["error"]["message"]

        # Receipt that leaves stock still negative (-5 + 2 = -3) also succeeds
        receipt_still_neg = await client.post(
            f"/api/v1/products/{prod_b['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "type": "addition",
                "receipt": {
                    "kind": "custom",
                    "input_quantity": "2",
                    "input_unit": "piece",
                    "total_cost_paise": 1600,
                    "selling_price_paise": 1000,
                },
            },
        )
        assert receipt_still_neg.status_code == 200, receipt_still_neg.text
        assert receipt_still_neg.json()["previous_stock_base_quantity"] == -5
        assert receipt_still_neg.json()["new_stock_base_quantity"] == -3
