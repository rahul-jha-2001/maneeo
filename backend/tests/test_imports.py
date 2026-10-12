import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_mobile_snapshot_import_lifecycle() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Bootstrap new owner with fresh empty store
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="snapshot-owner",
            phone="+919876540003",
            store_name="Imported Store",
        )

        # 2. Prepare valid mobile snapshot payload
        import_id = str(uuid.uuid4())
        prod_id = str(uuid.uuid4())
        opt_id = str(uuid.uuid4())
        bill_id = str(uuid.uuid4())
        line_id = str(uuid.uuid4())
        opening_tx_id = str(uuid.uuid4())
        sale_tx_id = str(uuid.uuid4())

        valid_payload = {
            "import_id": import_id,
            "products": [
                {
                    "id": prod_id,
                    "name": "Imported Basmati Rice",
                    "barcode": "8905556667778",
                    "category": "Grains",
                    "cost_price_paise": 6000,
                    "default_selling_price_paise": 9000,
                    "base_unit": "gram",
                    "stock_base_quantity": 4000,  # 5000 opening - 1000 sold = 4000
                    "low_stock_threshold": 1000,
                }
            ],
            "selling_options": [
                {
                    "id": opt_id,
                    "product_id": prod_id,
                    "label": "1 kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 9000,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                }
            ],
            "stock_transactions": [
                {
                    "id": opening_tx_id,
                    "product_id": prod_id,
                    "delta_base_quantity": 5000,
                    "type": "opening",
                    "reason": "Initial mobile stock",
                },
                {
                    "id": sale_tx_id,
                    "product_id": prod_id,
                    "delta_base_quantity": -1000,
                    "type": "sale",
                    "bill_id": bill_id,
                    "reason": "Sale on mobile bill #1",
                },
            ],
            "bills": [
                {
                    "id": bill_id,
                    "number": 1,
                    "status": "completed",
                    "total_paise": 9000,
                }
            ],
            "bill_lines": [
                {
                    "id": line_id,
                    "bill_id": bill_id,
                    "product_id": prod_id,
                    "product_name": "Imported Basmati Rice",
                    "selling_option_id": opt_id,
                    "selling_option_label": "1 kg",
                    "base_units_per_input_unit": 1000,
                    "base_quantity": 1000,
                    "unit_price_paise": 9000,
                    "priced_base_quantity": 1000,
                    "line_total_paise": 9000,
                }
            ],
        }

        # 3a. Missing Idempotency-Key -> 400
        res_no_key = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers=headers,
            json=valid_payload,
        )
        assert res_no_key.status_code == 400
        assert res_no_key.json()["error"]["code"] == "idempotency_key_required"

        # 3b. Post snapshot import
        import_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=valid_payload,
        )
        assert import_res.status_code == 200, import_res.text
        data = import_res.json()
        assert data["import_id"] == import_id
        assert data["products_count"] == 1
        assert data["selling_options_count"] == 1
        assert data["ledger_entries_count"] == 2
        assert data["bills_count"] == 1
        assert data["bill_lines_count"] == 1

        # 4. Verify entities are queryable
        prod_get = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert prod_get.status_code == 200
        assert prod_get.json()["name"] == "Imported Basmati Rice"
        assert prod_get.json()["stock_base_quantity"] == 4000

        bill_get = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert bill_get.status_code == 200
        assert bill_get.json()["total_paise"] == 9000
        assert len(bill_get.json()["lines"]) == 1

        ledger_get = await client.get(f"/api/v1/products/{prod_id}/ledger", headers=headers)
        assert ledger_get.status_code == 200
        assert len(ledger_get.json()) == 2

        # 5. Idempotent replay with same import_id
        replay_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=valid_payload,
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["import_id"] == import_id

        # 6. Rejection with new import_id on populated store
        new_import_id = str(uuid.uuid4())
        different_payload = {**valid_payload, "import_id": new_import_id}
        conflict_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": new_import_id},
            json=different_payload,
        )
        assert conflict_res.status_code == 409
        assert conflict_res.json()["error"]["code"] == "store_not_empty"


@pytest.mark.asyncio
async def test_mobile_snapshot_import_validation_rejection() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Bootstrap new empty store
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="invalid-snapshot-owner",
            phone="+919876540004",
            store_name="Invalid Mart",
        )

        # Snapshot with mismatching balance (claims 1000, ledger deltas sum to 800)
        prod_id = str(uuid.uuid4())
        opt_id = str(uuid.uuid4())
        import_id = str(uuid.uuid4())
        mismatched_payload = {
            "import_id": import_id,
            "products": [
                {
                    "id": prod_id,
                    "name": "Mismatched Product",
                    "cost_price_paise": 100,
                    "default_selling_price_paise": 200,
                    "base_unit": "piece",
                    "stock_base_quantity": 1000,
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
                    "id": str(uuid.uuid4()),
                    "product_id": prod_id,
                    "delta_base_quantity": 800,  # 800 != 1000!
                    "type": "opening",
                }
            ],
            "bills": [],
            "bill_lines": [],
        }

        res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=mismatched_payload,
        )
        assert res.status_code == 422
        assert "does not match sum of ledger deltas" in res.json()["error"]["message"]

        # Ensure nothing was written to the store
        prod_check = await client.get("/api/v1/products", headers=headers)
        assert len(prod_check.json()["items"]) == 0


