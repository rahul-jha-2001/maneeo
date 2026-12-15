import uuid

import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_optional_hsn_is_trimmed_and_can_be_cleared() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-hsn-round-trip",
            phone="+919100000099",
            store_name="HSN Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Pain Relief Tablets",
                "hsn_code": "  30049099  ",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "tablet",
                        "base_units_per_input_unit": 1,
                        "price_paise": 0,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert created.status_code == 201, created.text
        product = created.json()
        assert product["hsn_code"] == "30049099"

        cleared = await client.patch(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "Idempotency-Key": str(uuid.uuid4()),
                "If-Match": f'"{product["version"]}"',
            },
            json={"hsn_code": "   "},
        )
        assert cleared.status_code == 200, cleared.text
        assert cleared.json()["hsn_code"] is None


@pytest.mark.asyncio
async def test_catalog_lifecycle_and_optimistic_concurrency() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Bootstrap Owner 1 (Store 1)
        _, _, headers1 = await bootstrap_test_store(
            client=client,
            uid="owner-1",
            phone="+919123456789",
            store_name="Kirana Mart",
        )

        # 2. Bootstrap Owner 2 (Store 2)
        _, _, headers2 = await bootstrap_test_store(
            client=client,
            uid="owner-2",
            phone="+919888888888",
            store_name="Competitor Mart",
        )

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

        # 3a. Missing Idempotency-Key -> 400
        res_no_idem = await client.post(
            "/api/v1/products",
            headers=headers1,
            json=prod_payload,
        )
        assert res_no_idem.status_code == 400
        assert res_no_idem.json()["error"]["code"] == "idempotency_key_required"

        # 3b. Successful creation
        create_res = await client.post(
            "/api/v1/products",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4())},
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
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4())},
            json=prod_payload,
        )
        assert dup_res.status_code == 409
        assert dup_res.json()["error"]["code"] == "duplicate_barcode"

        # 5. Same barcode in Store 2 -> 201 OK (tenant scoped uniqueness)
        store2_prod_res = await client.post(
            "/api/v1/products",
            headers={**headers2, "Idempotency-Key": str(uuid.uuid4())},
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

        # 8a. Update missing If-Match -> 428 Precondition Required
        no_match_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "Updated Basmati Rice"},
        )
        assert no_match_res.status_code == 428
        assert no_match_res.json()["error"]["code"] == "precondition_required"

        # 8b. Update invalid If-Match -> 400 Invalid If-Match
        bad_match_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4()), "If-Match": "invalid"},
            json={"name": "Updated Basmati Rice"},
        )
        assert bad_match_res.status_code == 400
        assert bad_match_res.json()["error"]["code"] == "invalid_if_match"

        # 8c. Stale version in If-Match -> 409 Conflict
        stale_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4()), "If-Match": '"999"'},
            json={"name": "Updated Basmati Rice"},
        )
        assert stale_res.status_code == 409
        assert stale_res.json()["error"]["code"] == "version_conflict"

        # 9. Base unit cannot be changed if ledger entries exist
        base_unit_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4()), "If-Match": '"1"'},
            json={"base_unit": "piece"},
        )
        assert base_unit_res.status_code == 422
        assert "Cannot change base unit" in base_unit_res.json()["error"]["message"]
        assert base_unit_res.json()["error"]["details"]["reason"] == "stock_history"

        # 10. Valid update with correct If-Match -> bumps version
        update_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4()), "If-Match": '"1"'},
            json={"name": "Premium Basmati Rice", "cost_price_paise": 4200},
        )
        assert update_res.status_code == 200
        updated_prod = update_res.json()
        assert updated_prod["name"] == "Premium Basmati Rice"
        assert updated_prod["cost_price_paise"] == 4200
        assert updated_prod["version"] == 2
        assert update_res.headers["etag"] == '"2"'


