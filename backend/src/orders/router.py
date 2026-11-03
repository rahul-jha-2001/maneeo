import uuid
from typing import Optional, List

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.database import get_db_session as get_db
from src.stores.dependencies import TenantContext, get_current_tenant as get_tenant_context, require_permission
from src.orders import service as order_service

orders_router = APIRouter(prefix="/api/v1/orders", tags=["orders"])


@orders_router.get("")
async def list_orders(
    status: Optional[List[str]] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=100),
    cursor: Optional[str] = Query(default=None),
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    _=Depends(require_permission("orders.read")),
):
    return await order_service.OrderService.list(db, tenant, status or [], limit, cursor)


@orders_router.get("/{order_id}")
async def get_order(
    order_id: uuid.UUID,
    response: Response,
    tenant: TenantContext = Depends(get_tenant_context),
    db: AsyncSession = Depends(get_db),
    _=Depends(require_permission("orders.read")),
):
    resp = await order_service.OrderService.get(db, tenant, order_id)
    response.headers["ETag"] = f'"{resp.version}"'
    return resp