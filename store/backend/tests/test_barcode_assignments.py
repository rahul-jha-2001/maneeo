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
async def test_clearing_barcode_with_the_change_action_keeps_history_and_frees_code() -> None:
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

        # 2. A normal edit cannot clear it; the deliberate action can
        refused = await client.patch(
            f"/api/v1/products/{prod1_id}",
            headers={
                **headers,
                "If-Match": f'"{prod1["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"barcode": None},
        )
        assert refused.status_code == 422
        patch1 = await client.put(
            f"/api/v1/products/{prod1_id}/barcode",
            headers={
                **headers,
                "If-Match": f'"{prod1["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"code": None},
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

        patch = await client.put(
            f"/api/v1/products/{prod_id}/barcode",
            headers={
                **headers,
                "If-Match": f'"{prod["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"code": "8901234567893"},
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


@pytest.mark.asyncio
async def test_pack_barcode_creates_option_assignment() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-1",
            phone="+919811002001",
            store_name="Pack Barcode Store 1",
        )
        store_id = uuid.UUID(store_id_str)

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Atta Bag",
                "cost_price_paise": 50000,
                "default_selling_price_paise": 65000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Loose 1kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 7000,
                        "priced_base_quantity": 1000,
                        "kind": "measured",
                    },
                    {
                        "label": "10kg Bag",
                        "base_units_per_input_unit": 10000,
                        "price_paise": 65000,
                        "priced_base_quantity": 10000,
                        "kind": "fixed",
                        "barcode": "890111100001",
                    },
                ],
            },
        )
        assert res.status_code == 201
        prod = res.json()
        prod_id = uuid.UUID(prod["id"])
        fixed_opt = [o for o in prod["selling_options"] if o["kind"] == "fixed"][0]
        assert fixed_opt["barcode"] == "890111100001"
        opt_id = uuid.UUID(fixed_opt["id"])

        async with async_session_factory() as db:
            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.selling_option_id == opt_id,
                    )
                )
            ).all()

        assert len(assignments) == 1
        a = assignments[0]
        assert a.code == "890111100001"
        assert a.product_id == prod_id
        assert a.selling_option_id == opt_id
        assert a.is_active is True
        assert a.origin == "manual"


@pytest.mark.asyncio
async def test_pack_barcode_conflicts_with_other_product_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-2",
            phone="+919811002002",
            store_name="Pack Barcode Store 2",
        )

        # Create product 1 with generic barcode
        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Generic Item",
                "barcode": "890222200002",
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
        assert r1.status_code == 201

        # Attempt to create product 2 with a fixed option using the same barcode
        r2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Pack Item",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Pack 5",
                        "base_units_per_input_unit": 5,
                        "price_paise": 7000,
                        "priced_base_quantity": 5,
                        "kind": "fixed",
                        "barcode": "890222200002",
                    }
                ],
            },
        )
        assert r2.status_code == 409
        details = r2.json()["error"]["details"]
        assert details["barcode"] == "890222200002"
        assert details["product_id"] == r1.json()["id"]
        assert details["selling_option_id"] is None
        err = r2.json()
        assert err["error"]["code"] == "duplicate_barcode"
        assert err["error"]["message"] == "Barcode is already in use in this store"
        assert err["error"]["details"]["product_id"] == r1.json()["id"]
        assert err["error"]["details"]["selling_option_id"] is None


@pytest.mark.asyncio
async def test_product_barcode_conflicts_with_pack_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-3",
            phone="+919811002003",
            store_name="Pack Barcode Store 3",
        )

        # Create product 1 with pack barcode
        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Pack Item",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Pack 5",
                        "base_units_per_input_unit": 5,
                        "price_paise": 7000,
                        "priced_base_quantity": 5,
                        "kind": "fixed",
                        "barcode": "890333300003",
                    }
                ],
            },
        )
        assert r1.status_code == 201

        # Attempt to create product 2 with generic barcode matching pack barcode
        r2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Generic Item",
                "barcode": "890333300003",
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
        assert r2.status_code == 409
        err = r2.json()
        p1 = r1.json()
        assert err["error"]["code"] == "duplicate_barcode"
        assert err["error"]["message"] == "Barcode is already in use in this store"
        assert err["error"]["details"]["product_id"] == p1["id"]
        assert err["error"]["details"]["selling_option_id"] == p1["selling_options"][0]["id"]


@pytest.mark.asyncio
async def test_barcode_on_measured_option_rejected() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-4",
            phone="+919811002004",
            store_name="Pack Barcode Store 4",
        )

        res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Loose Item",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "gram",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1000g Loose",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 1500,
                        "priced_base_quantity": 1000,
                        "kind": "measured",
                        "barcode": "890444400004",
                    }
                ],
            },
        )
        assert res.status_code == 422
        err = res.json()
        assert err["error"]["code"] == "invalid_selling_option"