@pytest.mark.asyncio
async def test_catalog_pagination_and_validation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pag-owner",
            phone="+919111222333",
            store_name="Pagination Mart",
        )

        # Create 3 products
        for i in range(3):
            prod_res = await client.post(
                "/api/v1/products",
                headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
                json={
                    "name": f"Item {i}",
                    "barcode": f"890100000000{i}",
                    "cost_price_paise": 100,
                    "default_selling_price_paise": 200,
                    "base_unit": "piece",
                    "opening_stock_base_quantity": 10,
                    "selling_options": [
                        {
                            "label": "piece",
                            "base_units_per_input_unit": 1,
                            "price_paise": 200,
                            "priced_base_quantity": 1,
                        }
                    ],
                },
            )
            assert prod_res.status_code == 201

        # Test valid pagination limit=2, offset=0
        page1 = await client.get("/api/v1/products?limit=2&offset=0", headers=headers)
        assert page1.status_code == 200
        p1_data = page1.json()
        assert len(p1_data["items"]) == 2
        assert p1_data["next_cursor"] == "2"

        # Test next page limit=2, offset=2
        page2 = await client.get("/api/v1/products?limit=2&offset=2", headers=headers)
        assert page2.status_code == 200
        p2_data = page2.json()
        assert len(p2_data["items"]) == 1
        assert p2_data["next_cursor"] is None

        # Test cursor query param
        page_cursor = await client.get("/api/v1/products?limit=2&cursor=2", headers=headers)
        assert page_cursor.status_code == 200
        assert len(page_cursor.json()["items"]) == 1

        # Validation: negative offset -> 422
        bad_offset = await client.get("/api/v1/products?offset=-1", headers=headers)
        assert bad_offset.status_code == 422

        # Validation: limit = 0 -> 422
        bad_limit_zero = await client.get("/api/v1/products?limit=0", headers=headers)
        assert bad_limit_zero.status_code == 422

        # Validation: limit > 100 -> 422
        bad_limit_high = await client.get("/api/v1/products?limit=101", headers=headers)
        assert bad_limit_high.status_code == 422

        # Validation: negative limit -> 422
        bad_limit_neg = await client.get("/api/v1/products?limit=-5", headers=headers)
        assert bad_limit_neg.status_code == 422


@pytest.mark.asyncio
async def test_product_edit_updates_existing_selling_option_referenced_by_bill() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
    ) as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="catalog-edit-owner",
            phone="+919111222334",
            store_name="Catalog Edit Mart",
        )

        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Soap",
                "barcode": "8901000000099",
                "base_unit": "piece",
                "opening_stock_base_quantity": 10,
                "selling_options": [
                    {
                        "label": "Piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert created.status_code == 201, created.text
        product = created.json()
        option_id = product["selling_options"][0]["id"]

        draft = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft.status_code == 201, draft.text
        bill = draft.json()
        line_added = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": option_id, "base_quantity": 1},
        )
        assert line_added.status_code == 200, line_added.text

        updated = await client.patch(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{product["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_options": [
                    {
                        "id": option_id,
                        "label": "Single piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1200,
                        "priced_base_quantity": 1,
                        "is_active": True,
                    }
                ]
            },
        )

        assert updated.status_code == 200, updated.text
        updated_option = updated.json()["selling_options"][0]
        assert updated_option["id"] == option_id
        assert updated_option["label"] == "Single piece"
        assert updated_option["price_paise"] == 1200
        assert updated_option["version"] == 2

        bill_after_edit = await client.get(f"/api/v1/bills/{bill['id']}", headers=headers)
        assert bill_after_edit.status_code == 200
        assert bill_after_edit.json()["lines"][0]["unit_price_paise"] == 1000


@pytest.mark.asyncio
async def test_product_create_rejects_blank_names_and_labels_at_api_boundary() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
    ) as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="catalog-validation-owner",
            phone="+919111222335",
            store_name="Catalog Validation Mart",
        )

        blank_name = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "   ",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "Piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 100,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert blank_name.status_code == 422

        blank_label = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Soap",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "   ",
                        "base_units_per_input_unit": 1,
                        "price_paise": 100,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert blank_label.status_code == 422

        duplicate_option_id = str(uuid.uuid4())
        duplicate_options = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Duplicate Option Product",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "id": duplicate_option_id,
                        "label": "First",
                        "base_units_per_input_unit": 1,
                        "price_paise": 100,
                        "priced_base_quantity": 1,
                    },
                    {
                        "id": duplicate_option_id,
                        "label": "Second",
                        "base_units_per_input_unit": 2,
                        "price_paise": 200,
                        "priced_base_quantity": 2,
                    },
                ],
            },
        )
        assert duplicate_options.status_code == 422


