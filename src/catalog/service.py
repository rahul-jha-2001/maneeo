import uuid

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.catalog.models import Product, SellingOption
from src.catalog.schemas import (
    ProductCreateRequest,
    ProductListResponse,
    ProductResponse,
    ProductUpdateRequest,
    SellingOptionResponse,
)
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import (
    ConflictException,
    NotFoundException,
    ValidationException,
    VersionConflictException,
)
from src.stores.dependencies import TenantContext


def _to_product_response(product: Product) -> ProductResponse:
    return ProductResponse(
        id=product.id,
        store_id=product.store_id,
        name=product.name,
        barcode=product.barcode,
        image_key=product.image_key,
        category=product.category,
        cost_price_paise=product.cost_price_paise,
        default_selling_price_paise=product.default_selling_price_paise,
        base_unit=product.base_unit,
        stock_base_quantity=product.stock_base_quantity,
        low_stock_threshold=product.low_stock_threshold,
        version=product.version,
        selling_options=[
            SellingOptionResponse(
                id=opt.id,
                label=opt.label,
                base_units_per_input_unit=opt.base_units_per_input_unit,
                price_paise=opt.price_paise,
                priced_base_quantity=opt.priced_base_quantity,
                sort_order=opt.sort_order,
                version=opt.version,
            )
            for opt in product.selling_options
        ],
        created_at=product.created_at,
        updated_at=product.updated_at,
    )


