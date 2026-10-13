import datetime
import uuid
from unittest.mock import patch

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from sqlalchemy.exc import OperationalError

from src.barcodes.catalog_models import SharedBarcodeCatalogEntry, SharedBarcodeCatalogSource
from src.barcodes.models import StoreBarcodeAssignment
from src.identity.models import User
from src.main import app
from src.shared.database import async_session_factory
from src.stores.models import StoreMembership
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_store_assignment_wins_over_catalog() -> None:
    code = "890100010001"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-1",
            phone="+919811004001",
            store_name="Resolve Store 1",
        )

        # Create a product with this barcode
        res_prod = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Local Store Product",
                "barcode": code,
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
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
        assert res_prod.status_code == 201
        prod_data = res_prod.json()

        # Seed shared catalog with different data for the same code
        async with async_session_factory() as db:
            source = SharedBarcodeCatalogSource(
                key="src_res_1",
                display_name="Source Res 1",
                licence_name="Open Data",
                permitted_use="approved",
            )
            db.add(source)
            entry = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code=code,
                suggested_name="Catalog Conflicting Name",
                source_key="src_res_1",
                confidence="high",
                status="active",
            )
            db.add(entry)
            await db.commit()

        # Resolve barcode
        res_resolve = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers,
        )
        assert res_resolve.status_code == 200
        data = res_resolve.json()
        assert data["resolution"] == "store_assignment"
        assert data["product"]["id"] == prod_data["id"]
        assert data["product"]["name"] == "Local Store Product"
        assert data["selling_option_id"] is None


@pytest.mark.asyncio
async def test_pack_code_resolves_to_option() -> None:
    pack_code = "890100020002"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-2",
            phone="+919811004002",
            store_name="Resolve Store 2",
        )

        res_prod = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Pack Item",
                "base_unit": "piece",
                "cost_price_paise": 500,
                "default_selling_price_paise": 1000,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1000,
                        "priced_base_quantity": 1,
                    },
                    {
                        "label": "Box of 10",
                        "kind": "fixed",
                        "barcode": pack_code,
                        "base_units_per_input_unit": 10,
                        "price_paise": 9000,
                        "priced_base_quantity": 10,
                    },
                ],
            },
        )
        assert res_prod.status_code == 201
        prod_data = res_prod.json()
        box_opt = next(o for o in prod_data["selling_options"] if o["label"] == "Box of 10")

        res_resolve = await client.get(
            f"/api/v1/barcodes/resolve?code={pack_code}",
            headers=headers,
        )
        assert res_resolve.status_code == 200
        data = res_resolve.json()
        assert data["resolution"] == "store_assignment"
        assert data["product"]["id"] == prod_data["id"]
        assert data["selling_option_id"] == box_opt["id"]


@pytest.mark.asyncio
async def test_catalog_only_code_returns_suggestion_without_ids() -> None:
    code = "890100030003"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-3",
            phone="+919811004003",
            store_name="Resolve Store 3",
        )

        entry_id = uuid.uuid4()
        now = datetime.datetime.now(datetime.UTC)
        async with async_session_factory() as db:
            source = SharedBarcodeCatalogSource(
                key="src_cat_3",
                display_name="Source 3",
                licence_name="Open Data",
                permitted_use="approved",
            )
            db.add(source)
            entry = SharedBarcodeCatalogEntry(
                id=entry_id,
                code=code,
                suggested_name="Parle-G 100 g",
                brand="Parle",
                suggested_category="Biscuits",
                net_content_value=100,
                net_content_unit="gram",
                source_key="src_cat_3",
                confidence="medium",
                last_verified_at=now,
                status="active",
            )
            db.add(entry)
            await db.commit()

        res = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers,
        )
        assert res.status_code == 200
        data = res.json()
        assert data["resolution"] == "catalog_suggestion"
        assert "product" not in data
        assert "selling_option_id" not in data

        sugg = data["suggestion"]
        assert sugg["catalog_entry_id"] == str(entry_id)
        assert sugg["code"] == code
        assert sugg["suggested_name"] == "Parle-G 100 g"
        assert sugg["brand"] == "Parle"
        assert sugg["suggested_category"] == "Biscuits"
        assert sugg["net_content_value"] == 100
        assert sugg["net_content_unit"] == "gram"
        assert sugg["source"] == "src_cat_3"
        assert sugg["confidence"] == "medium"
        assert sugg["last_verified_at"] is not None


