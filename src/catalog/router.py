import uuid

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.schemas import (
    ProductCreateRequest,
    ProductListResponse,
    ProductResponse,
    ProductUpdateRequest,
)
from src.catalog.service import CatalogService
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key, require_if_match
from src.stores.dependencies import TenantContext, get_current_tenant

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
    tenant: TenantContext = Depends(get_current_tenant),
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
    limit: int = 50,
    tenant: TenantContext = Depends(get_current_tenant),
    db: AsyncSession = Depends(get_db_session),
) -> ProductListResponse:
    return await CatalogService.list_products(db, tenant, query=query, limit=limit)


@catalog_router.get("/by-barcode/{barcode}", response_model=ProductResponse)
async def get_by_barcode(
    barcode: str,
    response: Response,
    tenant: TenantContext = Depends(get_current_tenant),
    db: AsyncSession = Depends(get_db_session),
) -> ProductResponse:
    product = await CatalogService.get_by_barcode(db, tenant, barcode)
    response.headers["ETag"] = f'"{product.version}"'
    return product


@catalog_router.get("/{product_id}", response_model=ProductResponse)
async def get_product(
    product_id: uuid.UUID,
    response: Response,
    tenant: TenantContext = Depends(get_current_tenant),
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
    tenant: TenantContext = Depends(get_current_tenant),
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