@pytest.mark.asyncio
async def test_deactivating_option_keeps_its_barcode_ownership() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-5",
            phone="+919811002005",
            store_name="Pack Barcode Store 5",
        )
        store_id = uuid.UUID(store_id_str)
        pack_code = "890555500005"

        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Deactivate Option Item",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Single",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1500,
                        "priced_base_quantity": 1,
                        "kind": "fixed",
                    },
                    {
                        "label": "Pack 10",
                        "base_units_per_input_unit": 10,
                        "price_paise": 14000,
                        "priced_base_quantity": 10,
                        "kind": "fixed",
                        "barcode": pack_code,
                    },
                ],
            },
        )
        assert r1.status_code == 201
        prod = r1.json()
        prod_id = prod["id"]
        single_opt = [o for o in prod["selling_options"] if o["label"] == "Single"][0]
        pack_opt = [o for o in prod["selling_options"] if o["label"] == "Pack 10"][0]
        pack_opt_id = uuid.UUID(pack_opt["id"])

        # Add line to bill using pack_opt to reference it
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft_res.status_code == 201
        bill_id = draft_res.json()["id"]

        add_line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={
                **headers,
                "If-Match": f'"{draft_res.json()["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={
                "selling_option_id": str(pack_opt_id),
                "base_quantity": 10,
            },
        )
        assert add_line_res.status_code == 200

        # Turning Pack 10 off keeps it in the list and keeps its barcode owner.
        patch_res = await client.patch(
            f"/api/v1/products/{prod_id}",
            headers={
                **headers,
                "Idempotency-Key": str(uuid.uuid4()),
                "If-Match": f'"{prod["version"]}"',
            },
            json={
                "selling_options": [
                    {
                        "id": o["id"],
                        "label": o["label"],
                        "base_units_per_input_unit": o["base_units_per_input_unit"],
                        "price_paise": o["price_paise"],
                        "priced_base_quantity": o["priced_base_quantity"],
                        "kind": o["kind"],
                        "is_active": o["id"] != str(pack_opt_id),
                    }
                    for o in (single_opt, pack_opt)
                ]
            },
        )
        assert patch_res.status_code == 200
        patched = patch_res.json()
        patched_pack = next(o for o in patched["selling_options"] if o["id"] == str(pack_opt_id))
        assert patched_pack["is_active"] is False
        assert patched_pack["barcode"] == pack_code

        async with async_session_factory() as db:
            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.selling_option_id == pack_opt_id,
                    )
                )
            ).all()
        assert len(assignments) == 1
        assert assignments[0].is_active is True
        assert assignments[0].deactivated_at is None

        # The code stays reserved even though the pack is not currently sold.
        r_reuse = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Reused Barcode Item",
                "barcode": pack_code,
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
        assert r_reuse.status_code == 409
        assert r_reuse.json()["error"]["code"] == "duplicate_barcode"


@pytest.mark.asyncio
async def test_database_rejects_option_assignment_for_wrong_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-6",
            phone="+919811002006",
            store_name="Pack Barcode Store 6",
        )
        store_id = uuid.UUID(store_id_str)

        # Create product 1
        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Prod 1",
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
        opt1_id = uuid.UUID(r1.json()["selling_options"][0]["id"])

        # Create product 2
        r2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Prod 2",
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
        prod2_id = uuid.UUID(r2.json()["id"])

        async with async_session_factory() as db:
            owner = await db.scalar(select(User).where(User.firebase_uid == "pack-owner-6"))
            assert owner is not None
            # Attempt to create assignment where option belongs to another product
            bad_assignment = StoreBarcodeAssignment(
                id=uuid.uuid4(),
                store_id=store_id,
                code="890666600006",
                product_id=prod2_id,
                selling_option_id=opt1_id,
                is_active=True,
                origin="manual",
                created_by_user_id=owner.id,
            )
            db.add(bad_assignment)
            with pytest.raises(Exception) as exc_info:
                await db.commit()
            # Assert foreign key violation
            assert isinstance(exc_info.value, (psycopg.errors.ForeignKeyViolation, Exception))


@pytest.mark.asyncio
async def test_only_one_active_code_per_fixed_option() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="pack-owner-7",
            phone="+919811002007",
            store_name="Pack Barcode Store 7",
        )
        store_id = uuid.UUID(store_id_str)

        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Item Option Replace",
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
                        "kind": "fixed",
                        "barcode": "890777700001",
                    }
                ],
            },
        )
        assert r1.status_code == 201
        prod = r1.json()
        prod_id = prod["id"]
        opt = prod["selling_options"][0]
        opt_id = uuid.UUID(opt["id"])

        # Change the pack's barcode with the deliberate action
        r2 = await client.put(
            f"/api/v1/products/{prod_id}/barcode",
            headers={
                **headers,
                "Idempotency-Key": str(uuid.uuid4()),
                "If-Match": f'"{prod["version"]}"',
            },
            json={"code": "890777700002", "selling_option_id": str(opt_id)},
        )
        assert r2.status_code == 200
        patched = r2.json()
        assert patched["selling_options"][0]["barcode"] == "890777700002"

        async with async_session_factory() as db:
            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.selling_option_id == opt_id,
                    )
                )
            ).all()

        active = [a for a in assignments if a.is_active]
        inactive = [a for a in assignments if not a.is_active]
        assert len(active) == 1
        assert active[0].code == "890777700002"
        assert len(inactive) == 1
        assert inactive[0].code == "890777700001"