@pytest.mark.asyncio
async def test_unknown_code_returns_200_unknown() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-4",
            phone="+919811004004",
            store_name="Resolve Store 4",
        )

        res = await client.get(
            "/api/v1/barcodes/resolve?code=9999999999999",
            headers=headers,
        )
        assert res.status_code == 200
        assert res.json() == {"resolution": "unknown"}

        # Empty / whitespace-only code
        res_empty = await client.get(
            "/api/v1/barcodes/resolve?code=%20%20",
            headers=headers,
        )
        assert res_empty.status_code == 200
        assert res_empty.json() == {"resolution": "unknown"}


@pytest.mark.asyncio
async def test_other_store_assignment_is_invisible() -> None:
    code = "890100050005"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers_a = await bootstrap_test_store(
            client=client,
            uid="res-owner-5a",
            phone="+919811004051",
            store_name="Store 5A",
        )
        _, _, headers_b = await bootstrap_test_store(
            client=client,
            uid="res-owner-5b",
            phone="+919811004052",
            store_name="Store 5B",
        )

        # Create product in Store A
        await client.post(
            "/api/v1/products",
            headers={**headers_a, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Store A Product",
                "barcode": code,
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "base_unit": "piece",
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

        # Store B resolves code
        res = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers_b,
        )
        assert res.status_code == 200
        assert res.json() == {"resolution": "unknown"}


@pytest.mark.asyncio
async def test_deactivated_pack_is_reported_as_inactive_option() -> None:
    pack_code = "890100060006"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-6",
            phone="+919811004006",
            store_name="Resolve Store 6",
        )

        res_prod = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Deactivated Pack Item",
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
                    },
                    {
                        "label": "Pack 5",
                        "kind": "fixed",
                        "barcode": pack_code,
                        "base_units_per_input_unit": 5,
                        "price_paise": 900,
                        "priced_base_quantity": 5,
                    },
                ],
            },
        )
        prod = res_prod.json()
        prod_id = prod["id"]
        opt_1pc = next(o for o in prod["selling_options"] if o["label"] == "1 pc")

        # Update product omitting Pack 5 (it gets deleted or deactivated)
        res_upd = await client.patch(
            f"/api/v1/products/{prod_id}",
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
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "is_active": True,
                    },
                    {
                        "id": next(o for o in prod["selling_options"] if o["label"] == "Pack 5")[
                            "id"
                        ],
                        "label": "Pack 5",
                        "kind": "fixed",
                        "base_units_per_input_unit": 5,
                        "price_paise": 900,
                        "priced_base_quantity": 5,
                        "is_active": False,
                    },
                ]
            },
        )
        assert res_upd.status_code == 200

        # Resolve pack code -> should not resolve as pack
        res = await client.get(
            f"/api/v1/barcodes/resolve?code={pack_code}",
            headers=headers,
        )
        assert res.status_code == 200
        body = res.json()
        assert body["resolution"] == "inactive_option"
        assert body["selling_option_id"] is not None
        assert body["product"]["id"] == prod_id


@pytest.mark.asyncio
async def test_inactive_pack_never_falls_back_to_generic_code() -> None:
    generic_code = "890100070001"
    pack_code = "890100070002"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-7",
            phone="+919811004007",
            store_name="Resolve Store 7",
        )

        res_prod = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Generic and Pack Item",
                "barcode": generic_code,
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
                    },
                    {
                        "label": "Pack 5",
                        "kind": "fixed",
                        "barcode": pack_code,
                        "base_units_per_input_unit": 5,
                        "price_paise": 900,
                        "priced_base_quantity": 5,
                    },
                ],
            },
        )
        prod = res_prod.json()
        opt_1pc = next(o for o in prod["selling_options"] if o["label"] == "1 pc")

        # Update product to retire Pack 5
        res_upd = await client.patch(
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
                        "price_paise": 200,
                        "priced_base_quantity": 1,
                        "is_active": True,
                    },
                    {
                        "id": next(o for o in prod["selling_options"] if o["label"] == "Pack 5")[
                            "id"
                        ],
                        "label": "Pack 5",
                        "kind": "fixed",
                        "base_units_per_input_unit": 5,
                        "price_paise": 900,
                        "priced_base_quantity": 5,
                        "is_active": False,
                    },
                ]
            },
        )
        assert res_upd.status_code == 200

        # Resolving pack_code must NOT fall back to generic_code or return store_assignment
        res_pack = await client.get(
            f"/api/v1/barcodes/resolve?code={pack_code}",
            headers=headers,
        )
        assert res_pack.status_code == 200
        assert res_pack.json()["resolution"] == "inactive_option"
        assert res_pack.json()["product"]["id"] == prod["id"]


