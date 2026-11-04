import uuid
from typing import Iterable, Optional

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.orders.models import Order, OrderLine


async def committed_by_product(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    product_ids: Optional[Iterable[uuid.UUID]] = None,
    exclude_order_id: Optional[uuid.UUID] = None,
) -> dict[uuid.UUID, int]:
    stmt = (
        select(OrderLine.product_id, func.sum(OrderLine.base_quantity).label("qty"))
        .join(Order, Order.id == OrderLine.order_id)
        .where(Order.store_id == store_id, Order.status == "accepted")
        .group_by(OrderLine.product_id)
    )
    if exclude_order_id is not None:
        stmt = stmt.where(Order.id != exclude_order_id)
    ids = list(product_ids) if product_ids is not None else None
    if ids is not None:
        stmt = stmt.where(OrderLine.product_id.in_(ids))
    result = await db.execute(stmt)
    out: dict[uuid.UUID, int] = {}
    for pid, qty in result.all():
        out[pid] = int(qty or 0)
    if ids is not None:
        for pid in ids:
            out.setdefault(pid, 0)
    return out


async def available_by_product(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    product_ids: Iterable[uuid.UUID],
) -> dict[uuid.UUID, int]:
    from src.catalog.models import Product

    committed = await committed_by_product(db, store_id=store_id, product_ids=product_ids)
    products = await db.execute(
        select(Product.id, Product.stock_base_quantity).where(
            Product.store_id == store_id, Product.id.in_(list(product_ids))
        )
    )
    out: dict[uuid.UUID, int] = {}
    for pid, stock in products.all():
        out[pid] = (stock or 0) - committed.get(pid, 0)
    for pid in product_ids:
        out.setdefault(pid, -committed.get(pid, 0))
    return out