import uuid
from typing import TYPE_CHECKING

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import undefer
from starlette.concurrency import run_in_threadpool

from src.catalog.image_models import MAX_IMAGES_PER_PRODUCT, ProductImage
from src.catalog.image_processing import process_image as process_image
from src.catalog.image_schemas import ProductImageListResponse, ProductImageResponse
from src.catalog.models import Product
from src.shared.errors import (
    ImageLimitReachedException,
    NotFoundException,
    ValidationException,
)
from src.stores.dependencies import TenantContext
from src.sync.revisions import flush_sync_changes, mark_sync_changed

if TYPE_CHECKING:
    from src.catalog.schemas import ProductResponse


async def _owned_product(
    db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID, *, lock: bool = False
) -> Product:
    stmt = select(Product).where(Product.id == product_id, Product.store_id == tenant.store_id)
    if lock:
        stmt = stmt.with_for_update()
    product = await db.scalar(stmt)
    if product is None:
        raise NotFoundException("Product not found")
    return product


class ProductImageService:
    @staticmethod
    async def attach_summary(db: AsyncSession, responses: list["ProductResponse"]) -> None:
        """Fill primary_image_id / image_count for a batch of responses in 2 queries.

        Inactive products never serve their bytes, so they advertise no photos.
        """
        for response in responses:
            response.image_count = 0
            response.primary_image_id = None
        ids = [r.id for r in responses if r.is_active]
        if not ids:
            return
        count_rows = (
            await db.execute(
                select(ProductImage.product_id, func.count())
                .where(ProductImage.product_id.in_(ids))
                .group_by(ProductImage.product_id)
            )
        ).all()
        counts = {row[0]: row[1] for row in count_rows}
        primary_rows = (
            await db.execute(
                select(ProductImage.product_id, ProductImage.id).where(
                    ProductImage.product_id.in_(ids), ProductImage.position == 0
                )
            )
        ).all()
        primary = {row[0]: row[1] for row in primary_rows}
        for response in responses:
            if response.is_active:
                response.image_count = counts.get(response.id, 0)
                response.primary_image_id = primary.get(response.id)

    @staticmethod
    async def upload(
        db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID, raw: bytes
    ) -> tuple[ProductImageResponse, bool]:
        # CPU-bound decode/resize: keep it off the event loop; validate before taking any lock.
        processed = await run_in_threadpool(process_image, raw)
        await _owned_product(db, tenant, product_id, lock=True)

        existing = await db.scalar(
            select(ProductImage).where(
                ProductImage.product_id == product_id,
                ProductImage.content_sha256 == processed.sha256,
            )
        )
        if existing is not None:
            return ProductImageResponse.model_validate(existing), False

        count = await db.scalar(
            select(func.count())
            .select_from(ProductImage)
            .where(ProductImage.product_id == product_id)
        )
        if (count or 0) >= MAX_IMAGES_PER_PRODUCT:
            raise ImageLimitReachedException(details={"max_images": MAX_IMAGES_PER_PRODUCT})

        image = ProductImage(
            store_id=tenant.store_id,
            product_id=product_id,
            content=processed.content,
            thumbnail=processed.thumbnail,
            content_type=processed.content_type,
            width=processed.width,
            height=processed.height,
            byte_size=len(processed.content),
            content_sha256=processed.sha256,
            position=count or 0,
            created_by_user_id=tenant.user_id,
        )
        db.add(image)
        mark_sync_changed(db, tenant.store_id, "catalog")
        await flush_sync_changes(db)
        await db.commit()
        await db.refresh(image)
        return ProductImageResponse.model_validate(image), True

    @staticmethod
    async def list_images(
        db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID
    ) -> ProductImageListResponse:
        await _owned_product(db, tenant, product_id)
        rows = (
            await db.scalars(
                select(ProductImage)
                .where(ProductImage.product_id == product_id)
                .order_by(ProductImage.position)
            )
        ).all()
        return ProductImageListResponse(
            items=[ProductImageResponse.model_validate(r) for r in rows]
        )

    @staticmethod
    async def get_bytes(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        image_id: uuid.UUID,
        thumb: bool,
    ) -> tuple[bytes, str, str]:
        product = await _owned_product(db, tenant, product_id)
        if not product.is_active:
            raise NotFoundException("Image not found")
        blob = ProductImage.thumbnail if thumb else ProductImage.content
        row = (
            await db.execute(
                select(blob, ProductImage.content_type, ProductImage.content_sha256).where(
                    ProductImage.id == image_id, ProductImage.product_id == product_id
                )
            )
        ).one_or_none()
        if row is None:
            raise NotFoundException("Image not found")
        data, content_type, sha = row
        return data, content_type, sha

    @staticmethod
    async def reorder(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        image_ids: list[uuid.UUID],
    ) -> ProductImageListResponse:
        await _owned_product(db, tenant, product_id, lock=True)
        rows = (
            await db.scalars(select(ProductImage).where(ProductImage.product_id == product_id))
        ).all()
        by_id = {r.id: r for r in rows}
        if len(image_ids) != len(set(image_ids)) or set(image_ids) != set(by_id):
            raise ValidationException(
                "image_ids must list every photo of this product exactly once",
                code="invalid_image_order",
            )
        for position, image_id in enumerate(image_ids):
            by_id[image_id].position = position
        mark_sync_changed(db, tenant.store_id, "catalog")
        await flush_sync_changes(db)
        await db.commit()
        return await ProductImageService.list_images(db, tenant, product_id)

    @staticmethod
    async def delete(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        image_id: uuid.UUID,
    ) -> None:
        await _owned_product(db, tenant, product_id, lock=True)
        image = await db.scalar(
            select(ProductImage)
            .options(undefer(ProductImage.embedding))
            .where(ProductImage.id == image_id, ProductImage.product_id == product_id)
        )
        if image is None:
            return
        had_vector = image.embedding is not None
        await db.delete(image)
        await db.flush()
        remaining = (
            await db.scalars(
                select(ProductImage)
                .where(ProductImage.product_id == product_id)
                .order_by(ProductImage.position)
            )
        ).all()
        for position, row in enumerate(remaining):
            row.position = position
        mark_sync_changed(db, tenant.store_id, "catalog")
        if had_vector:
            mark_sync_changed(db, tenant.store_id, "embeddings")
        await flush_sync_changes(db)
        await db.commit()