@pytest.mark.asyncio
async def test_turning_off_a_billed_option_keeps_it_listed_as_inactive() -> None:
    async with AsyncClient(
        transport=ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
    ) as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="catalog-remove-option-owner",
            phone="+919111222336",
            store_name="Catalog Option Mart",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Rice",
                "base_unit": "gram",
                "opening_stock_base_quantity": 5000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 9000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                    },
                    {
                        "label": "500 g",
                        "base_units_per_input_unit": 500,
                        "price_paise": 4600,
                        "priced_base_quantity": 500,
                        "sort_order": 1,
                    },
                ],
            },
        )
        assert created.status_code == 201, created.text
        product = created.json()
        used_option, retained_option = product["selling_options"]

        draft = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill = draft.json()
        line_added = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": used_option["id"], "base_quantity": 1000},
        )
        assert line_added.status_code == 200, line_added.text

        removed = await client.patch(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{product["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": [retained_option, {**used_option, "is_active": False}]},
        )

        assert removed.status_code == 200, removed.text
        updated_data = removed.json()
        assert len(updated_data["selling_options"]) == 2
        by_id = {o["id"]: o for o in updated_data["selling_options"]}
        assert by_id[retained_option["id"]]["is_active"] is True
        assert by_id[used_option["id"]]["is_active"] is False

        product_after = await client.get(f"/api/v1/products/{product['id']}", headers=headers)
        assert product_after.status_code == 200
        assert len(product_after.json()["selling_options"]) == 2


@pytest.mark.asyncio
async def test_product_edit_can_clear_optional_metadata_with_explicit_nulls() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="catalog-clear-owner",
            phone="+919111222337",
            store_name="Catalog Clear Mart",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Packaged Tea",
                "barcode": "8901000000100",
                "image_key": "products/tea.jpg",
                "category": "Beverages",
                "low_stock_threshold": 5,
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "Pack",
                        "base_units_per_input_unit": 1,
                        "price_paise": 2500,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert created.status_code == 201, created.text
        product = created.json()

        updated = await client.patch(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{product["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "image_key": None,
                "category": None,
                "low_stock_threshold": None,
            },
        )

        assert updated.status_code == 200, updated.text
        body = updated.json()
        # The saved barcode is not an ordinary optional field any more.
        assert body["barcode"] == "8901000000100"
        assert body["image_key"] is None
        assert body["category"] is None
        assert body["low_stock_threshold"] is None


@pytest.mark.asyncio
async def test_unused_zero_stock_product_can_be_permanently_deleted() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="delete-unused-owner",
            phone="+919811227701",
            store_name="Delete Unused Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Accidental Item",
                "barcode": "890999900001",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert created.status_code == 201
        product = created.json()

        del_res = await client.delete(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{product["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert del_res.status_code == 204

        # Subsequent GETs return 404
        get_res = await client.get(f"/api/v1/products/{product['id']}", headers=headers)
        assert get_res.status_code == 404
        get_bc_res = await client.get("/api/v1/products/by-barcode/890999900001", headers=headers)
        assert get_bc_res.status_code == 404

        # Barcode is freed and can be reused
        reused = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Reused Barcode Item",
                "barcode": "890999900001",
                "base_unit": "piece",
                "cost_price_paise": 150,
                "default_selling_price_paise": 250,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 250,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert reused.status_code == 201


@pytest.mark.asyncio
async def test_nonzero_stock_product_cannot_be_permanently_deleted() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="nonzero-stock-owner",
            phone="+919811227702",
            store_name="Nonzero Stock Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Stocked Item",
                "barcode": "890999900002",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "opening_stock_base_quantity": 5,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert created.status_code == 201
        product = created.json()

        del_res = await client.delete(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{product["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert del_res.status_code == 409
        err = del_res.json()["error"]
        assert err["code"] == "product_not_deletable"
        assert err["details"]["reasons"] == ["nonzero_stock", "ledger_history"]

        # Product unchanged
        after = await client.get(f"/api/v1/products/{product['id']}", headers=headers)
        assert after.status_code == 200
        after_body = after.json()
        assert after_body["version"] == product["version"]
        assert [o["id"] for o in after_body["selling_options"]] == [
            o["id"] for o in product["selling_options"]
        ]
        assert after_body["barcode"] == product["barcode"]


@pytest.mark.asyncio
async def test_negative_stock_product_cannot_be_permanently_deleted() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="neg-stock-delete-owner",
            phone="+919811227799",
            store_name="Negative Stock Delete Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Oversold Item",
                "barcode": "890999900099",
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
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert created.status_code == 201
        product = created.json()
        option_id = product["selling_options"][0]["id"]

        bill = (
            await client.post(
                "/api/v1/bills",
                headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            )
        ).json()
        line_res = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": option_id, "base_quantity": 1},
        )
        assert line_res.status_code == 200
        chk_res = await client.post(
            f"/api/v1/bills/{bill['id']}/checkout",
            headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
            json={"method": "cash", "amount_tendered_paise": 200},
        )
        assert chk_res.status_code == 200

        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["stock_base_quantity"] == -1

        del_res = await client.delete(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{current["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert del_res.status_code == 409
        err = del_res.json()["error"]
        assert err["code"] == "product_not_deletable"
        assert "nonzero_stock" in err["details"]["reasons"]


@pytest.mark.asyncio
async def test_product_with_ledger_cannot_be_permanently_deleted() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="ledger-history-owner",
            phone="+919811227703",
            store_name="Ledger History Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Adjusted Item",
                "barcode": "890999900003",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "opening_stock_base_quantity": 5,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert created.status_code == 201
        product = created.json()

        # Adjust stock back down to 0
        adj_res = await client.post(
            f"/api/v1/products/{product['id']}/stock-adjustments",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "delta_base_quantity": -5,
                "type": "correction",
                "reason": "Correcting inventory to zero",
            },
        )
        assert adj_res.status_code == 200
        # Re-fetch to get current version and verify stock is 0
        current = (await client.get(f"/api/v1/products/{product['id']}", headers=headers)).json()
        assert current["stock_base_quantity"] == 0

        del_res = await client.delete(
            f"/api/v1/products/{product['id']}",
            headers={
                **headers,
                "If-Match": f'"{current["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert del_res.status_code == 409
        err = del_res.json()["error"]
        assert err["code"] == "product_not_deletable"
        assert err["details"]["reasons"] == ["ledger_history"]

        # Product unchanged
        after = await client.get(f"/api/v1/products/{product['id']}", headers=headers)
        assert after.status_code == 200
        after_body = after.json()
        assert after_body["version"] == current["version"]
        assert [o["id"] for o in after_body["selling_options"]] == [
            o["id"] for o in current["selling_options"]
        ]
        assert after_body["barcode"] == current["barcode"]


@pytest.mark.asyncio
async def test_product_on_draft_or_completed_bill_cannot_be_permanently_deleted() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="bill-history-owner",
            phone="+919811227704",
            store_name="Bill History Store",
        )

        # 1. Product on draft bill (zero stock, no ledger)
        draft_prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Draft Bill Item",
                "barcode": "890999900004",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert draft_prod_res.status_code == 201
        draft_prod = draft_prod_res.json()

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={},
        )
        assert bill_res.status_code == 201
        bill = bill_res.json()

        line_res = await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_option_id": draft_prod["selling_options"][0]["id"],
                "base_quantity": 1,
            },
        )
        assert line_res.status_code == 200

        del_draft_res = await client.delete(
            f"/api/v1/products/{draft_prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{draft_prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert del_draft_res.status_code == 409
        err = del_draft_res.json()["error"]
        assert err["code"] == "product_not_deletable"
        assert err["details"]["reasons"] == ["bill_history"]

        after_draft = (
            await client.get(f"/api/v1/products/{draft_prod['id']}", headers=headers)
        ).json()
        assert after_draft["version"] == draft_prod["version"]
        assert [o["id"] for o in after_draft["selling_options"]] == [
            o["id"] for o in draft_prod["selling_options"]
        ]
        assert after_draft["barcode"] == draft_prod["barcode"]

        # 2. Product on completed bill
        comp_prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Completed Bill Item",
                "barcode": "890999900005",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "opening_stock_base_quantity": 2,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert comp_prod_res.status_code == 201
        comp_prod = comp_prod_res.json()

        bill_comp_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={},
        )
        bill_comp = bill_comp_res.json()
        add_line_res = await client.post(
            f"/api/v1/bills/{bill_comp['id']}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill_comp["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_option_id": comp_prod["selling_options"][0]["id"],
                "base_quantity": 2,
            },
        )
        assert add_line_res.status_code == 200
        bill_comp = add_line_res.json()
        checkout_res = await client.post(
            f"/api/v1/bills/{bill_comp['id']}/checkout",
            headers={
                **headers,
                "If-Match": f'"{bill_comp["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"method": "cash", "amount_tendered_paise": 500},
        )
        assert checkout_res.status_code == 200

        # Stock is now 0 (2 - 2), ledger has opening stock + sale, bill line exists
        cur_comp = (await client.get(f"/api/v1/products/{comp_prod['id']}", headers=headers)).json()
        assert cur_comp["stock_base_quantity"] == 0

        del_comp_res = await client.delete(
            f"/api/v1/products/{comp_prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{cur_comp["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert del_comp_res.status_code == 409
        comp_err = del_comp_res.json()["error"]
        assert comp_err["code"] == "product_not_deletable"
        assert comp_err["details"]["reasons"] == ["ledger_history", "bill_history"]

        after_comp = (
            await client.get(f"/api/v1/products/{comp_prod['id']}", headers=headers)
        ).json()
        assert after_comp["version"] == cur_comp["version"]
        assert [o["id"] for o in after_comp["selling_options"]] == [
            o["id"] for o in cur_comp["selling_options"]
        ]
        assert after_comp["barcode"] == cur_comp["barcode"]


@pytest.mark.asyncio
async def test_delete_retry_with_same_idempotency_key_returns_204() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="idempotent-delete-owner",
            phone="+919811227705",
            store_name="Idempotent Delete Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "One-time Item",
                "barcode": "890999900006",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert created.status_code == 201
        product = created.json()

        idempotency_key = str(uuid.uuid4())
        del_headers = {
            **headers,
            "If-Match": f'"{product["version"]}"',
            "Idempotency-Key": idempotency_key,
        }

        # First request
        res1 = await client.delete(f"/api/v1/products/{product['id']}", headers=del_headers)
        assert res1.status_code == 204

        # Retry with same idempotency key and same headers
        res2 = await client.delete(f"/api/v1/products/{product['id']}", headers=del_headers)
        assert res2.status_code == 204

        # Product is indeed gone
        get_res = await client.get(f"/api/v1/products/{product['id']}", headers=headers)
        assert get_res.status_code == 404


@pytest.mark.asyncio
async def test_selling_option_kinds_round_trip() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-kinds-round-trip",
            phone="+919100000001",
            store_name="Kinds Store",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Sona Masoori Rice",
                "base_unit": "gram",
                "cost_price_paise": 105000,
                "cost_basis_base_quantity": 25000,
                "selling_options": [
                    {
                        "label": "1 kg loose",
                        "kind": "measured",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 6000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                    },
                    {
                        "label": "25 kg sack",
                        "kind": "fixed",
                        "base_units_per_input_unit": 25000,
                        "price_paise": 135000,
                        "priced_base_quantity": 25000,
                        "sort_order": 1,
                    },
                ],
            },
        )
        assert res.status_code == 201
        data = res.json()
        assert len(data["selling_options"]) == 2
        opt0 = data["selling_options"][0]
        opt1 = data["selling_options"][1]
        assert opt0["kind"] == "measured"
        assert opt0["is_active"] is True
        assert opt1["kind"] == "fixed"
        assert opt1["is_active"] is True


@pytest.mark.asyncio
async def test_kind_is_derived_when_omitted() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-kind-derived",
            phone="+919100000002",
            store_name="Derived Store",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Loose Mustard Oil",
                "base_unit": "millilitre",
                "selling_options": [
                    {
                        "label": "1 litre bottle",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 15000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                    },
                    {
                        "label": "15 litre tin",
                        "base_units_per_input_unit": 15000,
                        "price_paise": 200000,
                        "priced_base_quantity": 15000,
                        "sort_order": 1,
                    },
                ],
            },
        )
        assert res.status_code == 201
        data = res.json()
        assert data["selling_options"][0]["kind"] == "measured"
        assert data["selling_options"][0]["is_active"] is True
        assert data["selling_options"][1]["kind"] == "fixed"
        assert data["selling_options"][1]["is_active"] is True


@pytest.mark.asyncio
async def test_measured_option_rejected_on_piece_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-measured-piece",
            phone="+919100000003",
            store_name="Piece Store",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Soap",
                "base_unit": "piece",
                "selling_options": [
                    {
                        "label": "1 bar",
                        "kind": "measured",
                        "base_units_per_input_unit": 1,
                        "price_paise": 4000,
                        "priced_base_quantity": 1,
                        "sort_order": 0,
                    }
                ],
            },
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_selling_option"


@pytest.mark.asyncio
async def test_fixed_option_requires_equal_quantities() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-fixed-unequal",
            phone="+919100000004",
            store_name="Fixed Store",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Wheat Flour",
                "base_unit": "gram",
                "selling_options": [
                    {
                        "label": "5 kg bag",
                        "kind": "fixed",
                        "base_units_per_input_unit": 5000,
                        "price_paise": 20000,
                        "priced_base_quantity": 1000,  # unequal!
                        "sort_order": 0,
                    }
                ],
            },
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "invalid_selling_option"


@pytest.mark.asyncio
async def test_cost_basis_round_trips() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-cost-basis",
            phone="+919100000005",
            store_name="Cost Store",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Toor Dal",
                "base_unit": "gram",
                "cost_price_paise": 105000,
                "cost_basis_base_quantity": 25000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 12000,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert res.status_code == 201
        data = res.json()
        assert data["cost_price_paise"] == 105000
        assert data["cost_basis_base_quantity"] == 25000


@pytest.mark.asyncio
async def test_old_client_may_omit_cost_basis() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-omit-cost-basis",
            phone="+919100000006",
            store_name="Omit Cost Store",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Salt",
                "base_unit": "gram",
                "cost_price_paise": 1800,
                "selling_options": [
                    {
                        "label": "1 kg packet",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 2500,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert res.status_code == 201
        data = res.json()
        assert data["cost_basis_base_quantity"] is None


@pytest.mark.asyncio
async def test_omitting_an_unbilled_option_is_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-unbilled-delete",
            phone="+919200000001",
            store_name="Unbilled Option Store",
        )
        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Moong Dal",
                "base_unit": "gram",
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 11000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                    },
                    {
                        "label": "500 g",
                        "base_units_per_input_unit": 500,
                        "price_paise": 6000,
                        "priced_base_quantity": 500,
                        "sort_order": 1,
                    },
                ],
            },
        )
        assert res.status_code == 201
        prod = res.json()
        retained = prod["selling_options"][0]

        patch_res = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": [retained]},
        )
        assert patch_res.status_code == 422
        assert patch_res.json()["error"]["code"] == "selling_options_incomplete"
        after = (await client.get(f"/api/v1/products/{prod['id']}", headers=headers)).json()
        assert len(after["selling_options"]) == len(prod["selling_options"])


