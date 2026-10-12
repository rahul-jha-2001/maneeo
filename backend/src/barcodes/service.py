import uuid

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.barcodes.models import StoreBarcodeAssignment
from src.catalog.models import Product, SellingOption
from src.shared.errors import ConflictException, ValidationException
from src.shared.models import utc_now
from src.stores.dependencies import TenantContext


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
