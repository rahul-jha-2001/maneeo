import uuid

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.inventory.schemas import (
    LedgerEntryResponse,
    StockAdjustmentRequest,
    StockAdjustmentResponse,
)
from src.inventory.service import InventoryService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key
from src.stores.dependencies import TenantContext, require_permission

inventory_router = APIRouter(prefix="/api/v1/products", tags=["inventory"])


@inventory_router.post(
    "/{product_id}/stock-adjustments",
    response_model=StockAdjustmentResponse,
)
async def adjust_stock(
    product_id: uuid.UUID,
    request: StockAdjustmentRequest,
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("inventory.adjust")),
    db: AsyncSession = Depends(get_db_session),
) -> StockAdjustmentResponse:
    return await InventoryService.adjust_stock(
        db,
        tenant,
        product_id,
        request,
        idempotency_key=idempotency_key,
    )


@inventory_router.get(
    "/{product_id}/ledger",
    response_model=list[LedgerEntryResponse],
)
async def get_product_ledger(
    product_id: uuid.UUID,
    tenant: TenantContext = Depends(require_permission("inventory.read")),
    db: AsyncSession = Depends(get_db_session),
) -> list[LedgerEntryResponse]:
    return await InventoryService.get_ledger(db, tenant, product_id)
