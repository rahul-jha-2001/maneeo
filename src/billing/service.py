import hashlib
import json
import uuid
from collections import defaultdict

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillLine
from src.billing.schemas import (
    AddBillLineRequest,
    BillLineResponse,
    BillListResponse,
    BillResponse,
    UpdateBillLineRequest,
)
from src.catalog.models import Product, SellingOption
from src.inventory.models import InventoryLedgerEntry
from src.shared.errors import (
    ConflictException,
    IdempotencyConflictException,
    InsufficientStockException,
    NotFoundException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency_models import IdempotencyRecord
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.stores.dependencies import TenantContext
from src.stores.models import Store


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
    return BillResponse(
        id=bill.id,
        store_id=bill.store_id,
        number=bill.number,
        status=bill.status,
        total_paise=bill.total_paise,
        version=bill.version,
        creator_user_id=bill.creator_user_id,
        created_at=bill.created_at,
        updated_at=bill.updated_at,
        completed_at=bill.completed_at,
        lines=lines,
    )


def _check_if_match(current_version: int, if_match: str | None) -> None:
    if if_match is not None:
        clean = if_match.strip().strip('"')
        try:
            expected = int(clean)
            if current_version != expected:
                raise VersionConflictException(
                    message="Resource version conflict",
                    details={"current_version": current_version},
                )
        except ValueError:
            raise ValidationException(
                "Invalid If-Match header value. Must be integer version."
            ) from None


class BillingService:
    @staticmethod
    async def create_draft(
        db: AsyncSession,
        tenant: TenantContext,
        idempotency_key_str: str | None = None,
    ) -> BillResponse:
        idempotency_key: uuid.UUID | None = None
        request_hash = "empty"
        if idempotency_key_str:
            try:
                idempotency_key = uuid.UUID(idempotency_key_str.strip())
            except ValueError:
                raise ValidationException("Invalid Idempotency-Key UUID format") from None

            existing = await db.scalar(
                select(IdempotencyRecord).where(
                    IdempotencyRecord.store_id == tenant.store_id,
                    IdempotencyRecord.idempotency_key == idempotency_key,
                )
            )
            if existing:
                if existing.request_hash != request_hash:
                    raise IdempotencyConflictException()
                return BillResponse(**json.loads(existing.response_body))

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
        if idempotency_key:
            rec = IdempotencyRecord(
                store_id=tenant.store_id,
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                response_code=201,
                response_body=response.model_dump_json(),
            )
            db.add(rec)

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
            .options(selectinload(Bill.lines))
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
        limit: int = 50,
        cursor: str | None = None,
    ) -> BillListResponse:
        limit = min(max(1, limit), 100)
        stmt = (
            select(Bill).options(selectinload(Bill.lines)).where(Bill.store_id == tenant.store_id)
        )
        if status:
            stmt = stmt.where(Bill.status == status)
        if cursor:
            try:
                cursor_number = int(cursor)
                stmt = stmt.where(Bill.number < cursor_number)
            except ValueError:
                pass

        stmt = stmt.order_by(Bill.number.desc()).limit(limit + 1)
        bills = (await db.scalars(stmt)).all()
        has_next = len(bills) > limit
        items = bills[:limit]
        next_cursor = str(items[-1].number) if has_next and items else None
        return BillListResponse(
            items=[_to_bill_response(b) for b in items],
            next_cursor=next_cursor,
        )

    @staticmethod
    async def add_line(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        request: AddBillLineRequest,
        if_match: str | None = None,
        idempotency_key_str: str | None = None,
    ) -> BillResponse:
        idempotency_key: uuid.UUID | None = None
        request_hash = hashlib.sha256(
            json.dumps(
                {
                    "selling_option_id": str(request.selling_option_id),
                    "base_quantity": request.base_quantity,
                    "product_id": str(request.product_id) if request.product_id else None,
                },
                sort_keys=True,
            ).encode()
        ).hexdigest()

        if idempotency_key_str:
            try:
                idempotency_key = uuid.UUID(idempotency_key_str.strip())
            except ValueError:
                raise ValidationException("Invalid Idempotency-Key UUID format") from None

            existing = await db.scalar(
                select(IdempotencyRecord).where(
                    IdempotencyRecord.store_id == tenant.store_id,
                    IdempotencyRecord.idempotency_key == idempotency_key,
                )
            )
            if existing:
                if existing.request_hash != request_hash:
                    raise IdempotencyConflictException()
                return BillResponse(**json.loads(existing.response_body))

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

        _check_if_match(bill.version, if_match)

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
                line
                for line in bill.lines
                if line.product_id == product.id
                and line.selling_option_id == selling_opt.id
                and line.unit_price_paise == selling_opt.price_paise
                and line.priced_base_quantity == selling_opt.priced_base_quantity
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
        if idempotency_key:
            rec = IdempotencyRecord(
                store_id=tenant.store_id,
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                response_code=200,
                response_body=response.model_dump_json(),
            )
            db.add(rec)

        await db.commit()
        return response

    @staticmethod
    async def update_line_quantity(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        line_id: uuid.UUID,
        request: UpdateBillLineRequest,
        if_match: str | None = None,
        idempotency_key_str: str | None = None,
    ) -> BillResponse:
        idempotency_key: uuid.UUID | None = None
        request_hash = hashlib.sha256(
            json.dumps({"base_quantity": request.base_quantity}, sort_keys=True).encode()
        ).hexdigest()

        if idempotency_key_str:
            try:
                idempotency_key = uuid.UUID(idempotency_key_str.strip())
            except ValueError:
                raise ValidationException("Invalid Idempotency-Key UUID format") from None

            existing = await db.scalar(
                select(IdempotencyRecord).where(
                    IdempotencyRecord.store_id == tenant.store_id,
                    IdempotencyRecord.idempotency_key == idempotency_key,
                )
            )
            if existing:
                if existing.request_hash != request_hash:
                    raise IdempotencyConflictException()
                return BillResponse(**json.loads(existing.response_body))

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

        _check_if_match(bill.version, if_match)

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
        if idempotency_key:
            rec = IdempotencyRecord(
                store_id=tenant.store_id,
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                response_code=200,
                response_body=response.model_dump_json(),
            )
            db.add(rec)

        await db.commit()
        return response

    @staticmethod
    async def delete_line(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        line_id: uuid.UUID,
        if_match: str | None = None,
        idempotency_key_str: str | None = None,
    ) -> BillResponse:
        return await BillingService.update_line_quantity(
            db=db,
            tenant=tenant,
            bill_id=bill_id,
            line_id=line_id,
            request=UpdateBillLineRequest(base_quantity=0),
            if_match=if_match,
            idempotency_key_str=idempotency_key_str,
        )

    @staticmethod
    async def cancel_bill(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        if_match: str | None = None,
        idempotency_key_str: str | None = None,
    ) -> BillResponse:
        idempotency_key: uuid.UUID | None = None
        request_hash = "cancel"

        if idempotency_key_str:
            try:
                idempotency_key = uuid.UUID(idempotency_key_str.strip())
            except ValueError:
                raise ValidationException("Invalid Idempotency-Key UUID format") from None

            existing = await db.scalar(
                select(IdempotencyRecord).where(
                    IdempotencyRecord.store_id == tenant.store_id,
                    IdempotencyRecord.idempotency_key == idempotency_key,
                )
            )
            if existing:
                if existing.request_hash != request_hash:
                    raise IdempotencyConflictException()
                return BillResponse(**json.loads(existing.response_body))

        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")

        if bill.status == "cancelled":
            return _to_bill_response(bill)
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot cancel bill in status '{bill.status}'",
            )

        _check_if_match(bill.version, if_match)

        bill.status = "cancelled"
        bill.version += 1
        bill.updated_at = utc_now()
        await db.flush()

        response = _to_bill_response(bill)
        if idempotency_key:
            rec = IdempotencyRecord(
                store_id=tenant.store_id,
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                response_code=200,
                response_body=response.model_dump_json(),
            )
            db.add(rec)

        await db.commit()
        return response

    @staticmethod
    async def complete_bill(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        if_match: str | None = None,
        idempotency_key_str: str | None = None,
    ) -> BillResponse:
        idempotency_key: uuid.UUID | None = None
        request_hash = "complete"

        if idempotency_key_str:
            try:
                idempotency_key = uuid.UUID(idempotency_key_str.strip())
            except ValueError:
                raise ValidationException("Invalid Idempotency-Key UUID format") from None

            existing = await db.scalar(
                select(IdempotencyRecord).where(
                    IdempotencyRecord.store_id == tenant.store_id,
                    IdempotencyRecord.idempotency_key == idempotency_key,
                )
            )
            if existing:
                if existing.request_hash != request_hash:
                    raise IdempotencyConflictException()
                return BillResponse(**json.loads(existing.response_body))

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

        _check_if_match(bill.version, if_match)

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
        if idempotency_key:
            rec = IdempotencyRecord(
                store_id=tenant.store_id,
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                response_code=200,
                response_body=response.model_dump_json(),
            )
            db.add(rec)

        await db.commit()
        return response
