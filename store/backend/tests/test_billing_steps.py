"""Tests for the stock, payment, and numbering steps split out of checkout."""

import uuid

import pytest
from httpx import ASGITransport, AsyncClient, Response
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill
from src.billing.numbers import next_bill_number
from src.billing.stock_step import deduct_stock_for_bill
from src.catalog.models import Product
from src.inventory.models import InventoryLedgerEntry
from src.main import app
from src.shared.database import async_session_factory
from src.shared.errors import InsufficientStockException
from tests.draft_sync_helpers import bootstrap_store, create_product


async def _create_bill(client: AsyncClient, headers: dict[str, str]) -> tuple[uuid.UUID, str]:
    res = await client.post(
        "/api/v1/bills",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
    )
    assert res.status_code == 201, res.text
    return uuid.UUID(res.json()["id"]), res.headers["ETag"]


async def _add_line(
    client: AsyncClient,
    headers: dict[str, str],
    bill_id: uuid.UUID,
    *,
    selling_option_id: uuid.UUID,
    base_quantity: int,
    if_match: str,
) -> Response:
    res = await client.post(
        f"/api/v1/bills/{bill_id}/lines",
        headers={
            **headers,
            "Idempotency-Key": str(uuid.uuid4()),
            "If-Match": if_match,
        },
        json={"selling_option_id": str(selling_option_id), "base_quantity": base_quantity},
    )
    assert res.status_code == 200, res.text
    return res


async def _create_bill_with_line(
    client: AsyncClient,
    headers: dict[str, str],
    *,
    selling_option_id: uuid.UUID,
    base_quantity: int,
) -> uuid.UUID:
    bill_id, etag = await _create_bill(client, headers)
    await _add_line(
        client,
        headers,
        bill_id,
        selling_option_id=selling_option_id,
        base_quantity=base_quantity,
        if_match=etag,
    )
    return bill_id


async def _load_bill(session: AsyncSession, bill_id: uuid.UUID) -> Bill:
    bill = await session.scalar(
        select(Bill).options(selectinload(Bill.lines)).where(Bill.id == bill_id)
    )
    assert bill is not None
    return bill


async def _snapshot_after(
    session: AsyncSession, product_id: uuid.UUID, bill_id: uuid.UUID
) -> tuple[int, list[tuple[str, int, uuid.UUID | None]], str, int | None]:
    product = await session.get(Product, product_id)
    assert product is not None
    stock_base_quantity = product.stock_base_quantity

    entries = (
        await session.scalars(
            select(InventoryLedgerEntry).where(InventoryLedgerEntry.bill_id == bill_id)
        )
    ).all()
    entry_shapes = [(entry.type, entry.delta_base_quantity, entry.bill_id) for entry in entries]

    bill = await _load_bill(session, bill_id)
    return (
        stock_base_quantity,
        entry_shapes,
        bill.status,
        bill.lines[0].line_cost_total_paise if bill.lines else None,
    )


async def test_deduct_stock_for_bill_deducts_and_writes_one_sale_entry_per_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(client, uid="stock-step-owner", phone="+919876500101")
        product_id, selling_option_id = await create_product(
            client,
            headers,
            kind="measured",
            cost_basis_base_quantity=1000,
            opening_stock=5000,
        )
        bill_id = await _create_bill_with_line(
            client,
            headers,
            selling_option_id=selling_option_id,
            base_quantity=2000,
        )

    async with async_session_factory() as session:
        bill = await _load_bill(session, bill_id)
        await deduct_stock_for_bill(
            session,
            store_id=bill.store_id,
            actor_user_id=bill.creator_user_id,
            bill=bill,
            allow_negative=False,
        )
        await session.commit()

    async with async_session_factory() as session:
        stock, entry_shapes, _, line_cost_total_paise = await _snapshot_after(
            session, product_id, bill_id
        )

    assert stock == 3000
    assert entry_shapes == [("sale", -2000, bill_id)]
    assert line_cost_total_paise == 20000


async def test_deduct_stock_for_bill_writes_one_entry_per_product_across_options() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(
            client, uid="multi-option-owner", phone="+919876500104"
        )
        product_res = await client.post(
            "/api/v1/products",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
            json={
                "name": "Two Option Rice",
                "cost_price_paise": 10000,
                "cost_basis_base_quantity": 1000,
                "default_selling_price_paise": 15000,
                "base_unit": "gram",
                "opening_stock_base_quantity": 5000,
                "selling_options": [
                    {
                        "label": "1 kg",
                        "base_units_per_input_unit": 1000,
                        "price_paise": 15000,
                        "priced_base_quantity": 1000,
                        "sort_order": 0,
                        "kind": "measured",
                    },
                    {
                        "label": "500 g",
                        "base_units_per_input_unit": 500,
                        "price_paise": 8000,
                        "priced_base_quantity": 500,
                        "sort_order": 1,
                        "kind": "measured",
                    },
                ],
            },
        )
        assert product_res.status_code == 201, product_res.text
        product_data = product_res.json()
        product_id = uuid.UUID(product_data["id"])
        first_option_id = uuid.UUID(product_data["selling_options"][0]["id"])
        second_option_id = uuid.UUID(product_data["selling_options"][1]["id"])

        bill_id, bill_etag = await _create_bill(client, headers)
        first_line = await _add_line(
            client,
            headers,
            bill_id,
            selling_option_id=first_option_id,
            base_quantity=2000,
            if_match=bill_etag,
        )
        await _add_line(
            client,
            headers,
            bill_id,
            selling_option_id=second_option_id,
            base_quantity=1000,
            if_match=first_line.headers["ETag"],
        )

    async with async_session_factory() as session:
        bill = await _load_bill(session, bill_id)
        await deduct_stock_for_bill(
            session,
            store_id=bill.store_id,
            actor_user_id=bill.creator_user_id,
            bill=bill,
            allow_negative=False,
        )
        await session.commit()

    # Two bill lines, one product: one ledger row for the summed 3000 g.
    async with async_session_factory() as session:
        stock, entry_shapes, _, _ = await _snapshot_after(session, product_id, bill_id)

    assert stock == 2000
    assert entry_shapes == [("sale", -3000, bill_id)]


