"""Stock side of a completed sale: locks, checks, snapshots cost, deducts.

The caller owns the transaction. This step never commits, never flushes sync
changes and never touches the bill status, so orders can run it on its own.
"""

import uuid
from collections import defaultdict

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill
from src.catalog.models import Product
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import EmptyBillException, InsufficientStockException, NotFoundException
from src.shared.money import price_for_base_quantity
from src.sync.revisions import mark_sync_changed


async def deduct_stock_for_bill(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    actor_user_id: uuid.UUID,
    bill: Bill,
) -> None:
    from src.billing.models import BillLine

    lines = list(bill.lines) if "lines" in bill.__dict__ else None
    if lines is None:
        res = await db.execute(select(BillLine).where(BillLine.bill_id == bill.id))
        lines = list(res.scalars().all())
    if not lines:
        raise EmptyBillException("Cannot deduct stock for an empty bill")

    required_by_product: dict[uuid.UUID, int] = defaultdict(int)
    for line in lines:
        required_by_product[line.product_id] += line.base_quantity

    sorted_product_ids = sorted(required_by_product.keys())
    products = (
        await db.scalars(
            select(Product)
            .where(Product.id.in_(sorted_product_ids), Product.store_id == store_id)
            .order_by(Product.id.asc())
            .with_for_update()
        )
    ).all()

    prod_map = {product.id: product for product in products}
    if len(prod_map) != len(sorted_product_ids):
        raise NotFoundException("One or more products on the bill were not found")

    for product_id in sorted_product_ids:
        product = prod_map[product_id]
        required_qty = required_by_product[product_id]
        if product.stock_base_quantity < required_qty:
            raise InsufficientStockException(
                message=f"Insufficient stock for {product.name}",
                details={
                    "product_id": str(product.id),
                    "available": product.stock_base_quantity,
                    "required": required_qty,
                },
            )

    # Snapshot product cost.
    for line in lines:
        product = prod_map[line.product_id]
        if product.cost_basis_base_quantity is None:
            line.cost_price_paise = None
            line.cost_basis_base_quantity = None
            line.line_cost_total_paise = None
        else:
            line.cost_price_paise = product.cost_price_paise
            line.cost_basis_base_quantity = product.cost_basis_base_quantity
            line.line_cost_total_paise = price_for_base_quantity(
                base_quantity=line.base_quantity,
                price_paise=product.cost_price_paise,
                priced_base_quantity=product.cost_basis_base_quantity,
            )

    # Deduct stock and record ledger entries.
    for product_id in sorted_product_ids:
        product = prod_map[product_id]
        required_qty = required_by_product[product_id]
        product.stock_base_quantity -= required_qty
        product.version += 1

        db.add(
            InventoryLedgerEntry(
                store_id=store_id,
                product_id=product.id,
                delta_base_quantity=-required_qty,
                type="sale",
                reason=f"Sale on bill #{bill.number}",
                bill_id=bill.id,
                actor_user_id=actor_user_id,
            )
        )

    # Every product deduction above belongs to one stock change for this store.
    mark_sync_changed(db, store_id, "stock")