@pytest.mark.asyncio
async def test_update_preserves_option_id_and_increments_version() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-opt-version",
            phone="+919200000002",
            store_name="Opt Version Store",
        )
        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Chana Dal",
                "base_unit": "gram",
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 9500,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert res.status_code == 201
        prod = res.json()
        opt = prod["selling_options"][0]
        assert opt["version"] == 1

        patch_res = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_options": [
                    {
                        "id": opt["id"],
                        "label": "1 kg premium",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 9800,
                        "priced_base_quantity": 1000,
                        "is_active": True,
                    }
                ]
            },
        )
        assert patch_res.status_code == 200
        updated_opt = patch_res.json()["selling_options"][0]
        assert updated_opt["id"] == opt["id"]
        assert updated_opt["version"] == 2
        assert updated_opt["label"] == "1 kg premium"


@pytest.mark.asyncio
async def test_update_rejects_product_with_no_active_option() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-no-active",
            phone="+919200000003",
            store_name="No Active Store",
        )
        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Atta",
                "base_unit": "gram",
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 4500,
                        "priced_base_quantity": 1000,
                    }
                ],
            },
        )
        assert res.status_code == 201
        prod = res.json()

        patch_res = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": []},
        )
        assert patch_res.status_code in (400, 422)


@pytest.mark.asyncio
async def test_inactive_option_is_reactivated_only_by_explicit_true() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-resubmit-retired",
            phone="+919200000004",
            store_name="Resubmit Retired Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Sugar",
                "base_unit": "gram",
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 4200,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                    },
                    {
                        "label": "5 kg",
                        "base_units_per_input_unit": 5000,
                        "price_paise": 20000,
                        "priced_base_quantity": 5000,
                        "sort_order": 1,
                    },
                ],
            },
        )
        assert created.status_code == 201
        prod = created.json()
        opt1, opt5 = prod["selling_options"]

        draft = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill = draft.json()
        await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt5["id"], "base_quantity": 5000},
        )

        patch1 = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": [opt1, {**opt5, "is_active": False}]},
        )
        assert patch1.status_code == 200
        updated_prod = patch1.json()
        assert [o["is_active"] for o in updated_prod["selling_options"]].count(False) == 1

        # Editing while explicitly inactive keeps it inactive.
        patch2 = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{updated_prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_options": [
                    opt1,
                    {**opt5, "label": "5 kg renamed", "price_paise": 21000, "is_active": False},
                ]
            },
        )
        assert patch2.status_code == 200
        renamed = next(o for o in patch2.json()["selling_options"] if o["id"] == opt5["id"])
        assert renamed["is_active"] is False
        assert renamed["label"] == "5 kg renamed"

        # Only an explicit true brings it back, with the same id.
        patch3 = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{patch2.json()["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": [opt1, {**opt5, "is_active": True}]},
        )
        assert patch3.status_code == 200
        back = next(o for o in patch3.json()["selling_options"] if o["id"] == opt5["id"])
        assert back["is_active"] is True


