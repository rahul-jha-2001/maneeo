from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.database import get_db_session
from src.stores.dependencies import TenantContext, require_permission
from src.sync.schemas import SyncManifestResponse
from src.sync.service import SyncService

sync_router = APIRouter(prefix="/api/v1/sync", tags=["sync"])


@sync_router.get("/manifest", response_model=SyncManifestResponse)
async def get_manifest(
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> SyncManifestResponse:
    """Report the current dataset revisions for the authenticated store.

    The store is resolved strictly from the tenant context; a caller-provided
    store id is never trusted.
    """
    return await SyncService().get_manifest(db, tenant.store_id)
