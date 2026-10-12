import asyncio
import uuid

import psycopg
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from src.barcodes.models import StoreBarcodeAssignment
from src.catalog.models import Product
from src.identity.models import User
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_product_barcode_creates_generic_assignment() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="barcode-owner-1",
            phone="+919811001111",
            store_name="Barcode Store 1",
        )
        store_id = uuid.UUID(store_id_str)

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Generic Barcode Item",
                "barcode": "8901234567890",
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
        assert res.status_code == 201
        prod = res.json()
        prod_id = uuid.UUID(prod["id"])

        async with async_session_factory() as db:
            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.product_id == prod_id,
                    )
                )
            ).all()

        assert len(assignments) == 1
        a = assignments[0]
        assert a.code == "8901234567890"
        assert a.selling_option_id is None
        assert a.is_active is True
        assert a.origin == "manual"


@pytest.mark.asyncio
async def test_clearing_barcode_deactivates_assignment_and_frees_code() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="barcode-owner-2",
            phone="+919811001112",
            store_name="Barcode Store 2",
        )
        store_id = uuid.UUID(store_id_str)

        # 1. Create first product with code
        res1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "First Item",
                "barcode": "8901234567891",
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
        prod1 = res1.json()
        prod1_id = uuid.UUID(prod1["id"])

        # 2. Clear barcode on product 1
        patch1 = await client.patch(
            f"/api/v1/products/{prod1_id}",
            headers={
                **headers,
                "If-Match": f'"{prod1["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"barcode": None},
        )
        assert patch1.status_code == 200
        assert patch1.json()["barcode"] is None

        async with async_session_factory() as db:
            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.product_id == prod1_id,
                    )
                )
            ).all()
        assert len(assignments) == 1
        assert assignments[0].is_active is False
        assert assignments[0].deactivated_at is not None

        # 3. Create second product reusing freed barcode
        res2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Second Item Reusing Code",
                "barcode": "8901234567891",
                "cost_price_paise": 2000,
                "default_selling_price_paise": 2500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 2500,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert res2.status_code == 201


@pytest.mark.asyncio
async def test_only_one_active_generic_code_per_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="barcode-owner-3",
            phone="+919811001113",
            store_name="Barcode Store 3",
        )
        store_id = uuid.UUID(store_id_str)

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Item with changing code",
                "barcode": "8901234567892",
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
        prod = res.json()
        prod_id = uuid.UUID(prod["id"])

        patch = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"barcode": "8901234567893"},
        )
        assert patch.status_code == 200
        assert patch.json()["barcode"] == "8901234567893"

        async with async_session_factory() as db:
            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment)
                    .where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.product_id == prod_id,
                    )
                    .order_by(StoreBarcodeAssignment.created_at)
                )
            ).all()

        assert len(assignments) == 2
        assert assignments[0].code == "8901234567892"
        assert assignments[0].is_active is False
        assert assignments[1].code == "8901234567893"
        assert assignments[1].is_active is True


@pytest.mark.asyncio
async def test_product_response_uses_assignment_as_authority() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="barcode-owner-4",
            phone="+919811001114",
            store_name="Barcode Store 4",
        )
        store_id = uuid.UUID(store_id_str)

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Authority Item",
                "barcode": "8901234567894",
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
        prod = res.json()
        prod_id = uuid.UUID(prod["id"])

        # Check that GET reads from assignment and mirror matches
        get_res = await client.get(f"/api/v1/products/{prod_id}", headers=headers)
        assert get_res.status_code == 200
        assert get_res.json()["barcode"] == "8901234567894"

        async with async_session_factory() as db:
            p_row = await db.scalar(
                select(Product).where(Product.id == prod_id, Product.store_id == store_id)
            )
            a_row = await db.scalar(
                select(StoreBarcodeAssignment).where(
                    StoreBarcodeAssignment.store_id == store_id,
                    StoreBarcodeAssignment.product_id == prod_id,
                    StoreBarcodeAssignment.is_active.is_(True),
                )
            )
            assert p_row is not None and a_row is not None
            # Assert mirror matches assignment
            assert p_row.barcode == a_row.code == "8901234567894"


@pytest.mark.asyncio
async def test_database_rejects_cross_store_product_assignment() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store1_str, headers1 = await bootstrap_test_store(
            client=client,
            uid="barcode-cross-1",
            phone="+919811001115",
            store_name="Cross Store 1",
        )
        _, store2_str, _ = await bootstrap_test_store(
            client=client,
            uid="barcode-cross-2",
            phone="+919811001116",
            store_name="Cross Store 2",
        )
        store2_id = uuid.UUID(store2_str)

        res1 = await client.post(
            "/api/v1/products",
            headers={**headers1, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Store 1 Item",
                "barcode": "8901234567895",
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
        prod1 = res1.json()
        prod1_id = uuid.UUID(prod1["id"])

        async with async_session_factory() as db:
            user1 = await db.scalar(select(User).where(User.firebase_uid == "barcode-cross-1"))
            assert user1 is not None
            user1_id = user1.id

        # Direct SQL insertion with mismatched store_id and product_id
        db_url = "postgresql://postgres:postgres@localhost:5434/retail_db_test"
        with psycopg.connect(db_url) as conn:
            with conn.cursor() as cur:
                with pytest.raises(psycopg.errors.ForeignKeyViolation):
                    cur.execute(
                        "INSERT INTO store_barcode_assignments "
                        "(id, store_id, code, product_id, is_active, origin, "
                        "created_by_user_id, created_at) "
                        "VALUES (%s, %s, %s, %s, %s, %s, %s, now())",
                        (
                            uuid.uuid4(),
                            store2_id,
                            "8901234567896",
                            prod1_id,
                            True,
                            "manual",
                            user1_id,
                        ),
                    )


@pytest.mark.asyncio
async def test_concurrent_assignment_of_same_code_has_one_winner() -> None:
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as setup_client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=setup_client,
            uid="concurrency-bc-owner",
            phone="+919811001117",
            store_name="Concurrency Barcode Store",
        )

    same_code = "8909999888877"

    async def create_prod(client_headers: dict[str, str], name: str) -> int:
        async with AsyncClient(transport=transport, base_url="http://test") as c:
            r = await c.post(
                "/api/v1/products",
                headers={**client_headers, "Idempotency-Key": str(uuid.uuid4())},
                json={
                    "name": name,
                    "barcode": same_code,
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
            return r.status_code

    res1, res2 = await asyncio.gather(
        create_prod(headers, "Winner 1"),
        create_prod(headers, "Winner 2"),
    )

    statuses = [res1, res2]
    assert 201 in statuses
    assert 409 in statuses
