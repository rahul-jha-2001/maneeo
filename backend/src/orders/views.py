"""How an order is shown by the API."""

import uuid

from src.orders.models import Order
from src.orders.schemas import (
    OrderEventResponse,
    OrderLineCustomer,
    OrderLineResponse,
    OrderResponse,
)


def customer_view(order: Order) -> OrderLineCustomer:
    customer = order.customer
    return OrderLineCustomer(
        id=customer.id, phone_number=customer.phone_number, display_name=customer.display_name
    )


def to_order_response(
    order: Order,
    available: dict[uuid.UUID, int],
    bill_total_paise: int | None,
    settlement_method: str | None = None,
    settlement_status: str | None = None,
    actor_names: dict[uuid.UUID, str] | None = None,
) -> OrderResponse:
    lines = [
        OrderLineResponse(
            id=line.id,
            product_id=line.product_id,
            product_name=line.product_name,
            selling_option_id=line.selling_option_id,
            selling_option_label=line.selling_option_label,
            selling_option_kind=line.selling_option_kind,
            product_base_unit=line.product_base_unit,
            base_units_per_input_unit=line.base_units_per_input_unit,
            base_quantity=line.base_quantity,
            unit_price_paise=line.unit_price_paise,
            priced_base_quantity=line.priced_base_quantity,
            line_total_paise=line.line_total_paise,
            packed_base_quantity=line.packed_base_quantity,
            confirmed_by=line.confirmed_by,
            available_base_quantity=available.get(line.product_id, 0),
        )
        for line in sorted(order.lines, key=lambda item: item.position)
    ]
    events = [
        OrderEventResponse(
            from_status=event.from_status,
            to_status=event.to_status,
            action=event.action,
            actor_user_id=event.actor_user_id,
            actor_name=(actor_names or {}).get(event.actor_user_id)
            if event.actor_user_id
            else None,
            remark=event.remark,
            created_at=event.created_at,
        )
        for event in sorted(order.events, key=lambda item: item.created_at)
    ]
    return OrderResponse(
        id=order.id,
        number=order.number,
        status=order.status,
        fulfilment=order.fulfilment,
        delivery_address=order.delivery_address,
        payment_method=order.payment_method,
        customer=customer_view(order),
        placed_total_paise=order.placed_total_paise,
        bill_id=order.bill_id,
        bill_total_paise=bill_total_paise,
        settlement_method=settlement_method,
        settlement_status=settlement_status,
        status_reason=order.status_reason,
        version=order.version,
        created_at=order.created_at,
        updated_at=order.updated_at,
        lines=lines,
        events=events,
    )
