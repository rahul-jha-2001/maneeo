import base64
import json
import re
import uuid
from datetime import UTC, date, datetime, timedelta
from typing import Any, cast
from zoneinfo import ZoneInfo

from sqlalchemy import func, or_, select, tuple_
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillLine, BillSettlement
from src.billing.schemas import (
    AddBillLineRequest,
    BillCostResponse,
    BillLineCostResponse,
    BillLineResponse,
    BillListResponse,
    BillResponse,
    BillSettlementResponse,
    UpdateBillLineRequest,
    UpdateBillRequest,
)
from src.catalog.models import Product, SellingOption
from src.customers.models import Customer
from src.customers.schemas import CustomerResponse
from src.shared.errors import (
    ConflictException,
    InvalidFixedQuantityException,
    NotFoundException,
    ProductInactiveException,
    SellingOptionInactiveException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.shared.sql_filters import escape_like
from src.stores.dependencies import TenantContext
from src.stores.models import Store

_KOLKATA = ZoneInfo("Asia/Kolkata")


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


def _require_whole_packs(kind: str, base_quantity: int, pack_base_quantity: int) -> None:
    if kind == "fixed" and base_quantity % pack_base_quantity != 0:
        raise InvalidFixedQuantityException(
            message="This option is sold in whole packs",
            details={"pack_base_quantity": pack_base_quantity},
        )


def _to_bill_response(bill: Bill) -> BillResponse:
    lines_sorted = sorted(bill.lines, key=lambda item: item.created_at)

    lines = [
        BillLineResponse(
            id=line.id,
            bill_id=line.bill_id,
            product_id=line.product_id,
            product_name=line.product_name,
            selling_option_id=line.selling_option_id,
            selling_option_label=line.selling_option_label,
            selling_option_kind=cast(Any, line.selling_option_kind),
            product_base_unit=cast(Any, line.product_base_unit),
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
    # Draft and cancelled bills cannot have a settlement. Avoid touching the
    # unloaded async relationship for those states; completed-bill call sites
    # must eagerly load it (or wire it in memory during checkout).
    settlement = bill.settlement if bill.status == "completed" else None
    if settlement is not None:
        settlement_resp = BillSettlementResponse.model_validate(settlement)
        if settlement.customer is not None:
            customer_resp = CustomerResponse.model_validate(settlement.customer)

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
    @traced("BillingService.create_draft")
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
    @traced("BillingService.get_bill")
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
    @traced("BillingService.get_bill_cost")
    async def get_bill_cost(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
    ) -> BillCostResponse:
        bill = await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
        )
        if not bill:
            raise NotFoundException("Bill not found")

        line_costs: list[BillLineCostResponse] = []
        any_unknown = False
        total_cost = 0

        for line in bill.lines:
            line_costs.append(
                BillLineCostResponse(
                    bill_line_id=line.id,
                    cost_price_paise=line.cost_price_paise,
                    cost_basis_base_quantity=line.cost_basis_base_quantity,
                    line_cost_total_paise=line.line_cost_total_paise,
                )
            )
            if line.line_cost_total_paise is None:
                any_unknown = True
            else:
                total_cost += line.line_cost_total_paise

        total_revenue = bill.total_paise
        if any_unknown or not bill.lines:
            final_total_cost = None
            final_gross_profit = None
        else:
            final_total_cost = total_cost
            final_gross_profit = total_revenue - total_cost

        return BillCostResponse(
            bill_id=bill.id,
            total_revenue_paise=total_revenue,
            total_cost_paise=final_total_cost,
            gross_profit_paise=final_gross_profit,
            lines=line_costs,
        )

    @staticmethod
    @traced("BillingService.list_bills")
    async def list_bills(
        db: AsyncSession,
        tenant: TenantContext,
        status: str | None = None,
        sort: str = "number_desc",
        limit: int = 50,
        cursor: str | None = None,
        customer_id: uuid.UUID | None = None,
        method: str | None = None,
        settlement_status: str | None = None,
        q: str | None = None,
        date_from: date | None = None,
        date_to: date | None = None,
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

        # Date bounds are inclusive Asia/Kolkata calendar dates compared against
        # the bill's UTC created_at timestamp.
        if date_from is not None:
            start = datetime(date_from.year, date_from.month, date_from.day, tzinfo=_KOLKATA)
            stmt = stmt.where(Bill.created_at >= start.astimezone(UTC))
        if date_to is not None:
            day_after = date_to + timedelta(days=1)
            end = datetime(day_after.year, day_after.month, day_after.day, tzinfo=_KOLKATA)
            stmt = stmt.where(Bill.created_at < end.astimezone(UTC))

        search = q.strip() if q and q.strip() else None
        needs_settlement = (
            method is not None
            or settlement_status is not None
            or customer_id is not None
            or search is not None
        )
        if needs_settlement:
            # One settlement per bill, so this join never duplicates bill rows.
            stmt = stmt.outerjoin(BillSettlement, BillSettlement.bill_id == Bill.id)
        if method is not None:
            stmt = stmt.where(BillSettlement.method == method)
        if settlement_status is not None:
            stmt = stmt.where(BillSettlement.status == settlement_status)
        if customer_id is not None:
            stmt = stmt.where(BillSettlement.customer_id == customer_id)

        if search is not None:
            stmt = stmt.outerjoin(Customer, Customer.id == BillSettlement.customer_id)
            # A digits-only query targets an exact bill number and/or a phone; any
            # other text searches the customer name. Phone search still runs for a
            # numeric term so partial phone input keeps working.
            if search.isdigit():
                search_conditions: list[Any] = [Bill.number == int(search)]
            else:
                search_conditions = [
                    Customer.display_name.ilike(f"%{escape_like(search)}%", escape="\\")
                ]
            digits = re.sub(r"\D", "", search)
            if digits:
                search_conditions.append(Customer.phone_number.ilike(f"%{digits}%"))
            stmt = stmt.where(or_(*search_conditions))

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
    @traced("BillingService.update_draft")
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
    @traced("BillingService.add_line")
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

        if not selling_opt.is_active:
            raise SellingOptionInactiveException("Selling option is inactive")

        _require_whole_packs(
            selling_opt.kind,
            request.base_quantity,
            selling_opt.base_units_per_input_unit,
        )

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
        if not product.is_active:
            raise ProductInactiveException()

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
                selling_option_kind=selling_opt.kind,
                product_base_unit=product.base_unit,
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
    @traced("BillingService.update_line_quantity")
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

        target_option_id = request.selling_option_id
        if request.base_quantity == 0:
            if target_option_id is not None:
                raise ValidationException(
                    "A line cannot be deleted and re-optioned in one update",
                    code="invalid_bill_line_update",
                )
            bill.lines.remove(line)
            await db.delete(line)
        elif target_option_id is None or target_option_id == line.selling_option_id:
            _require_whole_packs(
                line.selling_option_kind,
                request.base_quantity,
                line.base_units_per_input_unit,
            )
            line.base_quantity = request.base_quantity
            line.line_total_paise = price_for_base_quantity(
                base_quantity=request.base_quantity,
                price_paise=line.unit_price_paise,
                priced_base_quantity=line.priced_base_quantity,
            )
        else:
            target = await db.scalar(
                select(SellingOption).where(
                    SellingOption.id == target_option_id,
                    SellingOption.store_id == tenant.store_id,
                )
            )
            if not target:
                raise NotFoundException("Selling option not found")
            if target.product_id != line.product_id:
                raise ValidationException(
                    "Selling option does not belong to this line's product",
                    code="invalid_selling_option",
                )
            if not target.is_active:
                raise SellingOptionInactiveException("Selling option is inactive")
            target_product = await db.scalar(
                select(Product).where(
                    Product.id == target.product_id,
                    Product.store_id == tenant.store_id,
                )
            )
            if target_product is None or not target_product.is_active:
                raise ProductInactiveException()
            _require_whole_packs(
                target.kind,
                request.base_quantity,
                target.base_units_per_input_unit,
            )

            # Same semantic line already on the bill: merge into it, as add_line does.
            merge_into = next(
                (
                    item
                    for item in bill.lines
                    if item.id != line.id
                    and item.product_id == line.product_id
                    and item.selling_option_id == target.id
                    and item.unit_price_paise == target.price_paise
                    and item.priced_base_quantity == target.priced_base_quantity
                ),
                None,
            )
            if merge_into is not None:
                merge_into.base_quantity += request.base_quantity
                merge_into.line_total_paise = price_for_base_quantity(
                    base_quantity=merge_into.base_quantity,
                    price_paise=merge_into.unit_price_paise,
                    priced_base_quantity=merge_into.priced_base_quantity,
                )
                bill.lines.remove(line)
                await db.delete(line)
            else:
                line.selling_option_id = target.id
                line.selling_option_label = target.label
                line.selling_option_kind = target.kind
                line.base_units_per_input_unit = target.base_units_per_input_unit
                line.unit_price_paise = target.price_paise
                line.priced_base_quantity = target.priced_base_quantity
                line.base_quantity = request.base_quantity
                line.line_total_paise = price_for_base_quantity(
                    base_quantity=request.base_quantity,
                    price_paise=target.price_paise,
                    priced_base_quantity=target.priced_base_quantity,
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
    @traced("BillingService.delete_line")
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
    @traced("BillingService.cancel_bill")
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
