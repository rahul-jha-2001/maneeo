import logging
import uuid
from typing import Any, cast

from sqlalchemy import case, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.barcodes.catalog_models import SharedBarcodeCatalogEntry, SharedBarcodeCatalogSource
from src.barcodes.models import StoreBarcodeAssignment
from src.barcodes.schemas import (
    BarcodeResolution,
    CatalogSuggestion,
    CatalogSuggestionResolution,
    StoreAssignmentResolution,
    UnknownResolution,
)
from src.catalog.models import Product, SellingOption
from src.shared.errors import ConflictException, ValidationException
from src.shared.models import utc_now
from src.stores.dependencies import TenantContext

logger = logging.getLogger(__name__)


class BarcodeAssignmentService:
    @staticmethod
    def normalize(code: str | None) -> str | None:
        if code is None:
            return None
        stripped = code.strip()
        if not stripped:
            return None
        if len(stripped) > 64:
            raise ValidationException(
                "Barcode cannot exceed 64 characters",
                code="invalid_barcode",
            )
        return stripped

    @staticmethod
    async def set_product_code(
        db: AsyncSession,
        tenant: TenantContext,
        product: Product,
        code: str | None,
        origin: str = "manual",
        catalog_entry_id: uuid.UUID | None = None,
    ) -> None:
        norm_code = BarcodeAssignmentService.normalize(code)

        # 1. Look up current active generic assignment for this product
        active_assignment = await db.scalar(
            select(StoreBarcodeAssignment)
            .where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.product_id == product.id,
                StoreBarcodeAssignment.selling_option_id.is_(None),
                StoreBarcodeAssignment.is_active.is_(True),
            )
            .with_for_update()
        )

        if active_assignment is not None:
            if active_assignment.code == norm_code:
                # Unchanged
                product.barcode = norm_code
                return
            # Deactivate existing assignment
            active_assignment.is_active = False
            active_assignment.deactivated_at = utc_now()
            active_assignment.deactivated_by_user_id = tenant.user_id
            await db.flush()

        product.barcode = norm_code
        if norm_code is None:
            return

        # 2. Check for duplicate active code in this store
        existing_code = await db.scalar(
            select(StoreBarcodeAssignment.id).where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.code == norm_code,
                StoreBarcodeAssignment.is_active.is_(True),
            )
        )
        if existing_code is not None:
            raise ConflictException(
                code="duplicate_barcode",
                message="Barcode is already in use by another product or option in this store",
            )

        # 3. Insert new active assignment
        new_assignment = StoreBarcodeAssignment(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            code=norm_code,
            product_id=product.id,
            selling_option_id=None,
            is_active=True,
            origin=origin,
            catalog_entry_id=catalog_entry_id,
            created_by_user_id=tenant.user_id,
            created_at=utc_now(),
        )
        db.add(new_assignment)
        if "barcode_assignments" in product.__dict__:
            product.barcode_assignments.append(new_assignment)
        try:
            await db.flush()
        except IntegrityError as err:
            raise ConflictException(
                code="duplicate_barcode",
                message="Barcode is already in use in this store",
            ) from err

    @staticmethod
    async def set_option_code(
        db: AsyncSession,
        tenant: TenantContext,
        product: Product,
        option: SellingOption,
        code: str | None,
        origin: str = "manual",
        catalog_entry_id: uuid.UUID | None = None,
    ) -> None:
        norm_code = BarcodeAssignmentService.normalize(code)

        # 1. Look up current active assignment for this fixed option
        active_assignment = await db.scalar(
            select(StoreBarcodeAssignment)
            .where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.selling_option_id == option.id,
                StoreBarcodeAssignment.is_active.is_(True),
            )
            .with_for_update()
        )

        if active_assignment is not None:
            if active_assignment.code == norm_code:
                # Unchanged
                return
            # Deactivate existing assignment
            active_assignment.is_active = False
            active_assignment.deactivated_at = utc_now()
            active_assignment.deactivated_by_user_id = tenant.user_id
            await db.flush()

        if norm_code is None:
            return

        # 2. Check for duplicate active code in this store
        existing_code = await db.scalar(
            select(StoreBarcodeAssignment.id).where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.code == norm_code,
                StoreBarcodeAssignment.is_active.is_(True),
            )
        )
        if existing_code is not None:
            raise ConflictException(
                code="duplicate_barcode",
                message="Barcode is already in use by another product or option in this store",
            )

        # 3. Insert new active assignment
        new_assignment = StoreBarcodeAssignment(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            code=norm_code,
            product_id=product.id,
            selling_option_id=option.id,
            is_active=True,
            origin=origin,
            catalog_entry_id=catalog_entry_id,
            created_by_user_id=tenant.user_id,
            created_at=utc_now(),
        )
        db.add(new_assignment)
        if "barcode_assignments" in option.__dict__:
            option.barcode_assignments.append(new_assignment)
        if "barcode_assignments" in product.__dict__:
            product.barcode_assignments.append(new_assignment)
        try:
            await db.flush()
        except IntegrityError as err:
            raise ConflictException(
                code="duplicate_barcode",
                message="Barcode is already in use in this store",
            ) from err

    @staticmethod
    async def deactivate_for_option(
        db: AsyncSession,
        tenant: TenantContext,
        option_id: uuid.UUID,
    ) -> None:
        active_assignment = await db.scalar(
            select(StoreBarcodeAssignment)
            .where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.selling_option_id == option_id,
                StoreBarcodeAssignment.is_active.is_(True),
            )
            .with_for_update()
        )
        if active_assignment is not None:
            active_assignment.is_active = False
            active_assignment.deactivated_at = utc_now()
            active_assignment.deactivated_by_user_id = tenant.user_id
            await db.flush()


