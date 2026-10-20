import uuid
from collections import defaultdict
from datetime import datetime
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillSettlement
from src.billing.schemas import (
    BillResponse,
    CashCheckoutRequest,
    CheckoutRequest,
    CreditCheckoutRequest,
    UpiCheckoutRequest,
)
from src.billing.service import _to_bill_response
from src.catalog.models import Product
from src.customers.service import CustomerService
from src.inventory.models import InventoryLedgerEntry
from src.payments.models import StorePaymentProfile
from src.shared.errors import (
    BillNotDraftException,
    CashReceivedTooLowException,
    DraftNotSynchronizedException,
    DraftOwnedByAnotherUserException,
    EmptyBillException,
    InsufficientStockException,
    InvalidCheckoutException,
    InvalidCreditDueDateException,
    NotFoundException,
    UpiNotConfiguredException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.sync.revisions import flush_sync_changes, mark_sync_changed


class CheckoutService:
    @staticmethod
    @traced("CheckoutService.checkout")
    async def checkout(
        db: AsyncSession,
        tenant: TenantContext,
        bill_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request: CheckoutRequest,
        device_id: uuid.UUID | None = None,
        draft_sequence: int | None = None,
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
            route_template="/api/v1/bills/{bill_id}/checkout",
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
            .options(
                selectinload(Bill.lines),
                selectinload(Bill.settlement).selectinload(BillSettlement.customer),
            )
            .where(Bill.id == bill_id, Bill.store_id == tenant.store_id)
            .with_for_update()
        )
        if not bill:
            raise NotFoundException("Bill not found")

        if bill.status != "draft":
            raise BillNotDraftException(
                message=f"Cannot checkout bill in status '{bill.status}'",
            )

        if bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

        if bill.creator_user_id != tenant.user_id:
            raise DraftOwnedByAnotherUserException()

        # Offline draft synchronization guard
        if bill.owner_device_id is not None:
            if draft_sequence != bill.last_device_sequence:
                raise DraftNotSynchronizedException()

        if not bill.lines:
            raise EmptyBillException("Cannot checkout an empty bill")

        # 2. Method-specific preconditions
        if isinstance(request, UpiCheckoutRequest):
            profile = await db.scalar(
                select(StorePaymentProfile).where(StorePaymentProfile.store_id == tenant.store_id)
            )
            if not profile or not profile.upi_vpa or not profile.upi_payee_name:
                raise UpiNotConfiguredException("Store UPI payment profile is not configured")

        # 3. Customer upsert under advisory lock
        customer = None
        if request.customer is not None:
            customer = await CustomerService.upsert_for_checkout(
                db,
                store_id=tenant.store_id,
                phone_number=request.customer.phone_number,
                display_name=request.customer.display_name,
            )

        # 4. Method validations
        total_paise = sum(item.line_total_paise for item in bill.lines)

        if isinstance(request, CashCheckoutRequest):
            if request.amount_tendered_paise < total_paise:
                raise CashReceivedTooLowException(
                    message="Amount tendered is less than bill total",
                    details={
                        "bill_total_paise": total_paise,
                        "amount_tendered_paise": request.amount_tendered_paise,
                    },
                )
            amount_tendered = request.amount_tendered_paise
            change_due = amount_tendered - total_paise
            status = "paid"
            upi_conf = None
            upi_ref = None
            credit_date = None
            note = None
        elif isinstance(request, UpiCheckoutRequest):
            amount_tendered = total_paise
            change_due = 0
            status = "paid"
            upi_conf = "manual"
            upi_ref = request.upi_reference.strip()
            credit_date = None
            note = None
        elif isinstance(request, CreditCheckoutRequest):
            if customer is None:
                raise InvalidCheckoutException("Customer is required for credit checkout")
            if request.credit_due_date is not None:
                kolkata_today = datetime.now(ZoneInfo("Asia/Kolkata")).date()
                if request.credit_due_date < kolkata_today:
                    raise InvalidCreditDueDateException("Credit due date cannot be in the past")
            amount_tendered = 0
            change_due = 0
            status = "outstanding"
            upi_conf = None
            upi_ref = None
            credit_date = request.credit_due_date
            note = request.note
        else:
            raise InvalidCheckoutException("Unsupported checkout method")

        # 5. Lock referenced product rows in ascending UUID order
        required_by_product: dict[uuid.UUID, int] = defaultdict(int)
        for line in bill.lines:
            required_by_product[line.product_id] += line.base_quantity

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

        # 6. Validate stock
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

        # Snapshot product cost
        for line in bill.lines:
            product = prod_map[line.product_id]
            if product.cost_basis_base_quantity is None:
                line.cost_price_paise = None
                line.cost_basis_base_quantity = None
                line.line_cost_total_paise = None
            else:
                line.cost_price_paise = product.cost_price_paise
                line.cost_basis_base_quantity = product.cost_basis_base_quantity
                line.line_cost_total_paise = price_for_base_quantity(
                    base_quantity=line.base_quantity,
                    price_paise=product.cost_price_paise,
                    priced_base_quantity=product.cost_basis_base_quantity,
                )

        # 7. Deduct stock and record ledger entries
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

        # Every product deduction above belongs to one stock change for this store.
        mark_sync_changed(db, tenant.store_id, "stock")

        # 8. Create settlement
        settlement = BillSettlement(
            store_id=tenant.store_id,
            bill_id=bill.id,
            method=request.method,
            status=status,
            amount_due_paise=total_paise,
            amount_tendered_paise=amount_tendered,
            change_due_paise=change_due,
            customer_id=customer.id if customer else None,
            upi_confirmation=upi_conf,
            upi_reference=upi_ref,
            credit_due_date=credit_date,
            note=note,
            recorded_by_user_id=tenant.user_id,
        )
        db.add(settlement)

        # 9. Mark bill completed
        now = utc_now()
        bill.total_paise = total_paise
        bill.status = "completed"
        bill.completed_at = now
        bill.version += 1
        bill.updated_at = now
        await db.flush()

        # Wire in-memory relationships for response serialization
        settlement.customer = customer
        bill.settlement = settlement

        response = _to_bill_response(bill)
        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )

        await flush_sync_changes(db)
        await db.commit()
        return response
