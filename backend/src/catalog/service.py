import uuid
from typing import Any, cast

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.barcodes.models import StoreBarcodeAssignment
from src.barcodes.service import BarcodeAssignmentService, BarcodeResolutionService
from src.billing.models import BillLine
from src.catalog.models import Product, SellingOption
from src.catalog.schemas import (
    ProductCreateRequest,
    ProductListResponse,
    ProductResponse,
    ProductUpdateRequest,
    SellingOptionKind,
    SellingOptionResponse,
    derive_option_kind,
    validate_option_rules,
)
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import (
    BaseUnitLockedException,
    NotFoundException,
    SellingOptionInactiveException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext


def _to_product_response(product: Product) -> ProductResponse:
    active_options = [opt for opt in product.selling_options if opt.is_active]
    retired_options = [opt for opt in product.selling_options if not opt.is_active]
    barcode_assignments = getattr(product, "barcode_assignments", None)
    if barcode_assignments is not None:
        active_generic = next(
            (a for a in barcode_assignments if a.is_active and a.selling_option_id is None),
            None,
        )
        effective_barcode = active_generic.code if active_generic else None
        active_option_codes = {
            a.selling_option_id: a.code
            for a in barcode_assignments
            if a.is_active and a.selling_option_id is not None
        }
    else:
        effective_barcode = product.barcode
        active_option_codes = {}
    return ProductResponse(
        id=product.id,
        store_id=product.store_id,
        name=product.name,
        barcode=effective_barcode,
        image_key=product.image_key,
        category=product.category,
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
            for opt in active_options
        ],
        retired_selling_options=[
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
                barcode=None,
            )
            for opt in retired_options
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
            return ProductResponse.model_validate_json(claim.response_body)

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

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=201,
            response_body=resp.model_dump_json(),
        )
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
        return _to_product_response(product)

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
        return _to_product_response(product)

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
        if query and query.strip():
            term = f"%{query.strip()}%"
            stmt = stmt.where(or_(Product.name.ilike(term), Product.barcode == query.strip()))

        stmt = (
            stmt.order_by(Product.created_at.desc(), Product.id.desc()).offset(offset).limit(limit)
        )
        items = (await db.scalars(stmt)).all()
        next_cursor = str(offset + len(items)) if len(items) == limit else None
        return ProductListResponse(
            items=[_to_product_response(p) for p in items],
            next_cursor=next_cursor,
        )

    @staticmethod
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
            return ProductResponse.model_validate_json(claim.response_body)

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
            has_bill_line = await db.scalar(
                select(BillLine.id).where(
                    BillLine.product_id == product.id,
                    BillLine.store_id == tenant.store_id,
                )
            )
            if has_bill_line:
                raise BaseUnitLockedException(
                    "Cannot change base unit for a product that has bill lines",
                    details={"reason": "bill_history"},
                )
            product.base_unit = request.base_unit

        if "barcode" in request.model_fields_set:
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
            # 1. Existing options by ID
            existing_by_id = {opt.id: opt for opt in product.selling_options}

            # 2. Resolve submitted option kinds in deterministic order
            target_base_unit = request.base_unit if request.base_unit else product.base_unit
            indexed_options = list(enumerate(request.selling_options))
            sorted_options = sorted(
                indexed_options,
                key=lambda x: (x[1].sort_order if x[1].sort_order is not None else x[0], x[0]),
            )
            resolved_kinds = {}
            for rank, (orig_idx, opt) in enumerate(sorted_options):
                resolved_kinds[orig_idx] = opt.kind or derive_option_kind(
                    target_base_unit, rank == 0
                )

            class _OptKindProxy:
                def __init__(self, opt: Any, kind: str) -> None:
                    self.kind = kind
                    self.base_units_per_input_unit = opt.base_units_per_input_unit
                    self.priced_base_quantity = opt.priced_base_quantity
                    self.barcode = opt.barcode

            validate_option_rules(
                target_base_unit,
                [
                    _OptKindProxy(opt, resolved_kinds[idx])
                    for idx, opt in enumerate(request.selling_options)
                ],
            )

            # 3 & 4. Update existing active in place, or insert new
            submitted_existing_ids = set()
            for idx, opt_input in enumerate(request.selling_options):
                if opt_input.id is not None:
                    if opt_input.id in existing_by_id:
                        opt_row = existing_by_id[opt_input.id]
                        if not opt_row.is_active:
                            raise SellingOptionInactiveException(
                                "Cannot modify an inactive selling option"
                            )
                        opt_row.label = opt_input.label.strip()
                        opt_row.base_units_per_input_unit = opt_input.base_units_per_input_unit
                        opt_row.price_paise = opt_input.price_paise
                        opt_row.priced_base_quantity = opt_input.priced_base_quantity
                        opt_row.sort_order = (
                            opt_input.sort_order if opt_input.sort_order is not None else idx
                        )
                        opt_row.kind = resolved_kinds[idx]
                        opt_row.version += 1
                        submitted_existing_ids.add(opt_input.id)
                        if "barcode" in opt_input.model_fields_set:
                            await BarcodeAssignmentService.set_option_code(
                                db=db,
                                tenant=tenant,
                                product=product,
                                option=opt_row,
                                code=opt_input.barcode,
                            )
                    else:
                        other_opt = await db.scalar(
                            select(SellingOption).where(
                                SellingOption.id == opt_input.id,
                                SellingOption.store_id == tenant.store_id,
                            )
                        )
                        if other_opt is not None:
                            if not other_opt.is_active:
                                raise SellingOptionInactiveException(
                                    "Cannot modify an inactive selling option"
                                )
                            if other_opt.product_id != product.id:
                                raise ValidationException(
                                    "Selling option belongs to another product"
                                )
                        new_opt = SellingOption(
                            id=opt_input.id,
                            store_id=tenant.store_id,
                            product_id=product.id,
                            label=opt_input.label.strip(),
                            base_units_per_input_unit=opt_input.base_units_per_input_unit,
                            price_paise=opt_input.price_paise,
                            priced_base_quantity=opt_input.priced_base_quantity,
                            sort_order=(
                                opt_input.sort_order if opt_input.sort_order is not None else idx
                            ),
                            kind=resolved_kinds[idx],
                            is_active=True,
                        )
                        product.selling_options.append(new_opt)
                        if opt_input.barcode:
                            await BarcodeAssignmentService.set_option_code(
                                db=db,
                                tenant=tenant,
                                product=product,
                                option=new_opt,
                                code=opt_input.barcode,
                            )
                else:
                    new_opt = SellingOption(
                        id=uuid.uuid4(),
                        store_id=tenant.store_id,
                        product_id=product.id,
                        label=opt_input.label.strip(),
                        base_units_per_input_unit=opt_input.base_units_per_input_unit,
                        price_paise=opt_input.price_paise,
                        priced_base_quantity=opt_input.priced_base_quantity,
                        sort_order=(
                            opt_input.sort_order if opt_input.sort_order is not None else idx
                        ),
                        kind=resolved_kinds[idx],
                        is_active=True,
                    )
                    product.selling_options.append(new_opt)
                    if opt_input.barcode:
                        await BarcodeAssignmentService.set_option_code(
                            db=db,
                            tenant=tenant,
                            product=product,
                            option=new_opt,
                            code=opt_input.barcode,
                        )

            # 5. Deactivate omitted active options referenced by bills, delete unbilled ones
            previously_active_omitted = [
                opt
                for opt in list(product.selling_options)
                if opt.id in existing_by_id
                and opt.id not in submitted_existing_ids
                and existing_by_id[opt.id].is_active
            ]
            if previously_active_omitted:
                omitted_ids = [opt.id for opt in previously_active_omitted]
                billed_ids = set(
                    (
                        await db.scalars(
                            select(BillLine.selling_option_id).where(
                                BillLine.store_id == tenant.store_id,
                                BillLine.selling_option_id.in_(omitted_ids),
                            )
                        )
                    ).all()
                )
                for omitted_opt in previously_active_omitted:
                    await BarcodeAssignmentService.deactivate_for_option(
                        db=db,
                        tenant=tenant,
                        option_id=omitted_opt.id,
                    )
                    if omitted_opt.id in billed_ids:
                        omitted_opt.is_active = False
                    else:
                        product.selling_options.remove(omitted_opt)

            # 6. Validate that at least one active option remains
            active_count = sum(1 for opt in product.selling_options if opt.is_active)
            if active_count == 0:
                raise ValidationException(
                    code="invalid_selling_option",
                    message="Product must have at least one active selling option",
                )

        product.version += 1
        await db.flush()

        loaded = await db.scalar(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.id == product.id)
        )
        assert loaded is not None
        resp = _to_product_response(loaded)

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
        )
        await db.commit()
        return resp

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
            return ProductResponse.model_validate_json(claim.response_body)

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

        # Already in the requested state: nothing to change and no version bump.
        if product.is_active != activate:
            product.is_active = activate
            product.deactivated_at = None if activate else utc_now()
            product.deactivated_by_user_id = None if activate else tenant.user_id
            product.version += 1
            await db.flush()

        resp = _to_product_response(product)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
        )
        await db.commit()
        return resp

    @staticmethod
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
    async def delete_product(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> None:
        request_hash = canonical_request_hash(
            path_params={"product_id": product_id},
            body=None,
            preconditions={"if_match": expected_version},
        )
        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="DELETE",
            route_template="/api/v1/products/{id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            return

        product = await db.scalar(
            select(Product)
            .where(
                Product.id == product_id,
                Product.store_id == tenant.store_id,
            )
            .with_for_update()
        )
        if product is None:
            raise NotFoundException("Product not found")

        if product.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": product.version},
            )

        referenced_bill = await db.scalar(
            select(BillLine.id)
            .where(
                BillLine.store_id == tenant.store_id,
                BillLine.product_id == product_id,
            )
            .limit(1)
        )
        if referenced_bill is not None:
            raise ValidationException(
                "Cannot delete product with existing bill history",
                code="product_in_use",
                details={"reason": "bill_history"},
            )

        referenced_ledger = await db.scalar(
            select(InventoryLedgerEntry.id)
            .where(
                InventoryLedgerEntry.store_id == tenant.store_id,
                InventoryLedgerEntry.product_id == product_id,
            )
            .limit(1)
        )
        if referenced_ledger is not None:
            raise ValidationException(
                "Cannot delete product with existing stock history",
                code="product_in_use",
                details={"reason": "stock_history"},
            )

        await db.delete(product)
        await db.flush()

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=204,
            response_body="",
        )
        await db.commit()
