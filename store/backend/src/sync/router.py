from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.database import get_db_session
from src.stores.dependencies import TenantContext, require_permission
from src.sync.schemas import (
    CatalogSnapshotResponse,
    EmbeddingSnapshotResponse,
    StockSnapshotResponse,
    SyncManifestResponse,
)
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


@sync_router.get("/catalog", response_model=CatalogSnapshotResponse)
async def get_catalog_snapshot(
    tenant: TenantContext = Depends(require_permission("catalog.read")),
) -> CatalogSnapshotResponse:
    """Return the complete catalogue snapshot for the authenticated store.

    The store is resolved strictly from the tenant context; the snapshot is
    read in one repeatable-read transaction so its revision matches its rows.
    """
    return await SyncService().get_catalog_snapshot(tenant.store_id)


@sync_router.get("/stock", response_model=StockSnapshotResponse)
async def get_stock_snapshot(
    tenant: TenantContext = Depends(require_permission("catalog.read")),
) -> StockSnapshotResponse:
    """Return the complete stock snapshot for the authenticated store.

    The store is resolved strictly from the tenant context; the snapshot is
    read in one repeatable-read transaction so its revision matches its rows.
    """
    return await SyncService().get_stock_snapshot(tenant.store_id)


@sync_router.get("/embeddings", response_model=EmbeddingSnapshotResponse)
async def get_embedding_snapshot(
    tenant: TenantContext = Depends(require_permission("catalog.read")),
) -> EmbeddingSnapshotResponse:
    """Return the complete embedding snapshot for the authenticated store.

    The store is resolved strictly from the tenant context; only the tenant
    store's matcher-eligible vectors are returned, read in one repeatable-read
    transaction so the revision matches the rows.
    """
    return await SyncService().get_embedding_snapshot(tenant.store_id)
