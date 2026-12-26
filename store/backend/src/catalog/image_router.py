import uuid
from typing import Literal

from fastapi import APIRouter, BackgroundTasks, Depends, File, Response, UploadFile, status
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.image_processing import MAX_RAW_BYTES
from src.catalog.image_schemas import (
    ProductImageListResponse,
    ProductImageResponse,
    ReorderImagesRequest,
)
from src.catalog.image_service import ProductImageService
from src.shared.database import async_session_factory, get_db_session
from src.shared.errors import InvalidImageException
from src.stores.dependencies import TenantContext, require_permission
from src.visual.deps import get_embedder
from src.visual.embedder import ImageEmbedder
from src.visual.matcher import index_image

image_router = APIRouter(prefix="/api/v1/products/{product_id}/images", tags=["catalog-images"])


@image_router.post("", response_model=ProductImageResponse, status_code=status.HTTP_201_CREATED)
async def upload_image(
    product_id: uuid.UUID,
    response: Response,
    background: BackgroundTasks,
    file: UploadFile = File(...),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
    embedder: ImageEmbedder | None = Depends(get_embedder),
) -> ProductImageResponse:
    raw = await file.read(MAX_RAW_BYTES + 1)
    if len(raw) > MAX_RAW_BYTES:
        raise InvalidImageException("Image is larger than 5 MB")
    image, created = await ProductImageService.upload(db, tenant, product_id, raw)
    if not created:
        response.status_code = status.HTTP_200_OK
    elif embedder is not None:
        # Barcode-less products only (index_image checks); never blocks or fails the upload.
        background.add_task(index_image, async_session_factory, embedder, image.id)
    return image


@image_router.get("", response_model=ProductImageListResponse)
async def list_images(
    product_id: uuid.UUID,
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductImageListResponse:
    return await ProductImageService.list_images(db, tenant, product_id)


@image_router.put("/order", response_model=ProductImageListResponse)
async def reorder_images(
    product_id: uuid.UUID,
    request: ReorderImagesRequest,
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> ProductImageListResponse:
    return await ProductImageService.reorder(db, tenant, product_id, request.image_ids)


@image_router.get("/{image_id}")
async def get_image(
    product_id: uuid.UUID,
    image_id: uuid.UUID,
    size: Literal["thumb", "full"] = "full",
    tenant: TenantContext = Depends(require_permission("catalog.read")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    data, content_type, sha = await ProductImageService.get_bytes(
        db, tenant, product_id, image_id, thumb=size == "thumb"
    )
    return Response(
        content=data,
        media_type=content_type,
        headers={
            "Cache-Control": "private, max-age=3600",
            "ETag": f'"{sha}-{size}"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@image_router.delete("/{image_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_image(
    product_id: uuid.UUID,
    image_id: uuid.UUID,
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    await ProductImageService.delete(db, tenant, product_id, image_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
