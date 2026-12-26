import uuid
from typing import Literal

from fastapi import APIRouter, BackgroundTasks, Depends, Query, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.barcodes.service import BarcodeAssignmentService
from src.catalog.schemas import (
    ChangeBarcodeRequest,
    ProductCreateRequest,
    ProductListResponse,
    ProductResponse,
    ProductUpdateRequest,
)
from src.catalog.service import CatalogService
from src.shared.database import async_session_factory, get_db_session
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.stores.dependencies import TenantContext, require_permission
from src.visual.deps import get_embedder
from src.visual.embedder import ImageEmbedder
from src.visual.matcher import index_product

catalog_router = APIRouter(prefix="/api/v1/products", tags=["catalog"])


@catalog_router.post(
    "",
    response_model=ProductResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_product(
    request: ProductCreateRequest,
    response: Response,
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.create_product(
        db, tenant, request, idempotency_key=idempotency_key
    )
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.get("", response_model=ProductListResponse)
async def list_products(
    query: str | None = None,
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    cursor: str | None = None,
    status: Literal["active", "inactive", "negative", "all"] = "active",
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductListResponse:
    eff_offset = int(cursor) if cursor and cursor.isdigit() and int(cursor) >= 0 else offset
    return await CatalogService.list_products(
        db, tenant, query=query, limit=limit, offset=eff_offset, status=status
    )


@catalog_router.get("/by-barcode/{barcode}", response_model=ProductResponse)
async def get_by_barcode(
    barcode: str,
    response: Response,
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.get_by_barcode(db, tenant, barcode)
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.get("/{product_id}", response_model=ProductResponse)
async def get_product(
    product_id: uuid.UUID,
    response: Response,
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.get_product(db, tenant, product_id)
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.patch("/{product_id}", response_model=ProductResponse)
async def update_product(
    product_id: uuid.UUID,
    request: ProductUpdateRequest,
    response: Response,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.update_product(
        db,
        tenant,
        product_id,
        request,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.post("/{product_id}/deactivate", response_model=ProductResponse)
async def deactivate_product(
    product_id: uuid.UUID,
    response: Response,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.deactivate_product(
        db, tenant, product_id, expected_version, idempotency_key
    )
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.post("/{product_id}/restore", response_model=ProductResponse)
async def restore_product(
    product_id: uuid.UUID,
    response: Response,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.restore_product(
        db, tenant, product_id, expected_version, idempotency_key
    )
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.put("/{product_id}/barcode", response_model=ProductResponse)
async def change_barcode(
    product_id: uuid.UUID,
    request: ChangeBarcodeRequest,
    response: Response,
    background: BackgroundTasks,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
    embedder: ImageEmbedder | None = Depends(get_embedder),
) -> ProductResponse:
    product = await CatalogService.change_barcode(
        db,
        tenant,
        product_id,
        request,
        expected_version=expected_version,
        idempotency_key=idempotency_key,
    )
    if embedder is not None and BarcodeAssignmentService.normalize(request.code) is None:
        # The product may now be barcode-less: embed its photos (re-checked inside; never raises).
        background.add_task(
            index_product, async_session_factory, embedder, tenant.store_id, product_id
        )
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.delete("/{product_id}", status_code=status.HTTP_204_NO_CONTENT)
async def permanently_delete_unused_product(
    product_id: uuid.UUID,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    await CatalogService.permanently_delete_unused_product(
        db, tenant, product_id, expected_version, idempotency_key
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)