@pytest.mark.asyncio
async def test_mobile_snapshot_rejects_text_larger_than_database_columns() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
    ) as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="oversized-snapshot-owner",
            phone="+919876540007",
            store_name="Oversized Snapshot Mart",
        )
        product_id = str(uuid.uuid4())
        option_id = str(uuid.uuid4())
        import_id = str(uuid.uuid4())

        response = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json={
                "import_id": import_id,
                "products": [
                    {
                        "id": product_id,
                        "name": "x" * 256,
                        "base_unit": "piece",
                        "stock_base_quantity": 1,
                    }
                ],
                "selling_options": [
                    {
                        "id": option_id,
                        "product_id": product_id,
                        "label": "Piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 100,
                        "priced_base_quantity": 1,
                    }
                ],
                "ledger_entries": [
                    {
                        "id": str(uuid.uuid4()),
                        "product_id": product_id,
                        "delta_base_quantity": 1,
                        "type": "opening",
                    }
                ],
                "bills": [],
                "bill_lines": [],
            },
        )

        assert response.status_code == 422, response.text


@pytest.mark.asyncio
async def test_mobile_snapshot_rejects_bill_line_option_from_another_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cross-product-snapshot-owner",
            phone="+919876540006",
            store_name="Cross Product Import Mart",
        )

        first_product_id = str(uuid.uuid4())
        second_product_id = str(uuid.uuid4())
        first_option_id = str(uuid.uuid4())
        second_option_id = str(uuid.uuid4())
        bill_id = str(uuid.uuid4())
        import_id = str(uuid.uuid4())
        payload = {
            "import_id": import_id,
            "products": [
                {
                    "id": first_product_id,
                    "name": "Product A",
                    "base_unit": "piece",
                    "stock_base_quantity": 1,
                },
                {
                    "id": second_product_id,
                    "name": "Product B",
                    "base_unit": "piece",
                    "stock_base_quantity": 1,
                },
            ],
            "selling_options": [
                {
                    "id": first_option_id,
                    "product_id": first_product_id,
                    "label": "A piece",
                    "base_units_per_input_unit": 1,
                    "price_paise": 100,
                    "priced_base_quantity": 1,
                },
                {
                    "id": second_option_id,
                    "product_id": second_product_id,
                    "label": "B piece",
                    "base_units_per_input_unit": 1,
                    "price_paise": 200,
                    "priced_base_quantity": 1,
                },
            ],
            "ledger_entries": [
                {
                    "id": str(uuid.uuid4()),
                    "product_id": first_product_id,
                    "delta_base_quantity": 1,
                    "type": "opening",
                },
                {
                    "id": str(uuid.uuid4()),
                    "product_id": second_product_id,
                    "delta_base_quantity": 1,
                    "type": "opening",
                },
            ],
            "bills": [
                {
                    "id": bill_id,
                    "number": 1,
                    "status": "draft",
                    "total_paise": 200,
                }
            ],
            "bill_lines": [
                {
                    "id": str(uuid.uuid4()),
                    "bill_id": bill_id,
                    "product_id": first_product_id,
                    "product_name": "Product A",
                    "selling_option_id": second_option_id,
                    "selling_option_label": "B piece",
                    "base_units_per_input_unit": 1,
                    "base_quantity": 1,
                    "unit_price_paise": 200,
                    "priced_base_quantity": 1,
                    "line_total_paise": 200,
                }
            ],
        }

        response = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=payload,
        )

        assert response.status_code == 422, response.text
        assert response.json()["error"]["code"] == "snapshot_relationship_invalid"

        products = await client.get("/api/v1/products", headers=headers)
        assert products.json()["items"] == []


@pytest.mark.asyncio
async def test_snapshot_without_kinds_imports_with_derived_kinds() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="derived-kinds-owner",
            phone="+919876540008",
            store_name="Derived Kinds Mart",
        )

        prod_id = str(uuid.uuid4())
        opt1_id = str(uuid.uuid4())
        opt2_id = str(uuid.uuid4())
        import_id = str(uuid.uuid4())

        payload = {
            "import_id": import_id,
            "products": [
                {
                    "id": prod_id,
                    "name": "Loose Basmati Rice",
                    "category": "Grains",
                    "cost_price_paise": 6000,
                    "default_selling_price_paise": 9000,
                    "base_unit": "gram",
                    "stock_base_quantity": 5000,
                }
            ],
            "selling_options": [
                {
                    "id": opt1_id,
                    "product_id": prod_id,
                    "label": "1 kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 9000,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                    # Note: kind is intentionally omitted
                },
                {
                    "id": opt2_id,
                    "product_id": prod_id,
                    "label": "500 g",
                    "base_units_per_input_unit": 500,
                    "price_paise": 4800,
                    "priced_base_quantity": 500,
                    "sort_order": 1,
                    # Note: kind is intentionally omitted
                },
            ],
            "ledger_entries": [
                {
                    "id": str(uuid.uuid4()),
                    "product_id": prod_id,
                    "delta_base_quantity": 5000,
                    "type": "opening",
                }
            ],
            "bills": [],
            "bill_lines": [],
        }

        response = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=payload,
        )
        assert response.status_code == 200, response.text

        prod_res = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert prod_res.status_code == 200
        prod_data = prod_res.json()
        assert prod_data["cost_basis_base_quantity"] == 1000

        options = prod_data["selling_options"]
        assert len(options) == 2
        # First option should be derived as measured, second as fixed
        assert options[0]["id"] == opt1_id
        assert options[0]["kind"] == "measured"
        assert options[1]["id"] == opt2_id
        assert options[1]["kind"] == "fixed"


