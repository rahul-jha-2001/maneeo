import logging
import uuid
from typing import Any, cast

from sqlalchemy import Select, case, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.barcodes.catalog_models import SharedBarcodeCatalogEntry, SharedBarcodeCatalogSource
from src.barcodes.models import StoreBarcodeAssignment
from src.barcodes.schemas import (
    BarcodeResolution,
    CatalogSuggestion,
    CatalogSuggestionResolution,
    InactiveOptionResolution,
    InactiveProductResolution,
    StoreAssignmentResolution,
    UnknownResolution,
)
from src.catalog.models import Product, SellingOption
from src.catalog.schemas import ProductResponse
from src.shared.errors import ConflictException, ValidationException
from src.shared.models import utc_now
from src.shared.observability.tracing import traced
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
    def _build_duplicate_conflict(
        product_id: uuid.UUID | str | None,
        selling_option_id: uuid.UUID | str | None = None,
        barcode: str | None = None,
    ) -> ConflictException:
        return ConflictException(
            code="duplicate_barcode",
            message="Barcode is already in use in this store",
            details={
                "product_id": str(product_id) if product_id is not None else None,
                "selling_option_id": (
                    str(selling_option_id) if selling_option_id is not None else None
                ),
                "barcode": barcode,
            },
        )

    @staticmethod
    async def _check_and_raise_conflict_if_exists(
        db: AsyncSession,
        store_id: uuid.UUID,
        norm_code: str,
    ) -> None:
        existing = await db.execute(
            select(
                StoreBarcodeAssignment.product_id,
                StoreBarcodeAssignment.selling_option_id,
            ).where(
                StoreBarcodeAssignment.store_id == store_id,
                StoreBarcodeAssignment.code == norm_code,
                StoreBarcodeAssignment.is_active.is_(True),
            )
        )
        row = existing.first()
        if row is not None:
            raise BarcodeAssignmentService._build_duplicate_conflict(
                product_id=row.product_id,
                selling_option_id=row.selling_option_id,
                barcode=norm_code,
            )

    @staticmethod
    async def _raise_conflict_for_winner(
        db: AsyncSession,
        store_id: uuid.UUID,
        norm_code: str,
    ) -> None:
        existing = await db.execute(
            select(
                StoreBarcodeAssignment.product_id,
                StoreBarcodeAssignment.selling_option_id,
            ).where(
                StoreBarcodeAssignment.store_id == store_id,
                StoreBarcodeAssignment.code == norm_code,
                StoreBarcodeAssignment.is_active.is_(True),
            )
        )
        row = existing.first()
        if row is not None:
            raise BarcodeAssignmentService._build_duplicate_conflict(
                product_id=row.product_id,
                selling_option_id=row.selling_option_id,
                barcode=norm_code,
            )
        existing_prod_id = await db.scalar(
            select(Product.id).where(
                Product.store_id == store_id,
                Product.barcode == norm_code,
            )
        )
        if existing_prod_id is not None:
            raise BarcodeAssignmentService._build_duplicate_conflict(
                product_id=existing_prod_id,
                selling_option_id=None,
                barcode=norm_code,
            )
        raise BarcodeAssignmentService._build_duplicate_conflict(
            product_id=None,
            selling_option_id=None,
            barcode=norm_code,
        )

    @staticmethod
    @traced("BarcodeAssignmentService.set_product_code")
    async def set_product_code(
        db: AsyncSession,
        tenant: TenantContext,
        product: Product,
        code: str | None,
        origin: str = "manual",
        catalog_entry_id: uuid.UUID | None = None,
        deactivation_reason: str | None = None,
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
            # Deactivate existing assignment; the row is kept as history.
            active_assignment.is_active = False
            active_assignment.deactivated_at = utc_now()
            active_assignment.deactivated_by_user_id = tenant.user_id
            active_assignment.deactivation_reason = deactivation_reason or (
                "cleared" if norm_code is None else "changed"
            )
            await db.flush()

        if norm_code is None:
            product.barcode = None
            return

        # 2. Check for duplicate active code in this store
        await BarcodeAssignmentService._check_and_raise_conflict_if_exists(
            db=db,
            store_id=tenant.store_id,
            norm_code=norm_code,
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
        try:
            async with db.begin_nested():
                product.barcode = norm_code
                db.add(new_assignment)
                await db.flush()
        except IntegrityError as err:
            err_str = str(err).lower()
            if (
                "uq_barcode_assignments_store_code" in err_str
                or (
                    "store_barcode_assignments" in err_str
                    and "code" in err_str
                    and "unique" in err_str
                )
                or "ix_products_store_barcode" in err_str
                or ("products" in err_str and "barcode" in err_str and "unique" in err_str)
            ):
                await BarcodeAssignmentService._raise_conflict_for_winner(
                    db=db,
                    store_id=tenant.store_id,
                    norm_code=norm_code,
                )
            raise

        if "barcode_assignments" in product.__dict__:
            product.barcode_assignments.append(new_assignment)

    @staticmethod
    @traced("BarcodeAssignmentService.set_option_code")
    async def set_option_code(
        db: AsyncSession,
        tenant: TenantContext,
        product: Product,
        option: SellingOption,
        code: str | None,
        origin: str = "manual",
        catalog_entry_id: uuid.UUID | None = None,
        deactivation_reason: str | None = None,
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
            # Deactivate existing assignment; the row is kept as history.
            active_assignment.is_active = False
            active_assignment.deactivated_at = utc_now()
            active_assignment.deactivated_by_user_id = tenant.user_id
            active_assignment.deactivation_reason = deactivation_reason or (
                "cleared" if norm_code is None else "changed"
            )
            await db.flush()

        if norm_code is None:
            return

        # 2. Check for duplicate active code in this store
        await BarcodeAssignmentService._check_and_raise_conflict_if_exists(
            db=db,
            store_id=tenant.store_id,
            norm_code=norm_code,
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
        try:
            async with db.begin_nested():
                db.add(new_assignment)
                await db.flush()
        except IntegrityError as err:
            err_str = str(err).lower()
            if "uq_barcode_assignments_store_code" in err_str or (
                "store_barcode_assignments" in err_str and "code" in err_str and "unique" in err_str
            ):
                await BarcodeAssignmentService._raise_conflict_for_winner(
                    db=db,
                    store_id=tenant.store_id,
                    norm_code=norm_code,
                )
            raise

        if "barcode_assignments" in option.__dict__:
            option.barcode_assignments.append(new_assignment)
        if "barcode_assignments" in product.__dict__:
            product.barcode_assignments.append(new_assignment)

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
    def _active_approved_catalog_select(cls) -> Select[SharedBarcodeCatalogEntry]:
        return (
            select(SharedBarcodeCatalogEntry)
            .join(
                SharedBarcodeCatalogSource,
                SharedBarcodeCatalogEntry.source_key == SharedBarcodeCatalogSource.key,
            )
            .where(
                SharedBarcodeCatalogEntry.status == "active",
                SharedBarcodeCatalogSource.permitted_use == "approved",
            )
        )

    @classmethod
    async def get_valid_catalog_entry(
        cls,
        db: AsyncSession,
        catalog_entry_id: uuid.UUID,
        code: str | None,
    ) -> SharedBarcodeCatalogEntry | None:
        try:
            norm_code = BarcodeAssignmentService.normalize(code)
        except ValidationException:
            return None
        if not norm_code:
            return None
        return cast(
            SharedBarcodeCatalogEntry | None,
            await db.scalar(
                cls._active_approved_catalog_select().where(
                    SharedBarcodeCatalogEntry.id == catalog_entry_id,
                    SharedBarcodeCatalogEntry.code == norm_code,
                )
            ),
        )

    @classmethod
    async def _query_catalog(
        cls,
        db: AsyncSession,
        code: str,
    ) -> SharedBarcodeCatalogEntry | None:
        return cast(
            SharedBarcodeCatalogEntry | None,
            await db.scalar(
                cls._active_approved_catalog_select()
                .where(SharedBarcodeCatalogEntry.code == code)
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
            ),
        )

    @classmethod
    @traced("BarcodeResolutionService.resolve")
    async def resolve(
        cls,
        db: AsyncSession,
        tenant: TenantContext,
        code: str,
    ) -> BarcodeResolution:
        from src.catalog.image_service import ProductImageService
        from src.catalog.service import _to_product_response

        async def _summarised(product: Product) -> ProductResponse:
            resp = _to_product_response(product)
            await ProductImageService.attach_summary(db, [resp])
            return resp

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
                # Ownership never lapses with availability, so an inactive owner
                # is reported as such and never falls through to the catalogue.
                if not product.is_active:
                    return InactiveProductResolution(
                        resolution="inactive_product",
                        product=await _summarised(product),
                    )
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
                            product=await _summarised(product),
                            selling_option_id=assignment.selling_option_id,
                        )
                    if target_opt is not None:
                        # Never substitute a different option or the generic code.
                        return InactiveOptionResolution(
                            resolution="inactive_option",
                            product=await _summarised(product),
                            selling_option_id=target_opt.id,
                        )
                else:
                    return StoreAssignmentResolution(
                        resolution="store_assignment",
                        product=await _summarised(product),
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
