"""The bot allowlist. Every route on this router authenticates with X-Bot-Key."""

import uuid

from fastapi import APIRouter, BackgroundTasks, Depends, Query, Request, Response, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.retail.catalogue import load_bot_catalogue, load_revisions
from src.bot.retail.outbox import ack_events, pending_events
from src.bot.retail.schemas import (
    BotCatalogue,
    BotCustomer,
    BotOrder,
    BotOrderList,
    BotOutbox,
    BotOutboxAck,
    BotOutboxAckResponse,
    BotOutboxItem,
    BotPlaceOrderRequest,
    BotStore,
)
from src.bot.retail.views import bill_totals, load_customer, to_bot_order
from src.bot_api.dependencies import BotCaller, get_bot_caller
from src.devices.push import PushSender, get_push_sender, notify_new_order
from src.orders.models import Order
from src.orders.schemas import PlaceOrderRequest
from src.orders.service import OrderService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key
from src.shared.errors import (
    OrderNotFoundException,
    OrderTotalChangedException,
    StoreNotFoundException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.request_hash import canonical_request_hash
from src.stores.models import Store

bot_router = APIRouter(prefix="/api/v1/bot", tags=["bot"])


@bot_router.get("/store", response_model=BotStore)
async def get_bot_store(
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotStore:
    store = await db.get(Store, caller.store_id)
    if store is None:
        raise StoreNotFoundException()
    return BotStore(store_id=store.id, name=store.name)


@bot_router.get("/catalogue", response_model=BotCatalogue)
async def get_bot_catalogue(
    request: Request,
    response: Response,
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotCatalogue | Response:
    catalog_revision, stock_revision = await load_revisions(db, caller.store_id)
    etag = f'"c{catalog_revision}-s{stock_revision}"'
    if request.headers.get("If-None-Match") == etag:
        return Response(status_code=304, headers={"ETag": etag})

    body = await load_bot_catalogue(db, caller.store_id)
    response.headers["ETag"] = etag
    return body


@bot_router.get("/customers/{phone}", response_model=BotCustomer)
async def get_bot_customer(
    phone: str,
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotCustomer:
    return await load_customer(db, caller.store_id, phone)


@bot_router.get("/customers/{phone}/orders", response_model=BotOrderList)
async def get_bot_customer_orders(
    phone: str,
    state: str = Query(...),
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotOrderList:
    if state not in ("open", "past"):
        raise ValidationException(
            "Unknown order state", details={"state": state}, code="invalid_status"
        )

    if state == "open":
        orders = await OrderService.open_orders_for(
            db, store_id=caller.store_id, customer_phone=phone
        )
    else:
        orders = await OrderService.recent_completed_for(
            db, store_id=caller.store_id, customer_phone=phone
        )

    totals = await bill_totals(db, orders)
    return BotOrderList(
        orders=[
            to_bot_order(order, totals.get(order.bill_id) if order.bill_id else None)
            for order in orders
        ]
    )


@bot_router.get("/orders/{order_id}", response_model=BotOrder)
async def get_bot_order(
    order_id: uuid.UUID,
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotOrder:
    order = await db.scalar(
        select(Order).where(Order.id == order_id, Order.store_id == caller.store_id)
    )
    if order is None:
        raise OrderNotFoundException()

    totals = await bill_totals(db, [order])
    return to_bot_order(order, totals.get(order.bill_id) if order.bill_id else None)


@bot_router.post("/orders", response_model=BotOrder, status_code=status.HTTP_201_CREATED)
async def place_bot_order(
    payload: BotPlaceOrderRequest,
    background: BackgroundTasks,
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
    sender: PushSender = Depends(get_push_sender),
) -> BotOrder | Response:
    body = payload.model_dump(mode="json")
    claim = await ScopedIdempotency.claim(
        db,
        scope_type="bot_order",
        scope_id=str(caller.store_id),
        http_method="POST",
        route_template="/api/v1/bot/orders",
        idempotency_key=idempotency_key,
        request_hash=canonical_request_hash(path_params={}, body=body),
        user_id=None,
        store_id=caller.store_id,
    )
    if not claim.is_owner:
        return Response(
            content=claim.response_body or "{}",
            media_type="application/json",
            status_code=claim.response_code or status.HTTP_201_CREATED,
        )

    order = await OrderService.place(
        db,
        store_id=caller.store_id,
        request=PlaceOrderRequest(
            customer_phone=payload.customer_phone,
            customer_name=payload.customer_name or "",
            fulfilment=payload.fulfilment,
            delivery_address=payload.delivery_address,
            conversation_id=payload.conversation_id,
            lines=payload.lines,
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
    background.add_task(notify_new_order, order.id, sender)
    return response_body


@bot_router.get("/outbox", response_model=BotOutbox)
async def get_bot_outbox(
    limit: int = Query(default=50, ge=1, le=100),
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotOutbox:
    events = await pending_events(db, caller.store_id, limit)
    return BotOutbox(events=[BotOutboxItem.model_validate(event) for event in events])


@bot_router.post("/outbox/ack", response_model=BotOutboxAckResponse)
async def ack_bot_outbox(
    payload: BotOutboxAck,
    caller: BotCaller = Depends(get_bot_caller),
    db: AsyncSession = Depends(get_db_session),
) -> BotOutboxAckResponse:
    acked = await ack_events(db, caller.store_id, payload.ids)
    await db.commit()
    return BotOutboxAckResponse(acked=acked)
