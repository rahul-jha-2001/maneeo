"""Place a retail order with the bot's existing idempotency scope."""

import uuid
from dataclasses import dataclass

from fastapi import status
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.retail.schemas import BotOrder, BotPlaceOrderRequest
from src.bot.retail.views import to_bot_order
from src.orders.schemas import PlaceOrderLine, PlaceOrderRequest
from src.orders.service import OrderService
from src.shared.errors import OrderTotalChangedException
from src.shared.idempotency import ScopedIdempotency
from src.shared.request_hash import canonical_request_hash


@dataclass(frozen=True)
class Placed:
    order: BotOrder
    order_id: uuid.UUID
    created_now: bool


async def place_bot_order(
    db: AsyncSession,
    *,
    store_id: uuid.UUID,
    payload: BotPlaceOrderRequest,
    idempotency_key: uuid.UUID,
    whatsapp_connection_id: uuid.UUID | None = None,
) -> Placed:
    """Commit a new order and its claim, or return a stored replay.

    On error, the caller must roll back before reusing the session.
    """
    body = payload.model_dump(mode="json")
    claim = await ScopedIdempotency.claim(
        db,
        scope_type="bot_order",
        scope_id=str(store_id),
        http_method="POST",
        # Keep the retired route name so previously placed orders still replay.
        route_template="/api/v1/bot/orders",
        idempotency_key=idempotency_key,
        request_hash=canonical_request_hash(path_params={}, body=body),
        user_id=None,
        store_id=store_id,
    )
    if not claim.is_owner:
        if claim.response_body is None:
            raise RuntimeError("Completed bot order claim has no response")
        order_view = BotOrder.model_validate_json(claim.response_body)
        return Placed(order_view, order_view.id, False)

    order = await OrderService.place(
        db,
        store_id=store_id,
        whatsapp_connection_id=whatsapp_connection_id,
        request=PlaceOrderRequest(
            customer_phone=payload.customer_phone,
            customer_name=payload.customer_name or "",
            fulfilment=payload.fulfilment,
            delivery_address=payload.delivery_address,
            conversation_id=payload.conversation_id,
            lines=[PlaceOrderLine(**line.model_dump()) for line in payload.lines],
        ),
    )
    await db.refresh(order, attribute_names=["lines"])

    if order.placed_total_paise != payload.expected_total_paise:
        raise OrderTotalChangedException(
            details={
                "total_paise": order.placed_total_paise,
                "lines": [
                    {
                        "product_id": str(line.product_id),
                        "selling_option_id": str(line.selling_option_id),
                        "unit_price_paise": line.unit_price_paise,
                        "priced_base_quantity": line.priced_base_quantity,
                        "line_total_paise": line.line_total_paise,
                    }
                    for line in order.lines
                ],
            }
        )

    response_body = to_bot_order(order, None)
    await ScopedIdempotency.complete(
        db,
        claim=claim,
        response_code=status.HTTP_201_CREATED,
        response_body=response_body.model_dump_json(),
    )
    await db.commit()
    return Placed(response_body, response_body.id, True)
