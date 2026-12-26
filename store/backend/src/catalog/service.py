import uuid
from typing import Any, cast

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.barcodes.models import StoreBarcodeAssignment
from src.barcodes.service import BarcodeAssignmentService, BarcodeResolutionService
from src.billing.models import Bill, BillLine
from src.catalog.image_service import ProductImageService
from src.catalog.models import Product, SellingOption
from src.catalog.schemas import (
    ChangeBarcodeRequest,
    ProductCreateRequest,
    ProductListResponse,
    ProductResponse,
    ProductUpdateRequest,
    SellingOptionInput,
    SellingOptionKind,
    SellingOptionResponse,
    derive_option_kind,
    validate_option_rules,
)
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import (
    BaseUnitLockedException,
    NotFoundException,
    ProductNotDeletableException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.sync.revisions import flush_sync_changes, mark_sync_changed
from src.visual.matcher import is_barcodeless


def _active_barcodes(product: Product) -> tuple[str | None, dict[uuid.UUID, str]]:
    """Current product- and fixed-option-level codes from active assignments.

    Shared by the product API and the sync catalogue snapshot so both interpret
    "the current barcode" identically. Falls back to the legacy ``product.barcode``
    column only when the assignment relationship has not been loaded.
    """
    barcode_assignments = getattr(product, "barcode_assignments", None)
    if barcode_assignments is None:
        return product.barcode, {}
    active_generic = next(
        (a for a in barcode_assignments if a.is_active and a.selling_option_id is None),
        None,
    )
    option_codes: dict[uuid.UUID, str] = {}
    for assignment in barcode_assignments:
        if assignment.is_active and assignment.selling_option_id is not None:
            option_codes[assignment.selling_option_id] = assignment.code
    return (active_generic.code if active_generic else None), option_codes


def _to_product_response(product: Product) -> ProductResponse:
    effective_barcode, active_option_codes = _active_barcodes(product)
    return ProductResponse(
        id=product.id,
        store_id=product.store_id,
        name=product.name,
        barcode=effective_barcode,
        image_key=product.image_key,
        category=product.category,
        hsn_code=product.hsn_code,
        cost_price_paise=product.cost_price_paise,
        cost_basis_base_quantity=product.cost_basis_base_quantity,
        default_selling_price_paise=product.default_selling_price_paise,
        base_unit=product.base_unit,
        stock_base_quantity=product.stock_base_quantity,
        low_stock_threshold=product.low_stock_threshold,
        version=product.version,
        is_active=product.is_active,
        deactivated_at=product.deactivated_at,
        selling_options=[
            SellingOptionResponse(
                id=opt.id,
                label=opt.label,
                base_units_per_input_unit=opt.base_units_per_input_unit,
                price_paise=opt.price_paise,
                priced_base_quantity=opt.priced_base_quantity,
                sort_order=opt.sort_order,
                version=opt.version,
                kind=cast(SellingOptionKind, opt.kind),
                is_active=opt.is_active,
                barcode=active_option_codes.get(opt.id),
            )
            for opt in sorted(product.selling_options, key=lambda o: (o.sort_order, str(o.id)))
        ],
        created_at=product.created_at,
        updated_at=product.updated_at,
    )


async def _recognition_eligible(db: AsyncSession, store_id: uuid.UUID, product: Product) -> bool:
    """Whether activity and barcode state allow the product to serve embeddings.

    A product is eligible for recognition when it is active and has no active
    product- or pack-level barcode assignment. The presence of a stored vector
    is deliberately ignored: writing vectors advances the embedding revision
    separately, and clearing a barcode must bump the revision even before the
    background embedding job has stored a vector.
    """
    if not product.is_active:
        return False
    return await is_barcodeless(db, store_id, product.id)


class CatalogService:
    @staticmethod
    @traced("CatalogService.create_product")
    async def create_product(
        db: AsyncSession,
        tenant: TenantContext,
        request: ProductCreateRequest,
        idempotency_key: uuid.UUID,
    ) -> ProductResponse:
        request_hash = canonical_request_hash(
            path_params={},
            body=request.model_dump(mode="json"),
        )
        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/products",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            replay = ProductResponse.model_validate_json(claim.response_body)
            await ProductImageService.attach_summary(db, [replay])
            return replay

        # Resolve option kinds in deterministic order
        indexed_options = list(enumerate(request.selling_options))
        sorted_options = sorted(
            indexed_options,
            key=lambda x: (x[1].sort_order if x[1].sort_order is not None else x[0], x[0]),
        )
        resolved_kinds: dict[int, str] = {}
        for rank, (orig_idx, opt) in enumerate(sorted_options):
            resolved_kinds[orig_idx] = opt.kind or derive_option_kind(request.base_unit, rank == 0)

        class _OptKindProxy:
            def __init__(self, opt: Any, kind: str) -> None:
                self.kind = kind
                self.base_units_per_input_unit = opt.base_units_per_input_unit
                self.priced_base_quantity = opt.priced_base_quantity
                self.barcode = opt.barcode

        validate_option_rules(
            request.base_unit,
            [
                _OptKindProxy(opt, resolved_kinds[idx])
                for idx, opt in enumerate(request.selling_options)
            ],
        )

        product = Product(
            store_id=tenant.store_id,
            name=request.name.strip(),
            barcode=None,
            image_key=request.image_key,
            category=request.category,
            hsn_code=request.hsn_code,
            cost_price_paise=request.cost_price_paise,
            cost_basis_base_quantity=request.cost_basis_base_quantity,
            default_selling_price_paise=request.default_selling_price_paise,
            base_unit=request.base_unit,
            stock_base_quantity=request.opening_stock_base_quantity,
            low_stock_threshold=request.low_stock_threshold,
        )
        db.add(product)
        await db.flush()

        origin = "manual"
        catalog_entry_id = None
        if request.catalog_entry_id:
            valid_entry = await BarcodeResolutionService.get_valid_catalog_entry(
                db=db,
                catalog_entry_id=request.catalog_entry_id,
                code=request.barcode,
            )
            if valid_entry is not None:
                origin = "catalog_import"
                catalog_entry_id = valid_entry.id

        await BarcodeAssignmentService.set_product_code(
            db=db,
            tenant=tenant,
            product=product,
            code=request.barcode,
            origin=origin,
            catalog_entry_id=catalog_entry_id,
        )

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
                kind=resolved_kinds[idx],
                is_active=True,
            )
            db.add(selling_opt)
            if opt.barcode:
                await BarcodeAssignmentService.set_option_code(
                    db=db,
                    tenant=tenant,
                    product=product,
                    option=selling_opt,
                    code=opt.barcode,
                )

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

        await db.flush()

        # Reload with options
        loaded = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product.id)
        )
        assert loaded is not None
        resp = _to_product_response(loaded)
        await ProductImageService.attach_summary(db, [resp])

        mark_sync_changed(db, tenant.store_id, "catalog", "stock")

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=201,
            response_body=resp.model_dump_json(),
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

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
        resp = _to_product_response(product)
        await ProductImageService.attach_summary(db, [resp])
        return resp

    @staticmethod
    async def get_by_barcode(
        db: AsyncSession,
        tenant: TenantContext,
        barcode: str,
    ) -> ProductResponse:
        cleaned = barcode.strip()
        assignment = await db.scalar(
            select(StoreBarcodeAssignment).where(
                StoreBarcodeAssignment.store_id == tenant.store_id,
                StoreBarcodeAssignment.code == cleaned,
                StoreBarcodeAssignment.is_active.is_(True),
                StoreBarcodeAssignment.selling_option_id.is_(None),
            )
        )
        if not assignment:
            raise NotFoundException("Product with specified barcode not found")
        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == assignment.product_id, Product.store_id == tenant.store_id)
        )
        if not product:
            raise NotFoundException("Product with specified barcode not found")
        resp = _to_product_response(product)
        await ProductImageService.attach_summary(db, [resp])
        return resp

    @staticmethod
    async def list_products(
        db: AsyncSession,
        tenant: TenantContext,
        query: str | None = None,
        limit: int = 50,
        offset: int = 0,
        status: str = "active",
    ) -> ProductListResponse:
        stmt = (
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.store_id == tenant.store_id)
        )
        if status == "active":
            stmt = stmt.where(Product.is_active.is_(True))
        elif status == "inactive":
            stmt = stmt.where(Product.is_active.is_(False))
        elif status == "negative":
            stmt = stmt.where(Product.is_active.is_(True), Product.stock_base_quantity < 0)
        if query and query.strip():
            term = f"%{query.strip()}%"
            stmt = stmt.where(or_(Product.name.ilike(term), Product.barcode == query.strip()))

        if status == "negative":
            stmt = stmt.order_by(
                Product.stock_base_quantity.asc(), Product.created_at.desc(), Product.id.desc()
            )
        else:
            stmt = stmt.order_by(Product.created_at.desc(), Product.id.desc())
        stmt = stmt.offset(offset).limit(limit)
        items = (await db.scalars(stmt)).all()
        next_cursor = str(offset + len(items)) if len(items) == limit else None
        responses = [_to_product_response(p) for p in items]
        await ProductImageService.attach_summary(db, responses)
        return ProductListResponse(
            items=responses,
            next_cursor=next_cursor,
        )

    @staticmethod
    @traced("CatalogService.update_product")
    async def update_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        request: ProductUpdateRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> ProductResponse:
        request_hash = canonical_request_hash(
            path_params={"product_id": product_id},
            body=request.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="PATCH",
            route_template="/api/v1/products/{id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            replay = ProductResponse.model_validate_json(claim.response_body)
            await ProductImageService.attach_summary(db, [replay])
            return replay

        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if not product:
            raise NotFoundException("Product not found")

        # Mandatory optimistic locking check
        if product.version != expected_version:
            raise VersionConflictException(
                message="Version conflict. Product has been modified by another request.",
                details={"current_version": product.version},
            )

        eligible_before = await _recognition_eligible(db, tenant.store_id, product)

        # Base unit immutability check
        if request.base_unit and request.base_unit != product.base_unit:
            has_ledger = await db.scalar(
                select(InventoryLedgerEntry.id).where(
                    InventoryLedgerEntry.product_id == product.id,
                    InventoryLedgerEntry.store_id == tenant.store_id,
                )
            )
            if has_ledger:
                raise BaseUnitLockedException(
                    "Cannot change base unit for a product that already has ledger entries",
                    details={"reason": "stock_history"},
                )
            open_draft_line = await db.scalar(
                select(BillLine.id)
                .join(Bill, Bill.id == BillLine.bill_id)
                .where(
                    BillLine.product_id == product.id,
                    BillLine.store_id == tenant.store_id,
                    Bill.status == "draft",
                )
            )
            if open_draft_line:
                raise BaseUnitLockedException(
                    "Remove this product from open bills before changing how stock is counted",
                    details={"reason": "open_draft"},
                )
            product.base_unit = request.base_unit

        if "barcode" in request.model_fields_set:
            await CatalogService._refuse_silent_barcode_change(
                db, tenant, product.id, None, request.barcode
            )
            await BarcodeAssignmentService.set_product_code(
                db=db,
                tenant=tenant,
                product=product,
                code=request.barcode,
                origin="manual",
            )

        if request.name is not None:
            product.name = request.name.strip()
        if "category" in request.model_fields_set:
            product.category = (
                request.category.strip()
                if request.category is not None and request.category.strip()
                else None
            )
        if "hsn_code" in request.model_fields_set:
            product.hsn_code = request.hsn_code
        if request.cost_price_paise is not None:
            product.cost_price_paise = request.cost_price_paise
        if "cost_basis_base_quantity" in request.model_fields_set:
            product.cost_basis_base_quantity = request.cost_basis_base_quantity
        if request.default_selling_price_paise is not None:
            product.default_selling_price_paise = request.default_selling_price_paise
        if "low_stock_threshold" in request.model_fields_set:
            product.low_stock_threshold = request.low_stock_threshold
        if "image_key" in request.model_fields_set:
            product.image_key = (
                request.image_key.strip()
                if request.image_key is not None and request.image_key.strip()
                else None
            )

        if request.selling_options is not None:
            await CatalogService._apply_option_update(
                db, tenant, product, request.selling_options, request.base_unit
            )

        product.version += 1
        await db.flush()

        mark_sync_changed(db, tenant.store_id, "catalog")
        if await _recognition_eligible(db, tenant.store_id, product) != eligible_before:
            mark_sync_changed(db, tenant.store_id, "embeddings")

        loaded = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product.id)
        )
        assert loaded is not None
        resp = _to_product_response(loaded)
        await ProductImageService.attach_summary(db, [resp])

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def _current_code(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        option_id: uuid.UUID | None,
    ) -> str | None:
        stmt = select(StoreBarcodeAssignment.code).where(
            StoreBarcodeAssignment.store_id == tenant.store_id,
            StoreBarcodeAssignment.product_id == product_id,
            StoreBarcodeAssignment.is_active.is_(True),
        )
        if option_id is None:
            stmt = stmt.where(StoreBarcodeAssignment.selling_option_id.is_(None))
        else:
            stmt = stmt.where(StoreBarcodeAssignment.selling_option_id == option_id)
        return cast(str | None, await db.scalar(stmt))

    @staticmethod
    async def _refuse_silent_barcode_change(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        option_id: uuid.UUID | None,
        requested: str | None,
    ) -> None:
        """An ordinary edit may add a first barcode or resend the saved one.

        Replacing or clearing a saved barcode is a deliberate action with its
        own confirmation, version check and history (`change_barcode`).
        """
        current = await CatalogService._current_code(db, tenant, product_id, option_id)
        if current is None:
            return
        if BarcodeAssignmentService.normalize(requested) != current:
            raise ValidationException(
                code="barcode_change_not_allowed",
                message="Use Change barcode to replace or clear a saved barcode",
            )

    @staticmethod
    @traced("CatalogService.change_barcode")
    async def change_barcode(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        request: ChangeBarcodeRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> ProductResponse:
        request_hash = canonical_request_hash(
            path_params={"product_id": product_id},
            body=request.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="PUT",
            route_template="/api/v1/products/{id}/barcode",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            replay = ProductResponse.model_validate_json(claim.response_body)
            await ProductImageService.attach_summary(db, [replay])
            return replay

        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if product is None:
            raise NotFoundException("Product not found")
        if product.version != expected_version:
            raise VersionConflictException(
                message="Version conflict. Product has been modified by another request.",
                details={"current_version": product.version},
            )

        option: SellingOption | None = None
        if request.selling_option_id is not None:
            option = next(
                (o for o in product.selling_options if o.id == request.selling_option_id),
                None,
            )
            if option is None or option.kind != "fixed":
                raise ValidationException(
                    code="invalid_selling_option",
                    message="Only a fixed pack of this product can have its own barcode",
                )

        wanted = BarcodeAssignmentService.normalize(request.code)
        current = await CatalogService._current_code(
            db, tenant, product.id, option.id if option else None
        )
        eligible_before = await _recognition_eligible(db, tenant.store_id, product)
        if wanted != current:
            if option is None:
                await BarcodeAssignmentService.set_product_code(
                    db=db, tenant=tenant, product=product, code=wanted, origin="manual"
                )
            else:
                await BarcodeAssignmentService.set_option_code(
                    db=db,
                    tenant=tenant,
                    product=product,
                    option=option,
                    code=wanted,
                    origin="manual",
                )
                option.version += 1
            product.version += 1
        await db.flush()
        if wanted != current:
            mark_sync_changed(db, tenant.store_id, "catalog")
            if await _recognition_eligible(db, tenant.store_id, product) != eligible_before:
                mark_sync_changed(db, tenant.store_id, "embeddings")

        loaded = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product.id)
        )
        assert loaded is not None
        resp = _to_product_response(loaded)
        await ProductImageService.attach_summary(db, [resp])
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    async def _apply_option_update(
        db: AsyncSession,
        tenant: TenantContext,
        product: Product,
        submitted: list[SellingOptionInput],
        requested_base_unit: str | None,
    ) -> None:
        """Apply the complete, explicit option list for a product.

        Every existing option must be present and say whether it is active.
        Options are never removed here; they are only switched off. Ownership of
        barcodes is untouched by activation changes.
        """
        existing_by_id = {opt.id: opt for opt in product.selling_options}
        submitted_ids = {opt.id for opt in submitted if opt.id is not None}

        if set(existing_by_id) - submitted_ids:
            raise ValidationException(
                code="selling_options_incomplete",
                message="Submit every existing selling option; turn one off instead of omitting it",
            )
        for opt_input in submitted:
            if opt_input.id in existing_by_id:
                if opt_input.is_active is None:
                    raise ValidationException(
                        code="selling_option_state_required",
                        message="Each existing selling option must say whether it is active",
                    )
            elif opt_input.is_active is False:
                raise ValidationException(
                    code="invalid_selling_option",
                    message="A new selling option must be active",
                )

        target_base_unit = requested_base_unit if requested_base_unit else product.base_unit
        sorted_options = sorted(
            enumerate(submitted),
            key=lambda x: (x[1].sort_order if x[1].sort_order is not None else x[0], x[0]),
        )
        resolved_kinds: dict[int, str] = {}
        for rank, (orig_idx, opt) in enumerate(sorted_options):
            existing = existing_by_id.get(opt.id) if opt.id is not None else None
            resolved_kinds[orig_idx] = (
                opt.kind
                or (existing.kind if existing is not None else None)
                or derive_option_kind(target_base_unit, rank == 0)
            )

        class _OptKindProxy:
            def __init__(self, opt: Any, kind: str) -> None:
                self.kind = kind
                self.base_units_per_input_unit = opt.base_units_per_input_unit
                self.priced_base_quantity = opt.priced_base_quantity
                self.barcode = opt.barcode

        validate_option_rules(
            target_base_unit,
            [_OptKindProxy(opt, resolved_kinds[idx]) for idx, opt in enumerate(submitted)],
        )

        for idx, opt_input in enumerate(submitted):
            sort_order = opt_input.sort_order if opt_input.sort_order is not None else idx
            row = existing_by_id.get(opt_input.id) if opt_input.id is not None else None
            if row is not None:
                row.label = opt_input.label.strip()
                row.base_units_per_input_unit = opt_input.base_units_per_input_unit
                row.price_paise = opt_input.price_paise
                row.priced_base_quantity = opt_input.priced_base_quantity
                row.sort_order = sort_order
                row.kind = resolved_kinds[idx]
                assert opt_input.is_active is not None
                row.is_active = opt_input.is_active
                row.version += 1
                if "barcode" in opt_input.model_fields_set:
                    await CatalogService._refuse_silent_barcode_change(
                        db, tenant, product.id, row.id, opt_input.barcode
                    )
                    await BarcodeAssignmentService.set_option_code(
                        db=db, tenant=tenant, product=product, option=row, code=opt_input.barcode
                    )
                continue

            if opt_input.id is not None:
                other_opt = await db.scalar(
                    select(SellingOption).where(
                        SellingOption.id == opt_input.id,
                        SellingOption.store_id == tenant.store_id,
                    )
                )
                if other_opt is not None and other_opt.product_id != product.id:
                    raise ValidationException("Selling option belongs to another product")
            new_opt = SellingOption(
                id=opt_input.id or uuid.uuid4(),
                store_id=tenant.store_id,
                product_id=product.id,
                label=opt_input.label.strip(),
                base_units_per_input_unit=opt_input.base_units_per_input_unit,
                price_paise=opt_input.price_paise,
                priced_base_quantity=opt_input.priced_base_quantity,
                sort_order=sort_order,
                kind=resolved_kinds[idx],
                is_active=True,
            )
            product.selling_options.append(new_opt)
            if opt_input.barcode:
                await BarcodeAssignmentService.set_option_code(
                    db=db, tenant=tenant, product=product, option=new_opt, code=opt_input.barcode
                )

        if not any(opt.is_active for opt in product.selling_options):
            raise ValidationException(
                code="invalid_selling_option",
                message="Product must have at least one active selling option",
            )

    @staticmethod
    async def _set_lifecycle(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        *,
        activate: bool,
    ) -> ProductResponse:
        action = "restore" if activate else "deactivate"
        request_hash = canonical_request_hash(
            path_params={"product_id": product_id},
            body={},
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template=f"/api/v1/products/{{id}}/{action}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            replay = ProductResponse.model_validate_json(claim.response_body)
            await ProductImageService.attach_summary(db, [replay])
            return replay

        product = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if product is None:
            raise NotFoundException("Product not found")
        if product.version != expected_version:
            raise VersionConflictException(
                message="Version conflict. Product has been modified by another request.",
                details={"current_version": product.version},
            )

        eligible_before = await _recognition_eligible(db, tenant.store_id, product)

        # Already in the requested state: nothing to change and no version bump.
        if product.is_active != activate:
            product.is_active = activate
            product.deactivated_at = None if activate else utc_now()
            product.deactivated_by_user_id = None if activate else tenant.user_id
            product.version += 1
            await db.flush()

            mark_sync_changed(db, tenant.store_id, "catalog")
            if await _recognition_eligible(db, tenant.store_id, product) != eligible_before:
                mark_sync_changed(db, tenant.store_id, "embeddings")

        resp = _to_product_response(product)
        await ProductImageService.attach_summary(db, [resp])
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
        )
        await flush_sync_changes(db)
        await db.commit()
        return resp

    @staticmethod
    @traced("CatalogService.deactivate_product")
    async def deactivate_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> ProductResponse:
        return await CatalogService._set_lifecycle(
            db, tenant, product_id, expected_version, idempotency_key, activate=False
        )

    @staticmethod
    @traced("CatalogService.restore_product")
    async def restore_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> ProductResponse:
        return await CatalogService._set_lifecycle(
            db, tenant, product_id, expected_version, idempotency_key, activate=True
        )

    @staticmethod
    async def permanently_delete_unused_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> None:
        request_hash = canonical_request_hash(
            path_params={"product_id": product_id},
            body={},
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="DELETE",
            route_template="/api/v1/products/{product_id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            return

        product = await db.scalar(
            select(Product)
            .options(
                selectinload(Product.selling_options),
                selectinload(Product.barcode_assignments),
            )
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if product is None:
            raise NotFoundException("Product not found")

        if product.version != expected_version:
            raise VersionConflictException(
                message="Version conflict. Product has been modified by another request.",
                details={"current_version": product.version},
            )

        reasons: list[str] = []
        if product.stock_base_quantity != 0:
            reasons.append("nonzero_stock")

        has_ledger = await db.scalar(
            select(InventoryLedgerEntry.id).where(
                InventoryLedgerEntry.product_id == product.id,
                InventoryLedgerEntry.store_id == tenant.store_id,
            )
        )
        if has_ledger:
            reasons.append("ledger_history")

        has_bill = await db.scalar(
            select(BillLine.id).where(
                BillLine.product_id == product.id,
                BillLine.store_id == tenant.store_id,
            )
        )
        if has_bill:
            reasons.append("bill_history")

        if reasons:
            raise ProductNotDeletableException(
                "This product cannot be deleted because it has history. Deactivate it instead.",
                details={"reasons": reasons},
            )

        await db.delete(product)
        await db.flush()

        mark_sync_changed(db, tenant.store_id, "catalog", "stock", "embeddings")

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=204,
            response_body="",
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        await flush_sync_changes(db)
        await db.commit()
