from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.barcodes.schemas import BarcodeResolution
from src.barcodes.service import BarcodeResolutionService
from src.shared.database import get_db_session
from src.stores.dependencies import TenantContext, require_permission

barcodes_router = APIRouter(prefix="/api/v1/barcodes", tags=["barcodes"])


@barcodes_router.get("/resolve", response_model=BarcodeResolution)
async def resolve_barcode(
    code: str,
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> BarcodeResolution:
    return await BarcodeResolutionService.resolve(db=db, tenant=tenant, code=code)
