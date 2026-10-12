import uuid
from collections import defaultdict

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.barcodes.models import StoreBarcodeAssignment
from src.billing.models import Bill, BillLine
from src.catalog.models import Product, SellingOption
from src.catalog.schemas import derive_option_kind
from src.imports.schemas import (
    MobileSnapshotImportRequest,
    MobileSnapshotImportResponse,
    SnapshotBillLine,
    SnapshotSellingOption,
)
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import (
    ConflictException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext


class ImportService:
    @staticmethod
    async def import_mobile_snapshot(
        db: AsyncSession,
        tenant: TenantContext,
        request: MobileSnapshotImportRequest,
        idempotency_key: uuid.UUID,
    ) -> MobileSnapshotImportResponse:
        request_hash = canonical_request_hash(
            path_params={},
            body=request.model_dump(mode="json"),
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/imports/mobile-snapshot",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return MobileSnapshotImportResponse.model_validate_json(claim.response_body)

        # 2. Check store is completely empty
        prod_count = await db.scalar(
            select(func.count(Product.id)).where(Product.store_id == tenant.store_id)
        )
        ledger_count = await db.scalar(
            select(func.count(InventoryLedgerEntry.id)).where(
                InventoryLedgerEntry.store_id == tenant.store_id
            )
        )
        bill_count = await db.scalar(
            select(func.count(Bill.id)).where(Bill.store_id == tenant.store_id)
        )

        if (prod_count or 0) > 0 or (ledger_count or 0) > 0 or (bill_count or 0) > 0:
            raise ConflictException(
                code="store_not_empty",
                message="Target store already contains catalog, inventory, or billing records",
            )

        # 3. Validate entire snapshot payload
        prod_map = {p.id: p for p in request.products}
        if len(prod_map) != len(request.products):
            raise ValidationException("Duplicate product IDs found in snapshot")

        options_by_prod: dict[uuid.UUID, list[SnapshotSellingOption]] = defaultdict(list)
        option_map: dict[uuid.UUID, SnapshotSellingOption] = {}
        for opt in request.selling_options:
            if opt.id in option_map:
                raise ValidationException("Duplicate selling option IDs found in snapshot")
            if opt.product_id not in prod_map:
                raise ValidationException(
                    f"Selling option {opt.id} references unknown product {opt.product_id}"
                )
            option_map[opt.id] = opt
            options_by_prod[opt.product_id].append(opt)

        for prod in request.products:
            if not options_by_prod[prod.id]:
                raise ValidationException(
                    f"Product '{prod.name}' must have at least one selling option"
                )

        # Recompute & validate stock balance
        deltas_by_prod: dict[uuid.UUID, int] = defaultdict(int)
        ledger_entry_ids: set[uuid.UUID] = set()
        for entry in request.ledger_entries:
            if entry.id in ledger_entry_ids:
                raise ValidationException("Duplicate ledger entry IDs found in snapshot")
            ledger_entry_ids.add(entry.id)
            if entry.product_id not in prod_map:
                raise ValidationException(
                    f"Ledger entry {entry.id} references unknown product {entry.product_id}"
                )
            deltas_by_prod[entry.product_id] += entry.delta_base_quantity

        for prod in request.products:
            calc_balance = deltas_by_prod[prod.id]
            if calc_balance < 0:
                raise ValidationException(
                    f"Calculated stock balance for '{prod.name}' is negative ({calc_balance})"
                )
            if prod.stock_base_quantity != calc_balance:
                raise ValidationException(
                    f"Stock balance for '{prod.name}' ({prod.stock_base_quantity}) "
                    f"does not match sum of ledger deltas ({calc_balance})"
                )

        # Validate bills & bill lines
        bill_map = {b.id: b for b in request.bills}
        if len(bill_map) != len(request.bills):
            raise ValidationException("Duplicate bill IDs found in snapshot")
        bill_numbers = [bill.number for bill in request.bills]
        if len(set(bill_numbers)) != len(bill_numbers):
            raise ValidationException("Duplicate bill numbers found in snapshot")

        lines_by_bill: dict[uuid.UUID, list[SnapshotBillLine]] = defaultdict(list)
        bill_line_ids: set[uuid.UUID] = set()
        for line in request.bill_lines:
            if line.id in bill_line_ids:
                raise ValidationException("Duplicate bill line IDs found in snapshot")
            bill_line_ids.add(line.id)
            if line.bill_id not in bill_map:
                raise ValidationException(
                    f"Bill line {line.id} references unknown bill {line.bill_id}"
                )
            if line.product_id not in prod_map:
                raise ValidationException(
                    f"Bill line {line.id} references unknown product {line.product_id}"
                )
            selling_option = option_map.get(line.selling_option_id)
            if selling_option is None:
                raise ValidationException(
                    f"Bill line {line.id} references unknown selling option "
                    f"{line.selling_option_id}",
                    code="snapshot_relationship_invalid",
                )
            if selling_option.product_id != line.product_id:
                raise ValidationException(
                    f"Bill line {line.id} selling option does not belong to product "
                    f"{line.product_id}",
                    code="snapshot_relationship_invalid",
                )
            expected_total = price_for_base_quantity(
                base_quantity=line.base_quantity,
                price_paise=line.unit_price_paise,
                priced_base_quantity=line.priced_base_quantity,
            )
            if line.line_total_paise != expected_total:
                raise ValidationException(
                    f"Bill line {line.id} total ({line.line_total_paise}) "
                    f"does not match calculated total ({expected_total})"
                )
            lines_by_bill[line.bill_id].append(line)

        for bill in request.bills:
            lines = lines_by_bill[bill.id]
            calc_bill_total = sum(line_item.line_total_paise for line_item in lines)
            if bill.total_paise != calc_bill_total:
                raise ValidationException(
                    f"Bill #{bill.number} total ({bill.total_paise}) "
                    f"does not match sum of lines ({calc_bill_total})"
                )

        # Validate bill_id on ledger entries if specified
        for entry in request.ledger_entries:
            if entry.bill_id and entry.bill_id not in bill_map:
                raise ValidationException(
                    f"Ledger entry {entry.id} references unknown bill {entry.bill_id}"
                )

        now = utc_now()

        # 4. Ingest everything in single atomic transaction
        for p in request.products:
            cost_basis = p.cost_basis_base_quantity
            if cost_basis is None and p.cost_price_paise > 0:
                cost_basis = 1 if p.base_unit == "piece" else 1000
            db_product = Product(
                id=p.id,
                store_id=tenant.store_id,
                barcode=p.barcode,
                name=p.name,
                category=p.category,
                cost_price_paise=p.cost_price_paise,
                cost_basis_base_quantity=cost_basis,
                default_selling_price_paise=p.default_selling_price_paise,
                base_unit=p.base_unit,
                stock_base_quantity=p.stock_base_quantity,
                low_stock_threshold=p.low_stock_threshold,
                version=p.version,
                created_at=p.created_at or now,
                updated_at=p.updated_at or now,
            )
            db.add(db_product)
        await db.flush()

        for p in request.products:
            if p.barcode:
                db_assignment = StoreBarcodeAssignment(
                    id=uuid.uuid4(),
                    store_id=tenant.store_id,
                    code=p.barcode,
                    product_id=p.id,
                    selling_option_id=None,
                    is_active=True,
                    origin="catalog_import",
                    created_by_user_id=tenant.user_id,
                    created_at=p.created_at or now,
                )
                db.add(db_assignment)
        await db.flush()

        product_options: dict[uuid.UUID, list[SnapshotSellingOption]] = defaultdict(list)
        for opt in request.selling_options:
            product_options[opt.product_id].append(opt)
        first_option_ids: set[uuid.UUID] = set()
        for opts in product_options.values():
            sorted_opts = sorted(opts, key=lambda x: (x.sort_order, str(x.id)))
            if sorted_opts:
                first_option_ids.add(sorted_opts[0].id)

        opt_kinds: dict[uuid.UUID, str] = {}
        for opt in request.selling_options:
            p_base_unit = prod_map[opt.product_id].base_unit
            is_first = opt.id in first_option_ids
            opt_kind = opt.kind or derive_option_kind(p_base_unit, is_first)
            opt_kinds[opt.id] = opt_kind
            db_opt = SellingOption(
                id=opt.id,
                store_id=tenant.store_id,
                product_id=opt.product_id,
                label=opt.label,
                base_units_per_input_unit=opt.base_units_per_input_unit,
                price_paise=opt.price_paise,
                priced_base_quantity=opt.priced_base_quantity,
                sort_order=opt.sort_order,
                kind=opt_kind,
                is_active=True,
            )
            db.add(db_opt)
        await db.flush()

        for bill in request.bills:
            db_bill = Bill(
                id=bill.id,
                store_id=tenant.store_id,
                number=bill.number,
                status=bill.status,
                total_paise=bill.total_paise,
                creator_user_id=tenant.user_id,
                completed_at=bill.completed_at,
                version=bill.version,
                created_at=bill.created_at or now,
                updated_at=bill.updated_at or now,
                lines=[],
            )
            db.add(db_bill)
        await db.flush()

        for line in request.bill_lines:
            line_kind = (
                line.selling_option_kind or opt_kinds.get(line.selling_option_id) or "measured"
            )
            line_base_unit = line.product_base_unit or prod_map[line.product_id].base_unit
            db_line = BillLine(
                id=line.id,
                store_id=tenant.store_id,
                bill_id=line.bill_id,
                product_id=line.product_id,
                product_name=line.product_name,
                selling_option_id=line.selling_option_id,
                selling_option_label=line.selling_option_label,
                selling_option_kind=line_kind,
                product_base_unit=line_base_unit,
                base_units_per_input_unit=line.base_units_per_input_unit,
                base_quantity=line.base_quantity,
                unit_price_paise=line.unit_price_paise,
                priced_base_quantity=line.priced_base_quantity,
                line_total_paise=line.line_total_paise,
                created_at=line.created_at or now,
            )
            db.add(db_line)
        await db.flush()

        for entry in request.ledger_entries:
            db_entry = InventoryLedgerEntry(
                id=entry.id,
                store_id=tenant.store_id,
                product_id=entry.product_id,
                delta_base_quantity=entry.delta_base_quantity,
                type=entry.type,
                reason=entry.reason,
                bill_id=entry.bill_id,
                actor_user_id=tenant.user_id,
                created_at=entry.created_at or now,
            )
            db.add(db_entry)
        await db.flush()

        response = MobileSnapshotImportResponse(
            import_id=request.import_id,
            store_id=tenant.store_id,
            products_count=len(request.products),
            selling_options_count=len(request.selling_options),
            ledger_entries_count=len(request.ledger_entries),
            bills_count=len(request.bills),
            bill_lines_count=len(request.bill_lines),
            imported_at=now,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response