class BarcodeResolutionService:
    @classmethod
    async def _query_catalog(
        cls,
        db: AsyncSession,
        code: str,
    ) -> SharedBarcodeCatalogEntry | None:
        return await db.scalar(
            select(SharedBarcodeCatalogEntry)
            .join(
                SharedBarcodeCatalogSource,
                SharedBarcodeCatalogEntry.source_key == SharedBarcodeCatalogSource.key,
            )
            .where(
                SharedBarcodeCatalogEntry.code == code,
                SharedBarcodeCatalogEntry.status == "active",
                SharedBarcodeCatalogSource.permitted_use == "approved",
            )
            .order_by(
                case(
                    (SharedBarcodeCatalogEntry.confidence == "high", 1),
                    (SharedBarcodeCatalogEntry.confidence == "medium", 2),
                    (SharedBarcodeCatalogEntry.confidence == "low", 3),
                    else_=4,
                ),
                SharedBarcodeCatalogEntry.last_verified_at.desc().nulls_last(),
            )
            .limit(1)
        )

    @classmethod
    async def resolve(
        cls,
        db: AsyncSession,
        tenant: TenantContext,
        code: str,
    ) -> BarcodeResolution:
        from src.catalog.service import _to_product_response

        # 1. Normalize. An empty code is unknown.
        try:
            norm_code = BarcodeAssignmentService.normalize(code)
        except ValidationException:
            return UnknownResolution()
        if not norm_code:
            return UnknownResolution()

        # 2. Load active assignment for (tenant.store_id, norm_code)
        assignment = await db.scalar(
            select(StoreBarcodeAssignment).where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.code == norm_code,
                StoreBarcodeAssignment.is_active.is_(True),
            )
        )

        if assignment is not None:
            product = await db.scalar(
                select(Product)
                .options(selectinload(Product.selling_options))
                .where(
                    Product.id == assignment.product_id,
                    Product.store_id == tenant.store_id,
                )
            )
            if product is not None:
                if assignment.selling_option_id is not None:
                    target_opt = next(
                        (
                            opt
                            for opt in product.selling_options
                            if opt.id == assignment.selling_option_id
                        ),
                        None,
                    )
                    if target_opt is not None and target_opt.is_active:
                        return StoreAssignmentResolution(
                            resolution="store_assignment",
                            product=_to_product_response(product),
                            selling_option_id=assignment.selling_option_id,
                        )
                    # A stale pack assignment is ignored;
                    # never substitute a different generic barcode
                else:
                    return StoreAssignmentResolution(
                        resolution="store_assignment",
                        product=_to_product_response(product),
                        selling_option_id=None,
                    )

        # 3. Check shared catalog in nested savepoint
        suggestion_entry = None
        try:
            async with db.begin_nested():
                suggestion_entry = await cls._query_catalog(db, norm_code)
        except Exception:
            logger.warning(
                "Isolated catalog query failure for code %s",
                norm_code,
                exc_info=True,
            )
            suggestion_entry = None

        if suggestion_entry is not None:
            return CatalogSuggestionResolution(
                resolution="catalog_suggestion",
                suggestion=CatalogSuggestion(
                    catalog_entry_id=suggestion_entry.id,
                    code=suggestion_entry.code,
                    suggested_name=suggestion_entry.suggested_name,
                    brand=suggestion_entry.brand,
                    suggested_category=suggestion_entry.suggested_category,
                    net_content_value=suggestion_entry.net_content_value,
                    net_content_unit=cast(Any, suggestion_entry.net_content_unit),
                    source=suggestion_entry.source_key,
                    confidence=cast(Any, suggestion_entry.confidence),
                    last_verified_at=suggestion_entry.last_verified_at,
                ),
            )

        # 4. Unknown
        return UnknownResolution()
