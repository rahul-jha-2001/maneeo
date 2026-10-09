import uuid

from fastapi import APIRouter, Depends, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.imports.schemas import (
    MobileSnapshotImportRequest,
    MobileSnapshotImportResponse,
)
from src.imports.service import ImportService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key
from src.stores.dependencies import TenantContext, require_permission

imports_router = APIRouter(prefix="/api/v1/imports", tags=["imports"])


@imports_router.post(
    "/mobile-snapshot",
    response_model=MobileSnapshotImportResponse,
    status_code=status.HTTP_200_OK,
)
async def import_mobile_snapshot(
    payload: MobileSnapshotImportRequest,
    db: AsyncSession = Depends(get_db_session),
    tenant: TenantContext = Depends(require_permission("imports.execute")),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
) -> MobileSnapshotImportResponse:
    return await ImportService.import_mobile_snapshot(
        db=db,
        tenant=tenant,
        request=payload,
        idempotency_key=idempotency_key,
    )
