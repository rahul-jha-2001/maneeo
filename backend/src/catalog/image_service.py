import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.image_models import MAX_IMAGES_PER_PRODUCT, ProductImage
from src.catalog.image_processing import process_image
from src.catalog.image_schemas import ProductImageListResponse, ProductImageResponse
from src.catalog.models import Product
from src.shared.errors import ImageLimitReachedException, NotFoundException
from src.stores.dependencies import TenantContext


async def _owned_product(
    db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID, *, lock: bool = False
) -> Product:
    stmt = select(Product).where(
        Product.id == product_id, Product.store_id == tenant.store_id
    )
    if lock:
        stmt = stmt.with_for_update()
    product = await db.scalar(stmt)
    if product is None:
        raise NotFoundException("Product not found")
    return product


class ProductImageService:
    @staticmethod
    async def upload(
        db: AsyncSession, tenant: TenantContext, product_id: uuid.UUID, raw: bytes
    ) -> tuple[ProductImageResponse, bool]:
        processed = process_image(raw)  # validate before taking any lock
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
            select(func.count()).select_from(ProductImage).where(
                ProductImage.product_id == product_id
            )
        )
        if (count or 0) >= MAX_IMAGES_PER_PRODUCT:
            raise ImageLimitReachedException(
                details={"max_images": MAX_IMAGES_PER_PRODUCT}
            )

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
        image = await db.scalar(
            select(ProductImage).where(
                ProductImage.id == image_id, ProductImage.product_id == product_id
            )
        )
        if image is None:
            raise NotFoundException("Image not found")
        data = image.thumbnail if thumb else image.content
        return data, image.content_type, image.content_sha256
