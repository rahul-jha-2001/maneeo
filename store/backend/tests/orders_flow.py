"""Shared steps for the order flow tests: a store, products, orders moved through states."""

import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any

from httpx import ASGITransport, AsyncClient, Response
from sqlalchemy import select, update

from src.catalog.models import Product, SellingOption
from src.inventory.models import InventoryLedgerEntry
from src.main import app
from src.orders.committed import committed_by_product
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store
from tests.draft_sync_helpers import create_product
from tests.orders_helpers import place_test_order

Product_ = tuple[uuid.UUID, uuid.UUID]  # (product_id, selling_option_id)


@asynccontextmanager
async def api() -> AsyncIterator[AsyncClient]:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        yield client


async def store(
    client: AsyncClient, uid: str = "orders-owner", phone: str = "+919800000099"
) -> tuple[str, dict[str, str]]:
    _, store_id, headers = await bootstrap_test_store(client, uid=uid, phone=phone)
    return store_id, headers


async def sugar(
    client: AsyncClient, headers: dict[str, str], *, name: str = "Sugar", stock: int = 100000
) -> Product_:
    """Loose sugar: 15000 paise per 1000 g."""
    return await create_product(
        client, headers, name=name, base_unit="gram", units_per_input=1000,
        price_paise=15000, opening_stock=stock, kind="measured",
    )  # fmt: skip


async def rice_pack(
    client: AsyncClient, headers: dict[str, str], *, stock: int = 100000
) -> Product_:
    """Rice in 1 kg packs: 9000 paise per pack."""
    return await create_product(
        client, headers, name="Rice", base_unit="gram", units_per_input=1000,
        price_paise=9000, opening_stock=stock, kind="fixed",
    )  # fmt: skip


async def place(
    store_id: str, lines: list[tuple[uuid.UUID, uuid.UUID, int]], **kwargs: Any
) -> uuid.UUID:
    order_id: uuid.UUID = await place_test_order(store_id, lines, **kwargs)
    return order_id


async def get_order(client: AsyncClient, headers: dict[str, str], order_id: uuid.UUID) -> Response:
    return await client.get(f"/api/v1/orders/{order_id}", headers=headers)


async def act(
    client: AsyncClient,
    headers: dict[str, str],
    order_id: uuid.UUID,
    name: str,
    body: dict[str, Any] | None = None,
    *,
    key: str | None = None,
    version: str | None = None,
) -> Response:
    """POST an order action with the current ETag (or the given one) and a fresh key."""
    if version is None:
        version = (await get_order(client, headers, order_id)).headers["ETag"].strip('"')
    return await client.post(
        f"/api/v1/orders/{order_id}/{name}",
        headers={
            **headers,
            "If-Match": f'"{version}"',
            "Idempotency-Key": key or str(uuid.uuid4()),
        },
        json=body or {},
    )


def pack_body(order: dict[str, Any], packed: list[int], by: str | None = "scan") -> dict[str, Any]:
    """One pack entry per order line, in the order's line order."""
    return {
        "lines": [
            {
                "order_line_id": line["id"],
                "packed_base_quantity": qty,
                "confirmed_by": by if qty > 0 else None,
            }
            for line, qty in zip(order["lines"], packed, strict=True)
        ]
    }


async def accepted(
    client: AsyncClient, headers: dict[str, str], order_id: uuid.UUID
) -> dict[str, Any]:
    r = await act(client, headers, order_id, "accept")
    assert r.status_code == 200, r.text
    body: dict[str, Any] = r.json()
    return body


async def packed(
    client: AsyncClient, headers: dict[str, str], order_id: uuid.UUID, quantities: list[int]
) -> dict[str, Any]:
    order = await accepted(client, headers, order_id)
    r = await act(client, headers, order_id, "pack", pack_body(order, quantities))
    assert r.status_code == 200, r.text
    body: dict[str, Any] = r.json()
    return body


async def stock_of(product_id: uuid.UUID) -> int:
    async with async_session_factory() as s:
        value = await s.scalar(select(Product.stock_base_quantity).where(Product.id == product_id))
        assert value is not None
        return value


async def set_stock(product_id: uuid.UUID, quantity: int) -> None:
    async with async_session_factory() as s:
        await s.execute(
            update(Product).where(Product.id == product_id).values(stock_base_quantity=quantity)
        )
        await s.commit()


async def set_option_price(option_id: uuid.UUID, price_paise: int) -> None:
    async with async_session_factory() as s:
        await s.execute(
            update(SellingOption)
            .where(SellingOption.id == option_id)
            .values(price_paise=price_paise)
        )
        await s.commit()


async def deactivate(product_id: uuid.UUID) -> None:
    async with async_session_factory() as s:
        await s.execute(update(Product).where(Product.id == product_id).values(is_active=False))
        await s.commit()


async def ledger(product_id: uuid.UUID, kind: str) -> list[tuple[str, int]]:
    async with async_session_factory() as s:
        rows = await s.execute(
            select(InventoryLedgerEntry.type, InventoryLedgerEntry.delta_base_quantity)
            .where(InventoryLedgerEntry.product_id == product_id, InventoryLedgerEntry.type == kind)
            .order_by(InventoryLedgerEntry.created_at)
        )
        return [(t, d) for t, d in rows.all()]


async def committed(store_id: str) -> dict[uuid.UUID, int]:
    async with async_session_factory() as s:
        return {
            pid: qty
            for pid, qty in (await committed_by_product(s, store_id=uuid.UUID(store_id))).items()
            if qty
        }


async def stock_revision(client: AsyncClient, headers: dict[str, str]) -> int:
    r = await client.get("/api/v1/sync/manifest", headers=headers)
    assert r.status_code == 200, r.text
    revision: int = r.json()["stock_revision"]
    return revision


async def stock_item(
    client: AsyncClient, headers: dict[str, str], product_id: uuid.UUID
) -> dict[str, Any]:
    r = await client.get("/api/v1/sync/stock", headers=headers)
    assert r.status_code == 200, r.text
    item: dict[str, Any] = next(i for i in r.json()["items"] if i["product_id"] == str(product_id))
    return item


async def get_bill(client: AsyncClient, headers: dict[str, str], bill_id: str) -> dict[str, Any]:
    r = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
    assert r.status_code == 200, r.text
    bill: dict[str, Any] = r.json()
    return bill


def error_code(r: Response) -> str:
    code: str = r.json()["error"]["code"]
    return code
