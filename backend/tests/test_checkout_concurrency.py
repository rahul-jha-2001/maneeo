import asyncio
import uuid
from unittest.mock import patch

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select

from src.billing.models import Bill, BillLine, BillSettlement
from src.catalog.models import Product
from src.customers.models import Customer
from src.inventory.models import InventoryLedgerEntry
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_concurrent_checkout_customer_upsert() -> None:
    # Two independent checkout requests with the same phone number
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as setup_client:
        _, _, headers = await bootstrap_test_store(
            client=setup_client,
            uid="concurrency-owner",
            phone="+919811009988",
            store_name="Concurrency Superstore",
        )

        # Create product
        prod_res = await setup_client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Atta 5kg",
                "barcode": "8905544332211",
                "cost_price_paise": 20000,
                "default_selling_price_paise": 25000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 100,
                "selling_options": [
                    {
                        "label": "Bag",
                        "base_units_per_input_unit": 1,
                        "price_paise": 25000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        opt_id = prod_res.json()["selling_options"][0]["id"]

        # Create Bill 1
        b1_res = await setup_client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b1_id = b1_res.json()["id"]
        await setup_client.post(
            f"/api/v1/bills/{b1_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

        # Create Bill 2
        b2_res = await setup_client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        b2_id = b2_res.json()["id"]
        await setup_client.post(
            f"/api/v1/bills/{b2_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

    # Perform concurrent checkouts with same phone number using separate clients
    async def do_checkout(bill_id: str, cust_name: str) -> int:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.post(
                f"/api/v1/bills/{bill_id}/checkout",
                headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
                json={
                    "method": "cash",
                    "amount_tendered_paise": 25000,
                    "customer": {
                        "phone_number": "+919876543999",
                        "display_name": cust_name,
                    },
                },
            )
            return res.status_code

    results = await asyncio.gather(
        do_checkout(b1_id, "Customer Alpha"),
        do_checkout(b2_id, "Customer Beta"),
    )
    assert all(code == 200 for code in results)

    # Verify database state
    async with async_session_factory() as session:
        # Exactly one customer row for this phone in this store
        customers = (
            await session.scalars(select(Customer).where(Customer.phone_number == "+919876543999"))
        ).all()
        assert len(customers) == 1
        cust = customers[0]

        # Both settlements point to the same customer
        s1 = await session.scalar(
            select(BillSettlement).where(BillSettlement.bill_id == uuid.UUID(b1_id))
        )
        s2 = await session.scalar(
            select(BillSettlement).where(BillSettlement.bill_id == uuid.UUID(b2_id))
        )
        assert s1 is not None and s1.customer_id == cust.id
        assert s2 is not None and s2.customer_id == cust.id


@pytest.mark.asyncio
async def test_concurrent_same_bill_checkout() -> None:
    # Submit two independent requests on the SAME bill
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as setup_client:
        _, _, headers = await bootstrap_test_store(
            client=setup_client,
            uid="same-bill-owner",
            phone="+919811009977",
            store_name="Same Bill Superstore",
        )

        prod_res = await setup_client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Milk Packet",
                "barcode": "8905544332288",
                "cost_price_paise": 3000,
                "default_selling_price_paise": 3500,
                "base_unit": "piece",
                "opening_stock_base_quantity": 20,
                "selling_options": [
                    {
                        "label": "Packet",
                        "base_units_per_input_unit": 1,
                        "price_paise": 3500,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        prod_id = prod_res.json()["id"]
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await setup_client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]
        await setup_client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 2},
        )

    async def attempt_checkout() -> int:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            res = await client.post(
                f"/api/v1/bills/{bill_id}/checkout",
                headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
                json={"method": "cash", "amount_tendered_paise": 7000},
            )
            return res.status_code

    results = await asyncio.gather(attempt_checkout(), attempt_checkout())
    assert sorted(results) == [200, 409]

    # Exactly one settlement and one stock decrement
    async with async_session_factory() as session:
        settlements = (
            await session.scalars(
                select(BillSettlement).where(BillSettlement.bill_id == uuid.UUID(bill_id))
            )
        ).all()
        assert len(settlements) == 1

        prod = await session.scalar(select(Product).where(Product.id == uuid.UUID(prod_id)))
        assert prod is not None
        # Opening was 20, exactly 2 deducted -> 18
        assert prod.stock_base_quantity == 18

        ledgers = (
            await session.scalars(
                select(InventoryLedgerEntry).where(
                    InventoryLedgerEntry.bill_id == uuid.UUID(bill_id)
                )
            )
        ).all()
        assert len(ledgers) == 1
        assert ledgers[0].delta_base_quantity == -2


@pytest.mark.asyncio
async def test_checkout_injected_failure_rollback() -> None:
    # Inject exception during checkout after settlement is added
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="rollback-owner",
            phone="+919811009966",
            store_name="Rollback Superstore",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Ghee 500g",
                "barcode": "8905544332299",
                "cost_price_paise": 30000,
                "default_selling_price_paise": 35000,
                "base_unit": "piece",
                "opening_stock_base_quantity": 10,
                "selling_options": [
                    {
                        "label": "Jar",
                        "base_units_per_input_unit": 1,
                        "price_paise": 35000,
                        "priced_base_quantity": 1,
                    }
                ],
            },
        )
        prod_id = prod_res.json()["id"]
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]
        await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 1},
        )

        # Monkeypatch ScopedIdempotency.complete to raise a simulated error
        with patch(
            "src.shared.idempotency.ScopedIdempotency.complete",
            side_effect=RuntimeError("Simulated server crash during checkout"),
        ):
            res = await client.post(
                f"/api/v1/bills/{bill_id}/checkout",
                headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
                json={"method": "cash", "amount_tendered_paise": 35000},
            )
            # Should fail with 500 error
            assert res.status_code == 500

    # Verify everything was rolled back atomically
    async with async_session_factory() as session:
        # Bill remains draft
        bill = await session.scalar(select(Bill).where(Bill.id == uuid.UUID(bill_id)))
        assert bill is not None
        assert bill.status == "draft"

        # No settlement row exists
        settlement_count = await session.scalar(
            select(func.count(BillSettlement.id)).where(
                BillSettlement.bill_id == uuid.UUID(bill_id)
            )
        )
        assert settlement_count == 0

        # No ledger entries for this bill
        ledger_count = await session.scalar(
            select(func.count(InventoryLedgerEntry.id)).where(
                InventoryLedgerEntry.bill_id == uuid.UUID(bill_id)
            )
        )
        assert ledger_count == 0

        # Product stock is untouched
        prod = await session.scalar(select(Product).where(Product.id == uuid.UUID(prod_id)))
        assert prod is not None
        assert prod.stock_base_quantity == 10


