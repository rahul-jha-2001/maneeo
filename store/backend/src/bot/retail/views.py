"""Customer lookup and order projection for the bot."""

import uuid
from collections.abc import Iterable

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill
from src.bot.retail.schemas import BotCustomer, BotOrder, BotOrderLine
from src.customers.models import Customer
from src.orders.models import Order
from src.shared.security import normalize_phone_number


async def bill_totals(db: AsyncSession, orders: Iterable[Order]) -> dict[uuid.UUID, int]:
    """Bill totals for the orders that have one, in one query."""
    bill_ids = [order.bill_id for order in orders if order.bill_id is not None]
    if not bill_ids:
        return {}
    rows = await db.execute(select(Bill.id, Bill.total_paise).where(Bill.id.in_(bill_ids)))
    return dict(rows.all())


def to_bot_order(order: Order, bill_total_paise: int | None) -> BotOrder:
    return BotOrder(
        id=order.id,
        number=order.number,
        status=order.status,
        fulfilment=order.fulfilment,
        delivery_address=order.delivery_address,
        status_reason=order.status_reason,
        placed_total_paise=order.placed_total_paise,
        bill_total_paise=bill_total_paise,
        created_at=order.created_at,
        lines=[
            BotOrderLine(
                product_id=line.product_id,
                selling_option_id=line.selling_option_id,
                product_name=line.product_name,
                selling_option_label=line.selling_option_label,
                base_quantity=line.base_quantity,
                packed_base_quantity=line.packed_base_quantity,
                line_total_paise=line.line_total_paise,
            )
            for line in sorted(order.lines, key=lambda line: line.position)
        ],
    )


async def load_customer(db: AsyncSession, store_id: uuid.UUID, phone: str) -> BotCustomer:
    """The customer's bot view. The phone is normalised; a bad one raises 422."""
    normalized = normalize_phone_number(phone)
    customer = await db.scalar(
        select(Customer).where(
            Customer.store_id == store_id,
            Customer.phone_number == normalized,
        )
    )
    if customer is None:
        return BotCustomer(phone=normalized, name=None, last_delivery_address=None)

    name = None if customer.display_name == normalized else customer.display_name
    address = await db.scalar(
        select(Order.delivery_address)
        .where(
            Order.store_id == store_id,
            Order.customer_id == customer.id,
            Order.fulfilment == "delivery",
        )
        .order_by(Order.created_at.desc(), Order.id.desc())
        .limit(1)
    )
    return BotCustomer(phone=normalized, name=name, last_delivery_address=address)