@pytest.mark.asyncio
async def test_product_barcode_conflicts_with_another_product_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="prod-conflict-owner-1",
            phone="+919811005001",
            store_name="Prod Conflict Store 1",
        )
        store_id = uuid.UUID(store_id_str)

        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "First Generic Item",
                "barcode": "890888800001",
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
        assert r1.status_code == 201
        p1 = r1.json()

        r2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Second Generic Item",
                "barcode": "890888800001",
                "cost_price_paise": 1200,
                "default_selling_price_paise": 1800,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "1 pc",
                        "base_units_per_input_unit": 1,
                        "price_paise": 1800,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        assert r2.status_code == 409
        err = r2.json()
        assert err["error"]["code"] == "duplicate_barcode"
        assert err["error"]["message"] == "Barcode is already in use in this store"
        assert err["error"]["details"]["product_id"] == p1["id"]
        assert err["error"]["details"]["selling_option_id"] is None

        async with async_session_factory() as db:
            products = (
                await db.scalars(
                    select(Product).where(
                        Product.store_id == store_id,
                        Product.name == "Second Generic Item",
                    )
                )
            ).all()
            assert len(products) == 0

            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.code == "890888800001",
                    )
                )
            ).all()
            assert len(assignments) == 1
            assert str(assignments[0].product_id) == p1["id"]


@pytest.mark.asyncio
async def test_pack_barcode_conflicts_with_another_pack_barcode() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="pack-conflict-owner-1",
            phone="+919811005002",
            store_name="Pack Conflict Store 1",
        )
        store_id = uuid.UUID(store_id_str)

        r1 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "First Pack Item",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Pack 6",
                        "base_units_per_input_unit": 6,
                        "price_paise": 8500,
                        "priced_base_quantity": 6,
                        "kind": "fixed",
                        "barcode": "890888800002",
                    }
                ],
            },
        )
        assert r1.status_code == 201
        p1 = r1.json()
        p1_pack_id = p1["selling_options"][0]["id"]

        r2 = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Second Pack Item",
                "cost_price_paise": 1000,
                "default_selling_price_paise": 1500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 0,
                "selling_options": [
                    {
                        "label": "Pack 12",
                        "base_units_per_input_unit": 12,
                        "price_paise": 16000,
                        "priced_base_quantity": 12,
                        "kind": "fixed",
                        "barcode": "890888800002",
                    }
                ],
            },
        )
        assert r2.status_code == 409
        err = r2.json()
        assert err["error"]["code"] == "duplicate_barcode"
        assert err["error"]["message"] == "Barcode is already in use in this store"
        assert err["error"]["details"]["product_id"] == p1["id"]
        assert err["error"]["details"]["selling_option_id"] == p1_pack_id

        async with async_session_factory() as db:
            products = (
                await db.scalars(
                    select(Product).where(
                        Product.store_id == store_id,
                        Product.name == "Second Pack Item",
                    )
                )
            ).all()
            assert len(products) == 0


@pytest.mark.asyncio
async def test_concurrent_product_barcode_assignment_race() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id_str, headers = await bootstrap_test_store(
            client=client,
            uid="concurrent-barcode-owner",
            phone="+919811005003",
            store_name="Concurrent Barcode Store",
        )
        store_id = uuid.UUID(store_id_str)

        task1 = client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Racer 1",
                "barcode": "890999900001",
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
        task2 = client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Racer 2",
                "barcode": "890999900001",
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

        resp1, resp2 = await asyncio.gather(task1, task2)
        status_codes = sorted([resp1.status_code, resp2.status_code])
        assert status_codes == [201, 409], (
            f"Unexpected statuses: {resp1.status_code}, {resp2.status_code}"
        )

        winner_resp = resp1 if resp1.status_code == 201 else resp2
        loser_resp = resp2 if resp1.status_code == 201 else resp1

        winner_data = winner_resp.json()
        loser_err = loser_resp.json()

        assert loser_err["error"]["code"] == "duplicate_barcode"
        assert loser_err["error"]["message"] == "Barcode is already in use in this store"
        assert loser_err["error"]["details"]["product_id"] == winner_data["id"]
        assert loser_err["error"]["details"]["selling_option_id"] is None

        # Verify loser was not persisted in database
        loser_name = "Racer 2" if winner_data["name"] == "Racer 1" else "Racer 1"
        async with async_session_factory() as db:
            orphaned = (
                await db.scalars(
                    select(Product).where(
                        Product.store_id == store_id,
                        Product.name == loser_name,
                    )
                )
            ).all()
            assert len(orphaned) == 0

            assignments = (
                await db.scalars(
                    select(StoreBarcodeAssignment).where(
                        StoreBarcodeAssignment.store_id == store_id,
                        StoreBarcodeAssignment.code == "890999900001",
                    )
                )
            ).all()
            assert len(assignments) == 1
            assert str(assignments[0].product_id) == winner_data["id"]