async def test_deduct_stock_for_bill_refuses_short_stock_and_changes_nothing() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(
            client, uid="short-stock-owner", phone="+919876500102"
        )
        product_id, selling_option_id = await create_product(
            client,
            headers,
            kind="measured",
            opening_stock=5000,
        )
        bill_id = await _create_bill_with_line(
            client,
            headers,
            selling_option_id=selling_option_id,
            base_quantity=6000,
        )

    async with async_session_factory() as session:
        bill = await _load_bill(session, bill_id)
        with pytest.raises(InsufficientStockException) as err:
            await deduct_stock_for_bill(
                session,
                store_id=bill.store_id,
                actor_user_id=bill.creator_user_id,
                bill=bill,
                allow_negative=False,
            )
        await session.rollback()

    assert err.value.details == {
        "product_id": str(product_id),
        "available": 5000,
        "required": 6000,
    }

    async with async_session_factory() as session:
        stock, entry_shapes, bill_status, line_cost_total_paise = await _snapshot_after(
            session, product_id, bill_id
        )

    assert stock == 5000
    assert entry_shapes == []
    assert bill_status == "draft"
    assert line_cost_total_paise is None


async def test_deduct_stock_for_bill_does_not_commit() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(
            client, uid="deduct-rollback-owner", phone="+919876500105"
        )
        product_id, selling_option_id = await create_product(
            client,
            headers,
            kind="measured",
            cost_basis_base_quantity=1000,
            opening_stock=5000,
        )
        bill_id = await _create_bill_with_line(
            client,
            headers,
            selling_option_id=selling_option_id,
            base_quantity=2000,
        )

    async with async_session_factory() as session:
        bill = await _load_bill(session, bill_id)
        await deduct_stock_for_bill(
            session,
            store_id=bill.store_id,
            actor_user_id=bill.creator_user_id,
            bill=bill,
            allow_negative=False,
        )
        # The step must not have committed on its own.
        await session.rollback()

    async with async_session_factory() as session:
        stock, entry_shapes, bill_status, line_cost_total_paise = await _snapshot_after(
            session, product_id, bill_id
        )

    assert stock == 5000
    assert entry_shapes == []
    assert bill_status == "draft"
    assert line_cost_total_paise is None


async def test_next_bill_number_continues_the_store_sequence() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_store(
            client, uid="bill-number-owner", phone="+919876500103"
        )
        bill_id, _ = await _create_bill(client, headers)
        res = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert res.status_code == 200, res.text
        assert res.json()["number"] == 1

    async with async_session_factory() as session:
        existing_max = await session.scalar(
            select(func.max(Bill.number)).where(Bill.store_id == uuid.UUID(store_id))
        )
        assert existing_max == 1
        assert await next_bill_number(session, uuid.UUID(store_id)) == existing_max + 1


@pytest.mark.asyncio
async def test_deduct_stock_for_an_empty_bill_raises() -> None:
    from src.billing.models import Bill
    from src.billing.stock_step import deduct_stock_for_bill
    from src.shared.database import async_session_factory
    from src.shared.errors import EmptyBillException

    bill = Bill(store_id=uuid.uuid4(), number=1, status="draft", total_paise=0, version=1)
    async with async_session_factory() as db:
        with pytest.raises(EmptyBillException):
            await deduct_stock_for_bill(
                db,
                store_id=bill.store_id,
                actor_user_id=uuid.uuid4(),
                bill=bill,
                allow_negative=False,
            )


async def test_deduct_stock_for_bill_allows_negative_when_allow_negative_is_true() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_store(
            client, uid="allow-neg-step-owner", phone="+919876500106"
        )
        product_id, selling_option_id = await create_product(
            client,
            headers,
            base_unit="piece",
            units_per_input=1,
            price_paise=1000,
            kind="fixed",
            opening_stock=0,
        )
        bill_id = await _create_bill_with_line(
            client,
            headers,
            selling_option_id=selling_option_id,
            base_quantity=1,
        )

    async with async_session_factory() as session:
        bill = await _load_bill(session, bill_id)
        await deduct_stock_for_bill(
            session,
            store_id=bill.store_id,
            actor_user_id=bill.creator_user_id,
            bill=bill,
            allow_negative=True,
        )
        await session.commit()

    async with async_session_factory() as session:
        stock, entry_shapes, _, _ = await _snapshot_after(session, product_id, bill_id)

    assert stock == -1
    assert entry_shapes == [("sale", -1, bill_id)]