@pytest.mark.asyncio
async def test_legacy_product_lookup_rejects_pack_code() -> None:
    pack_code = "890100080008"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-8",
            phone="+919811004008",
            store_name="Resolve Store 8",
        )

        await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Pack Only Item",
                "base_unit": "piece",
                "cost_price_paise": 100,
                "default_selling_price_paise": 200,
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Box 10",
                        "kind": "fixed",
                        "barcode": pack_code,
                        "base_units_per_input_unit": 10,
                        "price_paise": 1800,
                        "priced_base_quantity": 10,
                    }
                ],
            },
        )

        # Legacy endpoint must 404 for pack barcode
        res_legacy = await client.get(
            f"/api/v1/products/barcode/{pack_code}",
            headers=headers,
        )
        assert res_legacy.status_code == 404

        # New resolution endpoint resolves it
        res_resolve = await client.get(
            f"/api/v1/barcodes/resolve?code={pack_code}",
            headers=headers,
        )
        assert res_resolve.status_code == 200
        assert res_resolve.json()["resolution"] == "store_assignment"


@pytest.mark.asyncio
async def test_withdrawn_catalog_entry_does_not_resolve() -> None:
    code = "890100090009"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-9",
            phone="+919811004009",
            store_name="Resolve Store 9",
        )

        async with async_session_factory() as db:
            source = SharedBarcodeCatalogSource(
                key="src_withdrawn",
                display_name="Withdrawn Src",
                licence_name="Open Data",
                permitted_use="approved",
            )
            db.add(source)
            entry = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code=code,
                suggested_name="Withdrawn Item",
                source_key="src_withdrawn",
                confidence="high",
                status="withdrawn",
            )
            db.add(entry)
            await db.commit()

        res = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers,
        )
        assert res.status_code == 200
        assert res.json() == {"resolution": "unknown"}


@pytest.mark.asyncio
async def test_catalog_ranking_prefers_confidence_then_recency() -> None:
    code = "890100100010"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-10",
            phone="+919811004010",
            store_name="Resolve Store 10",
        )

        now = datetime.datetime.now(datetime.UTC)
        earlier = now - datetime.timedelta(days=10)

        async with async_session_factory() as db:
            src_a = SharedBarcodeCatalogSource(
                key="src_rank_a",
                display_name="Src A",
                licence_name="Open Data",
                permitted_use="approved",
            )
            src_b = SharedBarcodeCatalogSource(
                key="src_rank_b",
                display_name="Src B",
                licence_name="Open Data",
                permitted_use="approved",
            )
            src_c = SharedBarcodeCatalogSource(
                key="src_rank_c",
                display_name="Src C",
                licence_name="Open Data",
                permitted_use="approved",
            )
            db.add_all([src_a, src_b, src_c])

            # Entry 1: Low confidence, recent
            e1 = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code=code,
                suggested_name="Low Conf Recent",
                source_key="src_rank_a",
                confidence="low",
                last_verified_at=now,
                status="active",
            )
            # Entry 2: High confidence, older
            e2 = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code=code,
                suggested_name="High Conf Older",
                source_key="src_rank_b",
                confidence="high",
                last_verified_at=earlier,
                status="active",
            )
            # Entry 3: High confidence, recent (should win)
            e3 = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code=code,
                suggested_name="High Conf Recent",
                source_key="src_rank_c",
                confidence="high",
                last_verified_at=now,
                status="active",
            )
            db.add_all([e1, e2, e3])
            await db.commit()

        res = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers,
        )
        assert res.status_code == 200
        data = res.json()
        assert data["resolution"] == "catalog_suggestion"
        assert data["suggestion"]["suggested_name"] == "High Conf Recent"


