import uuid
from unittest.mock import AsyncMock

import pytest
from httpx import ASGITransport, AsyncClient

from src.customers.models import Customer
from src.customers.service import CustomerService
from src.main import app
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


@pytest.mark.asyncio
async def test_customer_lookup_and_tenant_isolation() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers1 = await bootstrap_test_store(
            client=client,
            uid="cust-owner-1",
            phone="+919811223311",
            store_name="Cust Store 1",
        )
        _, _, headers2 = await bootstrap_test_store(
            client=client,
            uid="cust-owner-2",
            phone="+919811223312",
            store_name="Cust Store 2",
        )

        # 1. Lookup non-existent customer -> 404 customer_not_found
        res_not_found = await client.get(
            "/api/v1/customers/lookup?phone_number=%2B919876543210",
            headers=headers1,
        )
        assert res_not_found.status_code == 404
        assert res_not_found.json()["error"]["code"] == "customer_not_found"

        # 2. Lookup with unnormalized 10-digit phone number (non-existent)
        res_unnorm = await client.get(
            "/api/v1/customers/lookup?phone_number=9876543210",
            headers=headers1,
        )
        assert res_unnorm.status_code == 404
        assert res_unnorm.json()["error"]["code"] == "customer_not_found"

        # 3. Create customer directly in DB for Store 1
        store1_id = uuid.UUID(headers1["X-Store-ID"])
        async with async_session_factory() as session:
            cust = Customer(
                store_id=store1_id,
                phone_number="+919876543210",
                display_name="Ramesh Kumar",
            )
            session.add(cust)
            await session.commit()

        # 4. Lookup from Store 1 with explicit E.164
        res_found = await client.get(
            "/api/v1/customers/lookup?phone_number=%2B919876543210",
            headers=headers1,
        )
        assert res_found.status_code == 200
        data = res_found.json()
        assert data["phone_number"] == "+919876543210"
        assert data["display_name"] == "Ramesh Kumar"

        # 5. Lookup from Store 1 with 10-digit number (normalized automatically)
        res_norm = await client.get(
            "/api/v1/customers/lookup?phone_number=9876543210",
            headers=headers1,
        )
        assert res_norm.status_code == 200
        assert res_norm.json()["phone_number"] == "+919876543210"

        # 6. Cross-store isolation: Store 2 cannot see Store 1's customer
        res_cross = await client.get(
            "/api/v1/customers/lookup?phone_number=%2B919876543210",
            headers=headers2,
        )
        assert res_cross.status_code == 404
        assert res_cross.json()["error"]["code"] == "customer_not_found"


@pytest.mark.asyncio
async def test_customer_upsert_for_checkout_behavior_and_no_commit() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, h1 = await bootstrap_test_store(
            client=client,
            uid="cust-upsert-1",
            phone="+919811223313",
            store_name="Cust Upsert Store 1",
        )
        _, _, h2 = await bootstrap_test_store(
            client=client,
            uid="cust-upsert-2",
            phone="+919811223314",
            store_name="Cust Upsert Store 2",
        )
        store1_id = uuid.UUID(h1["X-Store-ID"])
        store2_id = uuid.UUID(h2["X-Store-ID"])
        phone = "9876543210"

        async with async_session_factory() as session:
            # 1. Upsert for checkout creates customer and DOES NOT commit
            commit_mock = AsyncMock()
            orig_commit = session.commit
            session.commit = commit_mock  # type: ignore[method-assign]

        cust1 = await CustomerService.upsert_for_checkout(
            session,
            store_id=store1_id,
            phone_number=phone,
            display_name="  Ramesh Kumar  ",
        )
        assert cust1.phone_number == "+919876543210"
        assert cust1.display_name == "Ramesh Kumar"
        assert commit_mock.await_count == 0

        # Restore commit and manually commit for test continuation
        session.commit = orig_commit  # type: ignore[method-assign]
        await session.commit()

        # 2. Same store, changed name -> updates name without commit
        session.commit = commit_mock  # type: ignore[method-assign]
        cust1_updated = await CustomerService.upsert_for_checkout(
            session,
            store_id=store1_id,
            phone_number=phone,
            display_name="Ramesh K.",
        )
        assert cust1_updated.id == cust1.id
        assert cust1_updated.display_name == "Ramesh K."
        assert commit_mock.await_count == 0
        session.commit = orig_commit  # type: ignore[method-assign]
        await session.commit()

        # 3. Same phone in Store 2 creates an independent customer
        cust2 = await CustomerService.upsert_for_checkout(
            session,
            store_id=store2_id,
            phone_number=phone,
            display_name="Different Store Customer",
        )
        assert cust2.id != cust1.id
        assert cust2.store_id == store2_id
        assert cust2.phone_number == "+919876543210"
        await session.commit()
