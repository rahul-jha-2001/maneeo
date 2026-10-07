import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app


@pytest.mark.asyncio
async def test_mobile_snapshot_import_lifecycle() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Register new owner with fresh empty store
        unique_phone = f"+9198{uuid.uuid4().int % 100000000:08d}"
        reg_res = await client.post(
            "/api/v1/auth/register",
            headers={"Idempotency-Key": str(uuid.uuid4())},
            json={
                "phone_number": unique_phone,
                "password": "Password12345!",
                "name": "Snapshot Owner",
                "store_name": "Imported Store",
            },
        )
        assert reg_res.status_code == 201
        token = reg_res.json()["access_token"]
        store_id = reg_res.json()["store"]["id"]
        headers = {"Authorization": f"Bearer {token}", "X-Store-ID": store_id}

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

        # 3. Post snapshot import
        import_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers=headers,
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
            headers=headers,
            json=valid_payload,
        )
        assert replay_res.status_code == 200
        assert replay_res.json()["import_id"] == import_id

        # 6. Rejection with new import_id on populated store
        different_payload = {**valid_payload, "import_id": str(uuid.uuid4())}
        conflict_res = await client.post(
            "/api/v1/imports/mobile-snapshot",
            headers=headers,
            json=different_payload,
        )
        assert conflict_res.status_code == 409
        assert conflict_res.json()["error"]["code"] == "store_not_empty"


@pytest.mark.asyncio
async def test_mobile_snapshot_import_validation_rejection() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Register new empty store
        unique_phone = f"+9198{uuid.uuid4().int % 100000000:08d}"
        reg_res = await client.post(
            "/api/v1/auth/register",
            headers={"Idempotency-Key": str(uuid.uuid4())},
            json={
                "phone_number": unique_phone,
                "password": "Password12345!",
                "name": "Invalid Snapshot Owner",
                "store_name": "Invalid Mart",
            },
        )
        headers = {
            "Authorization": f"Bearer {reg_res.json()['access_token']}",
            "X-Store-ID": reg_res.json()["store"]["id"],
        }

        # Snapshot with mismatching balance (claims 1000, ledger deltas sum to 800)
        prod_id = str(uuid.uuid4())
        opt_id = str(uuid.uuid4())
        mismatched_payload = {
            "import_id": str(uuid.uuid4()),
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
            headers=headers,
            json=mismatched_payload,
        )
        assert res.status_code == 422
        assert "does not match sum of ledger deltas" in res.json()["error"]["message"]

        # Ensure nothing was written to the store
        prod_check = await client.get("/api/v1/products", headers=headers)
        assert len(prod_check.json()["items"]) == 0