@pytest.mark.asyncio
async def test_isolated_catalog_failure_degrades_to_unknown_and_session_recovers() -> None:
    code = "890100110011"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-11",
            phone="+919811004011",
            store_name="Resolve Store 11",
        )

        with patch("src.barcodes.service.BarcodeResolutionService._query_catalog") as mock_query:
            mock_query.side_effect = OperationalError("statement", {}, Exception("DB timeout"))

            res = await client.get(
                f"/api/v1/barcodes/resolve?code={code}",
                headers=headers,
            )
            assert res.status_code == 200
            assert res.json() == {"resolution": "unknown"}

        # Subsequent query recovers
        res_after = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers,
        )
        assert res_after.status_code == 200
        assert res_after.json() == {"resolution": "unknown"}


@pytest.mark.asyncio
async def test_catalog_from_unapproved_source_does_not_resolve() -> None:
    code = "890100120012"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-12",
            phone="+919811004012",
            store_name="Resolve Store 12",
        )

        async with async_session_factory() as db:
            src_pending = SharedBarcodeCatalogSource(
                key="src_pending",
                display_name="Pending Source",
                licence_name="Open Data",
                permitted_use="pending",
            )
            db.add(src_pending)
            e = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code=code,
                suggested_name="Pending Item",
                source_key="src_pending",
                confidence="high",
                status="active",
            )
            db.add(e)
            await db.commit()

        res = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=headers,
        )
        assert res.status_code == 200
        assert res.json() == {"resolution": "unknown"}


@pytest.mark.asyncio
async def test_resolve_requires_catalog_read() -> None:
    code = "890100130013"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, _ = await bootstrap_test_store(
            client=client,
            uid="res-owner-13",
            phone="+919811004013",
            store_name="Resolve Store 13",
        )
        store_id = uuid.UUID(store_id_str)

        # Create user with active membership but NO roles/permissions
        staff_uid = "staff-no-perm"
        async with async_session_factory() as db:
            staff_user = User(
                firebase_uid=staff_uid,
                phone_number="+919811004014",
                display_name="Staff No Perm",
                is_active=True,
            )
            db.add(staff_user)
            await db.flush()

            membership = StoreMembership(
                store_id=store_id,
                user_id=staff_user.id,
                membership_type="staff",
                status="active",
            )
            db.add(membership)
            await db.commit()

        staff_headers = {
            "Authorization": f"Bearer fake-token:{staff_uid}:+919811004014",
            "X-Store-ID": str(store_id),
        }
        res = await client.get(
            f"/api/v1/barcodes/resolve?code={code}",
            headers=staff_headers,
        )
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "permission_denied"


@pytest.mark.asyncio
async def test_create_product_from_suggestion_records_origin() -> None:
    code = "890100140014"
    entry_id = uuid.uuid4()
    async with async_session_factory() as db:
        source = SharedBarcodeCatalogSource(
            key="src_import_test",
            display_name="Import Src",
            licence_name="Open Data",
            permitted_use="approved",
        )
        db.add(source)
        entry = SharedBarcodeCatalogEntry(
            id=entry_id,
            code=code,
            suggested_name="Suggested Origin Item",
            source_key="src_import_test",
            confidence="high",
            status="active",
        )
        db.add(entry)
        await db.commit()

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="res-owner-14",
            phone="+919811004015",
            store_name="Resolve Store 14",
        )
        store_id = uuid.UUID(store_id_str)

        res_prod = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Suggested Origin Item",
                "barcode": code,
                "catalog_entry_id": str(entry_id),
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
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
        assert res_prod.status_code == 201
        prod = res_prod.json()
        prod_id = uuid.UUID(prod["id"])

        async with async_session_factory() as db:
            assignment = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == prod_id,
                )
            )
            assert assignment is not None
            assert assignment.origin == "catalog_import"
            assert assignment.catalog_entry_id == entry_id
