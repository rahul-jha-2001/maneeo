import uuid
from typing import Any

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.orders import schemas as order_schemas
from src.orders import service as order_service
from src.orders.schemas import OrderListResponse, OrderResponse
from src.shared.database import get_db_session as get_db
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.stores.dependencies import TenantContext, require_permission
from src.stores.dependencies import get_current_tenant as get_tenant_context

orders_router = APIRouter(prefix="/api/v1/orders", tags=["orders"])


@orders_router.get("")
async def list_orders(
    status: list[str] | None = Query(default=None),
    limit: int = Query(default=50, ge=1, le=100),
    cursor: str | None = Query(default=None),
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    _: Any = Depends(require_permission("orders.read")),
) -> OrderListResponse:
    return await order_service.OrderService.list(db, tenant, status or [], limit, cursor)


@orders_router.get("/{order_id}")
async def get_order(
    order_id: uuid.UUID,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    _: Any = Depends(require_permission("orders.read")),
) -> OrderResponse:
    resp = await order_service.OrderService.get(db, tenant, order_id)
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/accept")
async def accept_order(
    order_id: uuid.UUID,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.manage")),
) -> OrderResponse:
    resp = await order_service.OrderService.accept(
        db, tenant, order_id, expected_version, idempotency_key
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/decline")
async def decline_order(
    order_id: uuid.UUID,
    body: order_schemas.RemarkRequest,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.manage")),
) -> OrderResponse:
    resp = await order_service.OrderService.decline(
        db, tenant, order_id, expected_version, idempotency_key, body.remark
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/cancel")
async def cancel_order(
    order_id: uuid.UUID,
    body: order_schemas.RemarkRequest,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.manage")),
) -> OrderResponse:
    resp = await order_service.OrderService.cancel(
        db, tenant, order_id, expected_version, idempotency_key, body.remark
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/pack")
async def pack_order(
    order_id: uuid.UUID,
    body: order_schemas.PackRequest,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.pack")),
) -> OrderResponse:
    resp = await order_service.OrderService.pack(
        db, tenant, order_id, expected_version, idempotency_key, body
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/hand-over")
async def hand_over_order(
    order_id: uuid.UUID,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.manage")),
) -> OrderResponse:
    resp = await order_service.OrderService.hand_over(
        db, tenant, order_id, expected_version, idempotency_key
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/pay")
async def pay_order(
    order_id: uuid.UUID,
    body: order_schemas.PayOrderRequest,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.manage")),
) -> OrderResponse:
    resp = await order_service.OrderService.pay(
        db, tenant, order_id, expected_version, idempotency_key, body
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp


@orders_router.post("/{order_id}/return")
async def return_order(
    order_id: uuid.UUID,
    body: order_schemas.RemarkRequest,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    expected_version: int = Depends(require_if_match),
    _: Any = Depends(require_permission("orders.manage")),
) -> OrderResponse:
    resp = await order_service.OrderService.return_order(
        db, tenant, order_id, expected_version, idempotency_key, body.remark
    )
    response.headers["ETag"] = f'"{resp.version}"'
    return resp
