import base64
import json
import uuid
from collections import defaultdict
from datetime import datetime

from sqlalchemy import func, select, tuple_
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillLine, BillSettlement
from src.billing.schemas import (
    AddBillLineRequest,
    BillLineResponse,
    BillListResponse,
    BillResponse,
    BillSettlementResponse,
    UpdateBillLineRequest,
    UpdateBillRequest,
)
from src.catalog.models import Product, SellingOption
from src.customers.schemas import CustomerResponse
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import (
    ConflictException,
    InsufficientStockException,
    NotFoundException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.stores.models import Store


def _encode_updated_cursor(updated_at: datetime, bill_id: uuid.UUID) -> str:
    payload = {
        "sort": "updated_at_desc",
        "updated_at": updated_at.isoformat(),
        "id": str(bill_id),
    }
    raw_json = json.dumps(payload, separators=(",", ":"))
    return base64.urlsafe_b64encode(raw_json.encode("utf-8")).decode("utf-8").rstrip("=")


def _decode_updated_cursor(cursor: str) -> tuple[datetime, uuid.UUID]:
    try:
        padded = cursor + "=" * (-len(cursor) % 4)
        raw_json = base64.urlsafe_b64decode(padded.encode("utf-8")).decode("utf-8")
        data = json.loads(raw_json)
        if not isinstance(data, dict):
            raise ValueError("Cursor must be a JSON object")
        if data.get("sort") != "updated_at_desc":
            raise ValueError("Incompatible sort in cursor")
        cursor_time = datetime.fromisoformat(data["updated_at"])
        cursor_id = uuid.UUID(data["id"])
        return cursor_time, cursor_id
    except Exception as err:
        raise ValidationException("Invalid billing cursor", code="invalid_cursor") from err


def _to_bill_response(bill: Bill) -> BillResponse:
    try:
        raw_lines = bill.lines
        lines_sorted = sorted(raw_lines, key=lambda item: item.created_at)
    except Exception:
        lines_sorted = []

    lines = [
        BillLineResponse(
            id=line.id,
            bill_id=line.bill_id,
            product_id=line.product_id,
            product_name=line.product_name,
            selling_option_id=line.selling_option_id,
            selling_option_label=line.selling_option_label,
            base_units_per_input_unit=line.base_units_per_input_unit,
            base_quantity=line.base_quantity,
            unit_price_paise=line.unit_price_paise,
            priced_base_quantity=line.priced_base_quantity,
            line_total_paise=line.line_total_paise,
            created_at=line.created_at,
        )
        for line in lines_sorted
    ]
    settlement_resp: BillSettlementResponse | None = None
    customer_resp: CustomerResponse | None = None
    try:
        settlement = bill.settlement
        if settlement is not None:
            settlement_resp = BillSettlementResponse.model_validate(settlement)
            if settlement.customer is not None:
                customer_resp = CustomerResponse.model_validate(settlement.customer)
    except Exception:
        pass

    return BillResponse(
        id=bill.id,
        store_id=bill.store_id,
        number=bill.number,
        status=bill.status,
        display_name=bill.display_name,
        total_paise=bill.total_paise,
        version=bill.version,
        creator_user_id=bill.creator_user_id,
        created_at=bill.created_at,
        updated_at=bill.updated_at,
        completed_at=bill.completed_at,
        lines=lines,
        customer=customer_resp,
        settlement=settlement_resp,
    )


class BillingService:
    @staticmethod
    async def create_draft(
        db: AsyncSession,
        tenant: TenantContext,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(path_params={}, body={})

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/bills",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        # Lock store to serialize bill number allocation within store
        store = await db.scalar(select(Store).where(Store.id == tenant.store_id).with_for_update())
        if not store:
            raise NotFoundException("Store not found")

        max_num = await db.scalar(
            select(func.coalesce(func.max(Bill.number), 0)).where(Bill.store_id == tenant.store_id)
        )
        next_number = (max_num or 0) + 1

        bill = Bill(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            number=next_number,
            status="draft",
            total_paise=0,
            version=1,
            creator_user_id=tenant.user_id,
            lines=[],
        )
        db.add(bill)
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=201,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response

    @staticmethod
    async def get_bill(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
    ) -> BillResponse:
        bill = await db.scalar(
            select(Bill)
            .options(
                selectinload(Bill.lines),
                selectinload(Bill.settlement).selectinload(BillSettlement.customer),
            )
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
        )
        if not bill:
            raise NotFoundException("Bill not found")
        return _to_bill_response(bill)

    @staticmethod
    async def list_bills(
        db: AsyncSession,
        tenant: TenantContext,
        status: str | None = None,
        sort: str = "number_desc",
        limit: int = 50,
        cursor: str | None = None,
    ) -> BillListResponse:
        limit = min(max(1, limit), 100)
        stmt = (
            select(Bill)
            .options(
                selectinload(Bill.lines),
                selectinload(Bill.settlement).selectinload(BillSettlement.customer),
            )
            .where(Bill.store_id == tenant.store_id)
        )
        if status:
            stmt = stmt.where(Bill.status == status)

        if sort == "updated_at_desc":
            if cursor:
                cursor_time, cursor_id = _decode_updated_cursor(cursor)
                stmt = stmt.where(tuple_(Bill.updated_at, Bill.id) < (cursor_time, cursor_id))
            stmt = stmt.order_by(Bill.updated_at.desc(), Bill.id.desc()).limit(limit + 1)
            bills = (await db.scalars(stmt)).all()
            has_next = len(bills) > limit
            items = bills[:limit]
            next_cursor = (
                _encode_updated_cursor(items[-1].updated_at, items[-1].id)
                if has_next and items
                else None
            )
            return BillListResponse(
                items=[_to_bill_response(b) for b in items],
                next_cursor=next_cursor,
            )
        elif sort == "number_desc":
            if cursor:
                try:
                    cursor_number = int(cursor)
                    if cursor_number < 0:
                        raise ValueError("Cursor number cannot be negative")
                except ValueError as err:
                    raise ValidationException(
                        "Invalid billing cursor", code="invalid_cursor"
                    ) from err
                stmt = stmt.where(Bill.number < cursor_number)

            stmt = stmt.order_by(Bill.number.desc()).limit(limit + 1)
            bills = (await db.scalars(stmt)).all()
            has_next = len(bills) > limit
            items = bills[:limit]
            next_cursor = str(items[-1].number) if has_next and items else None
            return BillListResponse(
                items=[_to_bill_response(b) for b in items],
                next_cursor=next_cursor,
            )
        else:
            raise ValidationException(f"Unsupported sort: {sort}", code="invalid_sort")

    @staticmethod
    async def update_draft(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        request: UpdateBillRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(
            path_params={"bill_id": bill_id},
            body=request.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="PATCH",
            route_template="/api/v1/bills/{bill_id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot rename bill in status '{bill.status}'",
            )
        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        bill.display_name = request.display_name
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )
        await db.commit()
        return response

    @staticmethod
    async def add_line(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        request: AddBillLineRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(
            path_params={"bill_id": bill_id},
            body=request.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/bills/{bill_id}/lines",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        # Lock bill
        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot add lines to bill in status '{bill.status}'",
            )

        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        # Lookup selling option
        selling_opt = await db.scalar(
            select(SellingOption).where(
                SellingOption.id == request.selling_option_id,
                SellingOption.store_id == tenant.store_id,
            )
        )
        if not selling_opt:
            raise NotFoundException("Selling option not found")

        if request.product_id and selling_opt.product_id != request.product_id:
            raise ValidationException("Selling option does not belong to the specified product")

        # Lookup product for name snapshot
        product = await db.scalar(
            select(Product).where(
                Product.id == selling_opt.product_id,
                Product.store_id == tenant.store_id,
            )
        )
        if not product:
            raise NotFoundException("Product not found")

        # Check if line with same selling option and pricing already exists on bill
        existing_line = next(
            (
                item
                for item in bill.lines
                if item.product_id == product.id
                and item.selling_option_id == selling_opt.id
                and item.unit_price_paise == selling_opt.price_paise
                and item.priced_base_quantity == selling_opt.priced_base_quantity
            ),
            None,
        )

        if existing_line:
            combined_qty = existing_line.base_quantity + request.base_quantity
            existing_line.base_quantity = combined_qty
            existing_line.line_total_paise = price_for_base_quantity(
                base_quantity=combined_qty,
                price_paise=existing_line.unit_price_paise,
                priced_base_quantity=existing_line.priced_base_quantity,
            )
        else:
            line_total = price_for_base_quantity(
                base_quantity=request.base_quantity,
                price_paise=selling_opt.price_paise,
                priced_base_quantity=selling_opt.priced_base_quantity,
            )
            new_line = BillLine(
                id=uuid.uuid4(),
                store_id=tenant.store_id,
                bill_id=bill.id,
                product_id=product.id,
                product_name=product.name,
                selling_option_id=selling_opt.id,
                selling_option_label=selling_opt.label,
                base_units_per_input_unit=selling_opt.base_units_per_input_unit,
                base_quantity=request.base_quantity,
                unit_price_paise=selling_opt.price_paise,
                priced_base_quantity=selling_opt.priced_base_quantity,
                line_total_paise=line_total,
            )
            bill.lines.append(new_line)
            db.add(new_line)

        bill.total_paise = sum(item.line_total_paise for item in bill.lines)
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response

    @staticmethod
    async def update_line_quantity(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        line_id: uuid.UUID,
        request: UpdateBillLineRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(
            path_params={"bill_id": bill_id, "line_id": line_id},
            body=request.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="PATCH",
            route_template="/api/v1/bills/{bill_id}/lines/{line_id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot update lines on bill in status '{bill.status}'",
            )

        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        line = next((item for item in bill.lines if item.id == line_id), None)
        if not line:
            raise NotFoundException("Bill line not found")

        if request.base_quantity == 0:
            bill.lines.remove(line)
            await db.delete(line)
        else:
            line.base_quantity = request.base_quantity
            line.line_total_paise = price_for_base_quantity(
                base_quantity=request.base_quantity,
                price_paise=line.unit_price_paise,
                priced_base_quantity=line.priced_base_quantity,
            )

        bill.total_paise = sum(item.line_total_paise for item in bill.lines)
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response

    @staticmethod
    async def delete_line(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        line_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(
            path_params={"bill_id": bill_id, "line_id": line_id},
            body={},
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="DELETE",
            route_template="/api/v1/bills/{bill_id}/lines/{line_id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot delete lines on bill in status '{bill.status}'",
            )

        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        line = next((item for item in bill.lines if item.id == line_id), None)
        if not line:
            raise NotFoundException("Bill line not found")

        bill.lines.remove(line)
        await db.delete(line)

        bill.total_paise = sum(item.line_total_paise for item in bill.lines)
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response

    @staticmethod
    async def cancel_bill(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(
            path_params={"bill_id": bill_id},
            body={},
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/bills/{bill_id}/cancel",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")

        if bill.status == "cancelled":
            response = _to_bill_response(bill)
            await ScopedIdempotency.complete(
                db=db,
                claim=claim,
                response_code=200,
                response_body=response.model_dump_json(),
            )
            await db.commit()
            return response

        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot cancel bill in status '{bill.status}'",
            )

        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        bill.status = "cancelled"
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response

    @staticmethod
    async def complete_bill(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> BillResponse:
        request_hash = canonical_request_hash(
            path_params={"bill_id": bill_id},
            body={},
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/bills/{bill_id}/complete",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BillResponse.model_validate_json(claim.response_body)

        # 1. Lock bill row
        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")

        if bill.status == "completed":
            raise ConflictException(
                code="bill_not_draft",
                message="Bill is already completed and cannot be completed again",
            )
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot complete bill in status '{bill.status}'",
            )

        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        if not bill.lines:
            raise ValidationException("Cannot complete an empty bill")

        # 2. Aggregate required quantity by product
        required_by_product: dict[uuid.UUID, int] = defaultdict(int)
        for line in bill.lines:
            required_by_product[line.product_id] += line.base_quantity

        # 3. Lock product rows in ascending UUID order to prevent deadlocks
        sorted_product_ids = sorted(required_by_product.keys())
        products = (
            await db.scalars(
                select(Product)
                .where(Product.id.in_(sorted_product_ids), Product.store_id == tenant.store_id)
                .order_by(Product.id.asc())
                .with_for_update()
            )
        ).all()

        prod_map = {p.id: p for p in products}
        if len(prod_map) != len(sorted_product_ids):
            raise NotFoundException("One or more products on the bill were not found")

        # 4. Validate stock for each product
        for pid in sorted_product_ids:
            prod = prod_map[pid]
            required_qty = required_by_product[pid]
            if prod.stock_base_quantity < required_qty:
                raise InsufficientStockException(
                    message=f"Insufficient stock for {prod.name}",
                    details={
                        "product_id": str(prod.id),
                        "available": prod.stock_base_quantity,
                        "required": required_qty,
                    },
                )

        # 5. Append sale ledger entries & deduct stock
        for pid in sorted_product_ids:
            prod = prod_map[pid]
            required_qty = required_by_product[pid]
            prod.stock_base_quantity -= required_qty
            prod.version += 1

            ledger_entry = InventoryLedgerEntry(
                store_id=tenant.store_id,
                product_id=prod.id,
                delta_base_quantity=-required_qty,
                type="sale",
                reason=f"Sale on bill #{bill.number}",
                bill_id=bill.id,
                actor_user_id=tenant.user_id,
            )
            db.add(ledger_entry)

        # 6. Mark bill completed
        bill.total_paise = sum(item.line_total_paise for item in bill.lines)
        bill.status = "completed"
        bill.completed_at = utc_now()
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await db.commit()
        return response
