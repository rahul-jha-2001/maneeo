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