@pytest.mark.asyncio
async def test_round_tripping_the_listed_options_keeps_inactive_state() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="owner-legacy-roundtrip",
            phone="+919200000005",
            store_name="Legacy Roundtrip Store",
        )
        created = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Tea",
                "base_unit": "gram",
                "selling_options": [
                    {
                        "label": "250 g",
                        "base_units_per_input_unit": 250,
                        "price_paise": 10000,
                        "priced_base_quantity": 250,
                        "sort_order": 0,
                    },
                    {
                        "label": "500 g",
                        "base_units_per_input_unit": 500,
                        "price_paise": 19000,
                        "priced_base_quantity": 500,
                        "sort_order": 1,
                    },
                ],
            },
        )
        assert created.status_code == 201
        prod = created.json()
        opt250, opt500 = prod["selling_options"]

        draft = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill = draft.json()
        await client.post(
            f"/api/v1/bills/{bill['id']}/lines",
            headers={
                **headers,
                "If-Match": f'"{bill["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_option_id": opt500["id"], "base_quantity": 5000},
        )

        patch1 = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"selling_options": [opt250, {**opt500, "is_active": False}]},
        )
        assert patch1.status_code == 200

        get_res = await client.get(f"/api/v1/products/{prod['id']}", headers=headers)
        assert get_res.status_code == 200
        get_data = get_res.json()
        assert len(get_data["selling_options"]) == 2

        patch2 = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{get_data["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "name": "Updated Tea",
                "selling_options": get_data["selling_options"],
            },
        )
        assert patch2.status_code == 200
        data2 = patch2.json()
        assert len(data2["selling_options"]) == 2
        again = next(o for o in data2["selling_options"] if o["id"] == opt500["id"])
        assert again["is_active"] is False


@pytest.mark.asyncio
async def test_open_draft_blocks_base_unit_change_without_stock_history() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="lock-unit-owner",
            phone="+919811223307",
            store_name="Lock Unit Store",
        )
        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Zero Stock Item",
                "base_unit": "piece",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 2000,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 piece",
                        "base_units_per_input_unit": 1,
                        "price_paise": 2000,
                        "priced_base_quantity": 1,
                        "sort_order": 0,
                        "kind": "fixed",
                    }
                ],
            },
        )
        assert prod_res.status_code == 201
        prod = prod_res.json()
        opt_id = prod["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]

        add_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )
        assert add_res.status_code == 200

        # Try to change base_unit on product with zero stock but having draft bill
        patch_res = await client.patch(
            f"/api/v1/products/{prod['id']}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"base_unit": "gram"},
        )
        assert patch_res.status_code == 422
        err = patch_res.json()["error"]
        assert err["code"] == "base_unit_locked"
        assert err["details"]["reason"] == "open_draft"