class CatalogService:
    @staticmethod
    async def create_product(
        db: AsyncSession,
        tenant: TenantContext,
        request: ProductCreateRequest,
        idempotency_key: uuid.UUID | None = None,
    ) -> ProductResponse:
        cleaned_barcode = (
            request.barcode.strip() if request.barcode and request.barcode.strip() else None
        )

        if cleaned_barcode:
            existing = await db.scalar(
                select(Product).where(
                    Product.store_id == tenant.store_id,
                    Product.barcode == cleaned_barcode,
                )
            )
            if existing:
                raise ConflictException(
                    code="duplicate_barcode",
                    message=f"Barcode '{cleaned_barcode}' already exists in this store",
                )

        product = Product(
            store_id=tenant.store_id,
            name=request.name.strip(),
            barcode=cleaned_barcode,
            image_key=request.image_key,
            category=request.category,
            cost_price_paise=request.cost_price_paise,
            default_selling_price_paise=request.default_selling_price_paise,
            base_unit=request.base_unit,
            stock_base_quantity=request.opening_stock_base_quantity,
            low_stock_threshold=request.low_stock_threshold,
        )
        db.add(product)
        await db.flush()

        for idx, opt in enumerate(request.selling_options):
            selling_opt = SellingOption(
                id=opt.id or uuid.uuid4(),
                store_id=tenant.store_id,
                product_id=product.id,
                label=opt.label.strip(),
                base_units_per_input_unit=opt.base_units_per_input_unit,
                price_paise=opt.price_paise,
                priced_base_quantity=opt.priced_base_quantity,
                sort_order=opt.sort_order if opt.sort_order else idx,
            )
            db.add(selling_opt)

        if request.opening_stock_base_quantity > 0:
            ledger_entry = InventoryLedgerEntry(
                store_id=tenant.store_id,
                product_id=product.id,
                delta_base_quantity=request.opening_stock_base_quantity,
                type="opening",
                reason="Initial opening stock",
                actor_user_id=tenant.user_id,
                idempotency_key=idempotency_key,
            )
            db.add(ledger_entry)

        await db.commit()

        # Reload with options
        loaded = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product.id)
        )
        assert loaded is not None
        return _to_product_response(loaded)

    @staticmethod
    async def get_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
    ) -> ProductResponse:
        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
        )
        if not product:
            raise NotFoundException("Product not found")
        return _to_product_response(product)

    @staticmethod
    async def get_by_barcode(
        db: AsyncSession,
        tenant: TenantContext,
        barcode: str,
    ) -> ProductResponse:
        cleaned = barcode.strip()
        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.barcode == cleaned, Product.store_id == tenant.store_id)
        )
        if not product:
            raise NotFoundException("Product not found")
        return _to_product_response(product)

    @staticmethod
    async def list_products(
        db: AsyncSession,
        tenant: TenantContext,
        query: str | None = None,
        limit: int = 50,
    ) -> ProductListResponse:
        stmt = (
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.store_id == tenant.store_id)
        )
        if query and query.strip():
            term = f"%{query.strip()}%"
            stmt = stmt.where(or_(Product.name.ilike(term), Product.barcode == query.strip()))

        stmt = stmt.order_by(Product.created_at.desc(), Product.id.desc()).limit(limit)
        items = (await db.scalars(stmt)).all()
        return ProductListResponse(
            items=[_to_product_response(p) for p in items],
            next_cursor=None,
        )

    @staticmethod
    async def update_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        request: ProductUpdateRequest,
        if_match: str | None = None,
    ) -> ProductResponse:
        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if not product:
            raise NotFoundException("Product not found")

        # Optimistic locking
        if if_match is not None:
            clean_etag = if_match.strip().strip('"')
            try:
                expected_version = int(clean_etag)
                if product.version != expected_version:
                    raise VersionConflictException(
                        message="Version conflict. Product has been modified by another request.",
                        details={"current_version": product.version},
                    )
            except ValueError:
                raise ValidationException(
                    "Invalid If-Match header value. Must be integer version."
                ) from None

        # Base unit immutability check
        if request.base_unit and request.base_unit != product.base_unit:
            has_ledger = await db.scalar(
                select(InventoryLedgerEntry.id)
                .where(InventoryLedgerEntry.product_id == product.id)
                .limit(1)
            )
            if has_ledger is not None:
                raise ValidationException(
                    "Cannot change product base unit after stock ledger entries exist"
                )
            product.base_unit = request.base_unit

        # Barcode uniqueness
        if request.barcode is not None:
            cleaned_barcode = request.barcode.strip() if request.barcode.strip() else None
            if cleaned_barcode and cleaned_barcode != product.barcode:
                dup = await db.scalar(
                    select(Product.id).where(
                        Product.store_id == tenant.store_id,
                        Product.barcode == cleaned_barcode,
                        Product.id != product.id,
                    )
                )
                if dup:
                    raise ConflictException(
                        code="duplicate_barcode",
                        message=f"Barcode '{cleaned_barcode}' already exists in this store",
                    )
            product.barcode = cleaned_barcode

        if request.name is not None:
            product.name = request.name.strip()
        if request.image_key is not None:
            product.image_key = request.image_key
        if request.category is not None:
            product.category = request.category
        if request.cost_price_paise is not None:
            product.cost_price_paise = request.cost_price_paise
        if request.default_selling_price_paise is not None:
            product.default_selling_price_paise = request.default_selling_price_paise
        if request.low_stock_threshold is not None:
            product.low_stock_threshold = request.low_stock_threshold

        if request.selling_options is not None:
            if len(request.selling_options) == 0:
                raise ValidationException("Product must have at least one selling option")
            # Replace selling options
            product.selling_options.clear()
            await db.flush()
            for idx, opt in enumerate(request.selling_options):
                selling_opt = SellingOption(
                    id=opt.id or uuid.uuid4(),
                    store_id=tenant.store_id,
                    product_id=product.id,
                    label=opt.label.strip(),
                    base_units_per_input_unit=opt.base_units_per_input_unit,
                    price_paise=opt.price_paise,
                    priced_base_quantity=opt.priced_base_quantity,
                    sort_order=opt.sort_order if opt.sort_order else idx,
                )
                product.selling_options.append(selling_opt)

        product.version += 1
        await db.commit()
        await db.refresh(product)
        return _to_product_response(product)
