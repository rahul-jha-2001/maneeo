import uuid

import psycopg
import pytest
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from src.barcodes.catalog_models import SharedBarcodeCatalogEntry, SharedBarcodeCatalogSource
from src.barcodes.models import StoreBarcodeAssignment
from src.catalog.models import Product
from src.identity.models import User
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_catalog_entry_requires_registered_source() -> None:
    async with async_session_factory() as db:
        entry = SharedBarcodeCatalogEntry(
            id=uuid.uuid4(),
            code="890100010001",
            suggested_name="Test Product",
            source_key="non_existent_source",
            confidence="high",
            status="active",
        )
        db.add(entry)
        with pytest.raises((IntegrityError, psycopg.errors.ForeignKeyViolation)):
            await db.commit()


@pytest.mark.asyncio
async def test_catalog_entry_unique_per_code_and_source() -> None:
    async with async_session_factory() as db:
        source = SharedBarcodeCatalogSource(
            key="src_unique_test",
            display_name="Source Unique Test",
            licence_name="Open Data",
            permitted_use="approved",
        )
        db.add(source)
        await db.commit()

    async with async_session_factory() as db:
        entry1 = SharedBarcodeCatalogEntry(
            id=uuid.uuid4(),
            code="890100020002",
            suggested_name="Item 1",
            source_key="src_unique_test",
            confidence="high",
            status="active",
        )
        db.add(entry1)
        await db.commit()

    async with async_session_factory() as db:
        entry2 = SharedBarcodeCatalogEntry(
            id=uuid.uuid4(),
            code="890100020002",
            suggested_name="Item 2",
            source_key="src_unique_test",
            confidence="medium",
            status="active",
        )
        db.add(entry2)
        with pytest.raises((IntegrityError, psycopg.errors.UniqueViolation)):
            await db.commit()


@pytest.mark.asyncio
async def test_catalog_entry_validates_confidence_status_and_unit() -> None:
    async with async_session_factory() as db:
        source = SharedBarcodeCatalogSource(
            key="src_validation_test",
            display_name="Validation Source",
            licence_name="Open Data",
            permitted_use="approved",
        )
        db.add(source)
        await db.commit()

    # Invalid confidence
    async with async_session_factory() as db:
        entry_bad_conf = SharedBarcodeCatalogEntry(
            id=uuid.uuid4(),
            code="890100030001",
            suggested_name="Bad Conf",
            source_key="src_validation_test",
            confidence="super_high",
            status="active",
        )
        db.add(entry_bad_conf)
        with pytest.raises((IntegrityError, psycopg.errors.CheckViolation)):
            await db.commit()

    # Invalid status
    async with async_session_factory() as db:
        entry_bad_status = SharedBarcodeCatalogEntry(
            id=uuid.uuid4(),
            code="890100030002",
            suggested_name="Bad Status",
            source_key="src_validation_test",
            confidence="high",
            status="unknown",
        )
        db.add(entry_bad_status)
        with pytest.raises((IntegrityError, psycopg.errors.CheckViolation)):
            await db.commit()

    # Invalid net_content_unit
    async with async_session_factory() as db:
        entry_bad_unit = SharedBarcodeCatalogEntry(
            id=uuid.uuid4(),
            code="890100030003",
            suggested_name="Bad Unit",
            source_key="src_validation_test",
            confidence="high",
            status="active",
            net_content_value=10,
            net_content_unit="box",
        )
        db.add(entry_bad_unit)
        with pytest.raises((IntegrityError, psycopg.errors.CheckViolation)):
            await db.commit()


@pytest.mark.asyncio
async def test_assignment_catalog_provenance_sets_null_when_entry_deleted() -> None:
    from httpx import ASGITransport, AsyncClient

    from src.main import app

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="prov-owner-1",
            phone="+919811003001",
            store_name="Provenance Store 1",
        )
        store_id = uuid.UUID(store_id_str)

    async with async_session_factory() as db:
        source = SharedBarcodeCatalogSource(
            key="src_provenance_test",
            display_name="Provenance Source",
            licence_name="Open Data",
            permitted_use="approved",
        )
        db.add(source)
        entry_id = uuid.uuid4()
        entry = SharedBarcodeCatalogEntry(
            id=entry_id,
            code="890100040004",
            suggested_name="Prov Item",
            source_key="src_provenance_test",
            confidence="high",
            status="active",
        )
        db.add(entry)
        await db.commit()

    # Create product and barcode assignment referencing entry_id
    async with async_session_factory() as db:
        owner = await db.scalar(select(User).where(User.firebase_uid == "prov-owner-1"))
        assert owner is not None
        product = Product(
            store_id=store_id,
            name="Prov Product",
            barcode="890100040004",
            base_unit="piece",
            cost_price_paise=1000,
            default_selling_price_paise=1500,
        )
        db.add(product)
        await db.flush()

        assignment = StoreBarcodeAssignment(
            id=uuid.uuid4(),
            store_id=store_id,
            code="890100040004",
            product_id=product.id,
            selling_option_id=None,
            is_active=True,
            origin="catalog_import",
            catalog_entry_id=entry_id,
            created_by_user_id=owner.id,
        )
        db.add(assignment)
        assignment_id = assignment.id
        await db.commit()

    # Delete the catalog entry
    async with async_session_factory() as db:
        loaded_entry = await db.get(SharedBarcodeCatalogEntry, entry_id)
        assert loaded_entry is not None
        await db.delete(loaded_entry)
        await db.commit()

    # Assert assignment still exists and catalog_entry_id was set to NULL
    async with async_session_factory() as db:
        loaded_assignment = await db.get(StoreBarcodeAssignment, assignment_id)
        assert loaded_assignment is not None
        assert loaded_assignment.catalog_entry_id is None


