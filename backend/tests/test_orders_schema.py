import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from src.customers.models import Customer
from src.main import app
from src.orders.models import Order
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store


async def test_delivery_order_without_address_is_rejected_by_the_database() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, _ = await bootstrap_test_store(client, uid="orders-schema-owner")

    async with async_session_factory() as session:
        customer = Customer(
            store_id=uuid.UUID(store_id),
            phone_number="+919811100001",
            display_name="Asha",
        )
        session.add(customer)
        await session.flush()

        order = Order(
            store_id=uuid.UUID(store_id),
            number=1,
            customer_id=customer.id,
            status="placed",
            fulfilment="delivery",
            delivery_address=None,
            payment_method="cod",
            placed_total_paise=0,
        )
        session.add(order)

        with pytest.raises(IntegrityError, match="chk_orders_delivery_address"):
            await session.flush()


async def test_bill_list_hides_awaiting_payment_unless_asked() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client, uid="orders-bill-filter-owner")

        awaiting_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert awaiting_res.status_code == 201, awaiting_res.text
        awaiting_bill_id = awaiting_res.json()["id"]

        visible_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert visible_res.status_code == 201, visible_res.text
        visible_bill_id = visible_res.json()["id"]

        async with async_session_factory() as session:
            await session.execute(
                text("UPDATE bills SET status = 'awaiting_payment' WHERE id = :id"),
                {"id": uuid.UUID(awaiting_bill_id)},
            )
            await session.commit()

        default_res = await client.get("/api/v1/bills", headers=headers)
        assert default_res.status_code == 200, default_res.text
        default_items = default_res.json()["items"]
        assert all(item["status"] != "awaiting_payment" for item in default_items)
        assert [item["id"] for item in default_items] == [visible_bill_id]

        asked_res = await client.get(
            "/api/v1/bills?status=awaiting_payment",
            headers=headers,
        )
        assert asked_res.status_code == 200, asked_res.text
        asked_items = asked_res.json()["items"]
        assert [item["id"] for item in asked_items] == [awaiting_bill_id]
