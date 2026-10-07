import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app


@pytest.mark.asyncio
async def test_catalog_lifecycle_and_optimistic_concurrency() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Register Owner 1 (Store 1)
        res1 = await client.post(
            "/api/v1/auth/register",
            json={
                "phone_number": "+919123456789",
                "password": "Password12345!",
                "store_name": "Kirana Mart",
            },
        )
        data1 = res1.json()
        token1 = data1["access_token"]
        store1 = data1["store"]["id"]
        headers1 = {"Authorization": f"Bearer {token1}", "X-Store-ID": store1}

        # 2. Register Owner 2 (Store 2)
        res2 = await client.post(
            "/api/v1/auth/register",
            json={
                "phone_number": "+919888888888",
                "password": "Password12345!",
                "store_name": "Competitor Mart",
            },
        )
        data2 = res2.json()
        token2 = data2["access_token"]
        store2 = data2["store"]["id"]
        headers2 = {"Authorization": f"Bearer {token2}", "X-Store-ID": store2}

        # 3. Create product in Store 1 with opening stock and selling options
        prod_payload = {
            "name": "Basmati Rice",
            "barcode": "8901234567890",
            "cost_price_paise": 4000,
            "default_selling_price_paise": 5300,
            "base_unit": "gram",
            "opening_stock_base_quantity": 50000,
            "selling_options": [
                {
                    "label": "1 kg",
                    "base_units_per_input_unit": 1000,
                    "price_paise": 5300,
                    "priced_base_quantity": 1000,
                    "sort_order": 0,
                },
                {
                    "label": "500 g",
                    "base_units_per_input_unit": 500,
                    "price_paise": 2700,
                    "priced_base_quantity": 500,
                    "sort_order": 1,
                },
            ],
        }
        create_res = await client.post(
            "/api/v1/products",
            headers=headers1,
            json=prod_payload,
        )
        assert create_res.status_code == 201, create_res.text
        prod = create_res.json()
        prod_id = prod["id"]
        assert prod["name"] == "Basmati Rice"
        assert prod["stock_base_quantity"] == 50000
        assert prod["version"] == 1
        assert len(prod["selling_options"]) == 2
        assert create_res.headers["etag"] == '"1"'

        # 4. Same barcode in Store 1 -> 409 Conflict
        dup_res = await client.post(
            "/api/v1/products",
            headers=headers1,
            json=prod_payload,
        )
        assert dup_res.status_code == 409
        assert dup_res.json()["error"]["code"] == "duplicate_barcode"

        # 5. Same barcode in Store 2 -> 201 OK (tenant scoped uniqueness)
        store2_prod_res = await client.post(
            "/api/v1/products",
            headers=headers2,
            json=prod_payload,
        )
        assert store2_prod_res.status_code == 201

        # 6. Lookup by barcode in Store 1
        barcode_res = await client.get(
            "/api/v1/products/by-barcode/8901234567890",
            headers=headers1,
        )
        assert barcode_res.status_code == 200
        assert barcode_res.json()["id"] == prod_id

        # 7. Search listing
        search_res = await client.get(
            "/api/v1/products?query=Basmati",
            headers=headers1,
        )
        assert search_res.status_code == 200
        assert len(search_res.json()["items"]) == 1

        # 8. Optimistic concurrency: Stale version in If-Match -> 409
        stale_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "If-Match": '"999"'},
            json={"name": "Updated Basmati Rice"},
        )
        assert stale_res.status_code == 409
        assert stale_res.json()["error"]["code"] == "version_conflict"

        # 9. Base unit cannot be changed if ledger entries exist
        base_unit_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "If-Match": '"1"'},
            json={"base_unit": "piece"},
        )
        assert base_unit_res.status_code == 422
        assert "Cannot change product base unit" in base_unit_res.json()["error"]["message"]

        # 10. Valid update with correct If-Match -> bumps version
        update_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "If-Match": '"1"'},
            json={"name": "Premium Basmati Rice", "cost_price_paise": 4200},
        )
        assert update_res.status_code == 200
        updated_prod = update_res.json()
        assert updated_prod["name"] == "Premium Basmati Rice"
        assert updated_prod["cost_price_paise"] == 4200
        assert updated_prod["version"] == 2
        assert update_res.headers["etag"] == '"2"'