@pytest.mark.asyncio
async def test_catalog_provenance_validation_during_product_creation() -> None:
    from httpx import ASGITransport, AsyncClient

    from src.main import app

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="prov-val-owner-1",
            phone="+919811006001",
            store_name="Provenance Validation Store",
        )
        store_id = uuid.UUID(store_id_str)

        async with async_session_factory() as db:
            src_approved = SharedBarcodeCatalogSource(
                key="src_prov_val_appr",
                display_name="Approved Source",
                licence_name="Open Data",
                permitted_use="approved",
            )
            src_unapproved = SharedBarcodeCatalogSource(
                key="src_prov_val_unappr",
                display_name="Unapproved Source",
                licence_name="Proprietary",
                permitted_use="pending",
            )
            db.add_all([src_approved, src_unapproved])

            # 1. Active approved entry
            entry_matching = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code="890666600001",
                suggested_name="Matching Item",
                source_key="src_prov_val_appr",
                confidence="high",
                status="active",
            )
            # 2. Entry for different code
            entry_mismatched = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code="890666600099",
                suggested_name="Mismatched Code Item",
                source_key="src_prov_val_appr",
                confidence="high",
                status="active",
            )
            # 3. Entry from unapproved source
            entry_unapproved = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code="890666600003",
                suggested_name="Unapproved Source Item",
                source_key="src_prov_val_unappr",
                confidence="high",
                status="active",
            )
            # 4. Withdrawn entry
            entry_withdrawn = SharedBarcodeCatalogEntry(
                id=uuid.uuid4(),
                code="890666600004",
                suggested_name="Withdrawn Item",
                source_key="src_prov_val_appr",
                confidence="high",
                status="withdrawn",
            )
            db.add_all([entry_matching, entry_mismatched, entry_unapproved, entry_withdrawn])
            await db.commit()

        # Case 1: Matching active entry from approved source -> catalog_import recorded
        res1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Case 1 Item",
                "barcode": "890666600001",
                "catalog_entry_id": str(entry_matching.id),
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
        assert res1.status_code == 201
        p1_id = uuid.UUID(res1.json()["id"])

        async with async_session_factory() as db:
            a1 = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == p1_id,
                )
            )
            assert a1 is not None
            assert a1.origin == "catalog_import"
            assert a1.catalog_entry_id == entry_matching.id

        # Case 2: Entry for another barcode is ignored and stores null provenance
        res2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Case 2 Item",
                "barcode": "890666600002",
                "catalog_entry_id": str(entry_mismatched.id),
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
        assert res2.status_code == 201
        p2_id = uuid.UUID(res2.json()["id"])

        async with async_session_factory() as db:
            a2 = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == p2_id,
                )
            )
            assert a2 is not None
            assert a2.origin == "manual"
            assert a2.catalog_entry_id is None

        # Case 3: Entry from unapproved source is ignored
        res3 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Case 3 Item",
                "barcode": "890666600003",
                "catalog_entry_id": str(entry_unapproved.id),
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
        assert res3.status_code == 201
        p3_id = uuid.UUID(res3.json()["id"])

        async with async_session_factory() as db:
            a3 = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == p3_id,
                )
            )
            assert a3 is not None
            assert a3.origin == "manual"
            assert a3.catalog_entry_id is None

        # Case 4: Withdrawn entry is ignored
        res4 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Case 4 Item",
                "barcode": "890666600004",
                "catalog_entry_id": str(entry_withdrawn.id),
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
        assert res4.status_code == 201
        p4_id = uuid.UUID(res4.json()["id"])

        async with async_session_factory() as db:
            a4 = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == p4_id,
                )
            )
            assert a4 is not None
            assert a4.origin == "manual"
            assert a4.catalog_entry_id is None

        # Case 5: Missing entry is ignored (invalid provenance does not prevent product creation)
        missing_entry_id = uuid.uuid4()
        res5 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Case 5 Item",
                "barcode": "890666600005",
                "catalog_entry_id": str(missing_entry_id),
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
        assert res5.status_code == 201
        p5_id = uuid.UUID(res5.json()["id"])

        async with async_session_factory() as db:
            a5 = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == p5_id,
                )
            )
            assert a5 is not None
            assert a5.origin == "manual"
            assert a5.catalog_entry_id is None

        # Case 6: Saved product barcode still resolves as store assignment
        res_resolve = await client.get(
            "/api/v1/barcodes/resolve?code=890666600005",
            headers=headers,
        )
        assert res_resolve.status_code == 200
        res_data = res_resolve.json()
        assert res_data["resolution"] == "store_assignment"
        assert res_data["product"]["id"] == str(p5_id)
        assert res_data["selling_option_id"] is None
