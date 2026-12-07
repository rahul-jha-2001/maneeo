import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillSettlement
from src.billing.payment_step import record_settlement, validate_settlement
from src.billing.schemas import (
    BillResponse,
    CheckoutRequest,
    UpiCheckoutRequest,
)
from src.billing.service import _to_bill_response
from src.billing.stock_step import deduct_stock_for_bill
from src.customers.service import CustomerService
from src.payments.models import StorePaymentProfile
from src.shared.errors import (
    BillNotDraftException,
    DraftNotSynchronizedException,
    DraftOwnedByAnotherUserException,
    EmptyBillException,
    NotFoundException,
    UpiNotConfiguredException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.stores.models import Store
from src.sync.revisions import flush_sync_changes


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

        # 2. Method-specific preconditions. Load the UPI profile once and hand it
        # to validate_settlement so a UPI checkout queries it only once.
        payment_profile = None
        if isinstance(request, UpiCheckoutRequest):
            payment_profile = await db.scalar(
                select(StorePaymentProfile).where(StorePaymentProfile.store_id == tenant.store_id)
            )
            if (
                not payment_profile
                or not payment_profile.upi_vpa
                or not payment_profile.upi_payee_name
            ):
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

        # 4. Method validations, before any stock change
        total_paise = sum(item.line_total_paise for item in bill.lines)
        await validate_settlement(
            db,
            store_id=tenant.store_id,
            request=request,
            total_paise=total_paise,
            customer=customer,
            payment_profile=payment_profile,
        )

        # 5. Deduct stock and record ledger entries
        stock_policy = await db.scalar(
            select(Store.stock_policy).where(Store.id == tenant.store_id)
        )
        if stock_policy is None:
            raise NotFoundException("Store not found")
        await deduct_stock_for_bill(
            db,
            store_id=tenant.store_id,
            actor_user_id=tenant.user_id,
            bill=bill,
            allow_negative=stock_policy != "block",
        )

        # 6. Create settlement and mark bill completed
        await record_settlement(
            db,
            store_id=tenant.store_id,
            actor_user_id=tenant.user_id,
            bill=bill,
            request=request,
            customer=customer,
            total_paise=total_paise,
        )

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