@pytest.mark.asyncio
async def test_imported_barcode_resolves() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="barcode-resolve-owner",
            phone="+919876540009",
            store_name="Barcode Resolve Mart",
        )

        prod_id = str(uuid.uuid4())
        opt_id = str(uuid.uuid4())
        import_id = str(uuid.uuid4())
        barcode = "8905556667779"

        payload = {
            "import_id": import_id,
            "products": [
                {
                    "id": prod_id,
                    "name": "Barcode Tea",
                    "barcode": barcode,
                    "category": "Beverages",
                    "cost_price_paise": 2000,
                    "default_selling_price_paise": 3000,
                    "base_unit": "piece",
                    "stock_base_quantity": 10,
                }
            ],
            "selling_options": [
                {
                    "id": opt_id,
                    "product_id": prod_id,
                    "label": "1 packet",
                    "base_units_per_input_unit": 1,
                    "price_paise": 3000,
                    "priced_base_quantity": 1,
                    "sort_order": 0,
                }
            ],
            "ledger_entries": [
                {
                    "id": str(uuid.uuid4()),
                    "product_id": prod_id,
                    "delta_base_quantity": 10,
                    "type": "opening",
                }
            ],
            "bills": [],
            "bill_lines": [],
        }

        import_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=payload,
        )
        assert import_res.status_code == 200, import_res.text

        resolve_res = await client.get(
            f"/api/v1/barcodes/resolve?code={barcode}",
            headers=headers,
        )
        assert resolve_res.status_code == 200, resolve_res.text
        resolve_data = resolve_res.json()
        assert resolve_data["resolution"] == "store_assignment"
        assert resolve_data["product"]["id"] == prod_id
        assert resolve_data["selling_option_id"] is None


@pytest.mark.asyncio
async def test_imported_bill_lines_carry_option_kind() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="bill-lines-owner",
            phone="+919876540010",
            store_name="Bill Lines Mart",
        )

        prod_id = str(uuid.uuid4())
        opt_id = str(uuid.uuid4())
        bill_id = str(uuid.uuid4())
        line_id = str(uuid.uuid4())
        import_id = str(uuid.uuid4())

        payload = {
            "import_id": import_id,
            "products": [
                {
                    "id": prod_id,
                    "name": "Sugar",
                    "category": "Pantry",
                    "cost_price_paise": 4000,
                    "default_selling_price_paise": 5000,
                    "base_unit": "gram",
                    "stock_base_quantity": 2000,
                }
            ],
            "selling_options": [
                {
                    "id": opt_id,
                    "product_id": prod_id,
                    "label": "1 kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 5000,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                }
            ],
            "ledger_entries": [
                {
                    "id": str(uuid.uuid4()),
                    "product_id": prod_id,
                    "delta_base_quantity": 3000,
                    "type": "opening",
                },
                {
                    "id": str(uuid.uuid4()),
                    "product_id": prod_id,
                    "delta_base_quantity": -1000,
                    "type": "sale",
                    "bill_id": bill_id,
                },
            ],
            "bills": [
                {
                    "id": bill_id,
                    "number": 1,
                    "status": "completed",
                    "total_paise": 5000,
                }
            ],
            "bill_lines": [
                {
                    "id": line_id,
                    "bill_id": bill_id,
                    "product_id": prod_id,
                    "product_name": "Sugar",
                    "selling_option_id": opt_id,
                    "selling_option_label": "1 kg",
                    # selling_option_kind and product_base_unit omitted
                    "base_units_per_input_unit": 1000,
                    "base_quantity": 1000,
                    "unit_price_paise": 5000,
                    "priced_base_quantity": 1000,
                    "line_total_paise": 5000,
                }
            ],
        }

        import_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers={**headers, "Idempotency-Key": import_id},
            json=payload,
        )
        assert import_res.status_code == 200, import_res.text

        bill_res = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert bill_res.status_code == 200, bill_res.text
        lines = bill_res.json()["lines"]
        assert len(lines) == 1
        assert lines[0]["selling_option_kind"] == "measured"
        assert lines[0]["product_base_unit"] == "gram"