@pytest.mark.asyncio
async def test_checkout_failure_rolls_back_line_cost_snapshots() -> None:
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(
            client=client,
            uid="cost-rollback-owner",
            phone="+919811009977",
            store_name="Cost Rollback Store",
        )

        prod_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Basmati Rice 25kg",
                "barcode": "8905544332277",
                "cost_price_paise": 100000,
                "cost_basis_base_quantity": 25000,
                "default_selling_price_paise": 150000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 50000,
                "selling_options": [
                    {
                        "label": "5 kg",
                        "base_units_per_input_unit": 5000,
                        "price_paise": 30000,
                        "priced_base_quantity": 5000,
                    }
                ],
            },
        )
        opt_id = prod_res.json()["selling_options"][0]["id"]

        bill_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = bill_res.json()["id"]
        line_res = await client.post(
            f"/api/v1/bills/{bill_id}/lines",
            headers={**headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
            json={"selling_option_id": opt_id, "base_quantity": 5000},
        )
        line_id = line_res.json()["lines"][0]["id"]

        # Monkeypatch ScopedIdempotency.complete to simulate crash during checkout
        with patch(
            "src.shared.idempotency.ScopedIdempotency.complete",
            side_effect=RuntimeError(
                "Simulated server crash during checkout after cost calculation"
            ),
        ):
            res = await client.post(
                f"/api/v1/bills/{bill_id}/checkout",
                headers={**headers, "If-Match": '"2"', "Idempotency-Key": str(uuid.uuid4())},
                json={"method": "cash", "amount_tendered_paise": 30000},
            )
            assert res.status_code == 500

    # Verify line cost was rolled back
    async with async_session_factory() as session:
        bill = await session.scalar(select(Bill).where(Bill.id == uuid.UUID(bill_id)))
        assert bill is not None
        assert bill.status == "draft"

        line = await session.scalar(select(BillLine).where(BillLine.id == uuid.UUID(line_id)))
        assert line is not None
        assert line.cost_price_paise is None
        assert line.cost_basis_base_quantity is None
        assert line.line_cost_total_paise is None
