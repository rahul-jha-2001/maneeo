"""Ordered, idempotent batch synchronization for offline draft operations.

One request is processed inside a single database transaction. Each operation
runs in its own savepoint so an expected business failure can be recorded as a
per-operation receipt without discarding results for unrelated drafts; an
unexpected infrastructure error rolls the whole request back.
"""

import uuid
from datetime import UTC, datetime
from typing import Any, cast

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.draft_commands import DraftCommandContext, DraftCommandService
from src.billing.draft_sync_models import BillDraftOperation
from src.billing.draft_sync_schemas import (
    AddLineOperation,
    CancelOperation,
    ChangeQuantityOperation,
    CreateOperation,
    DraftOperationRequest,
    DraftOperationResult,
    DraftSyncRequest,
    DraftSyncResponse,
    OperationResultBill,
    RemoveLineOperation,
    RenameOperation,
    ResultStatus,
)
from src.billing.models import Bill
from src.shared.errors import AppException, ValidationException
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext

# Each operation type maps to the store permission it requires.
OPERATION_PERMISSION: dict[str, str] = {
    "create": "billing.create",
    "rename": "billing.update",
    "add_line": "billing.update",
    "change_quantity": "billing.update",
    "remove_line": "billing.update",
    "cancel": "billing.cancel",
}

# Failures that describe a server/local divergence rather than invalid input.
_CONFLICT_CODES = frozenset({"version_conflict", "draft_owned_by_another_device"})

_BlockedMap = dict[uuid.UUID, tuple[str, dict[str, Any]]]


def _json_safe(value: Any) -> Any:
    if isinstance(value, dict):
        return {str(key): _json_safe(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [_json_safe(item) for item in value]
    if isinstance(value, (uuid.UUID, datetime)):
        return str(value)
    return value


def _operation_hash(op: DraftOperationRequest) -> str:
    return canonical_request_hash(
        path_params={"bill_id": op.bill_id, "device_id": op.device_id},
        body={
            "type": op.type,
            "device_sequence": op.device_sequence,
            "base_version": op.base_version,
            "payload": op.payload.model_dump(mode="json"),
        },
    )


def _result_bill(bill: Bill) -> OperationResultBill:
    return OperationResultBill(id=bill.id, number=bill.number, version=bill.version)


def _validate_envelope(request: DraftSyncRequest, device_id: uuid.UUID | None) -> None:
    operations = request.operations
    operation_device_ids = {op.device_id for op in operations}
    if len(operation_device_ids) != 1:
        raise ValidationException(
            "All operations must share one device_id",
            code="mixed_device_ids",
        )
    if device_id is not None and next(iter(operation_device_ids)) != device_id:
        raise ValidationException(
            "X-Device-ID must match the operation device_id",
            code="device_id_mismatch",
        )
    sequences = [op.device_sequence for op in operations]
    if any(second <= first for first, second in zip(sequences, sequences[1:], strict=False)):
        raise ValidationException(
            "device_sequence values must be strictly increasing",
            code="non_increasing_device_sequence",
        )


class DraftSyncService:
    @staticmethod
    @traced("DraftSyncService.process_batch")
    async def process_batch(
        db: AsyncSession,
        tenant: TenantContext,
        device_id: uuid.UUID,
        request: DraftSyncRequest,
    ) -> DraftSyncResponse:
        _validate_envelope(request, device_id)
        effective_device_id = request.operations[0].device_id

        blocked: _BlockedMap = {}
        results: list[DraftOperationResult] = []

        try:
            for op in request.operations:
                result = await DraftSyncService._process_operation(
                    db, tenant, effective_device_id, op, blocked
                )
                if isinstance(op, CancelOperation) and result.status == "applied":
                    # A cancelled draft must not accept any later operation in the batch.
                    blocked[op.bill_id] = ("rejected", {"code": "draft_cancelled"})
                elif result.status in ("rejected", "conflict") and result.bill_id not in blocked:
                    blocked[result.bill_id] = (result.status, result.error or {})
                results.append(result)
            await db.commit()
        except Exception:
            await db.rollback()
            raise

        return DraftSyncResponse(
            server_time=datetime.now(UTC).isoformat(),
            results=results,
        )

    @staticmethod
    async def _process_operation(
        db: AsyncSession,
        tenant: TenantContext,
        device_id: uuid.UUID,
        op: DraftOperationRequest,
        blocked: _BlockedMap,
    ) -> DraftOperationResult:
        request_hash = _operation_hash(op)

        existing = await db.scalar(
            select(BillDraftOperation).where(BillDraftOperation.operation_id == op.operation_id)
        )
        if existing is not None:
            return DraftSyncService._replay(existing, request_hash)

        if op.bill_id in blocked:
            blocking_status, blocking_error = blocked[op.bill_id]
            return DraftOperationResult(
                operation_id=op.operation_id,
                status=cast(ResultStatus, blocking_status),
                bill_id=op.bill_id,
                error={
                    "code": "draft_sync_blocked",
                    "details": {"blocking_error": blocking_error.get("code")},
                },
            )

        sequence_owner = await db.scalar(
            select(BillDraftOperation).where(
                BillDraftOperation.device_id == device_id,
                BillDraftOperation.device_sequence == op.device_sequence,
            )
        )
        if sequence_owner is not None:
            # The sequence is already spent by a different operation and cannot be
            # recorded twice, so this rejection is returned without a receipt.
            return DraftOperationResult(
                operation_id=op.operation_id,
                status="rejected",
                bill_id=op.bill_id,
                error={
                    "code": "device_sequence_reused",
                    "details": {"existing_operation_id": str(sequence_owner.operation_id)},
                },
            )

        required_permission = OPERATION_PERMISSION[op.type]
        if required_permission not in tenant.permissions:
            return await DraftSyncService._record_failure(
                db,
                tenant,
                device_id,
                op,
                request_hash,
                status="rejected",
                code="permission_denied",
                details={"required_permission": required_permission},
            )

        return await DraftSyncService._apply_operation(db, tenant, device_id, op, request_hash)

    @staticmethod
    async def _apply_operation(
        db: AsyncSession,
        tenant: TenantContext,
        device_id: uuid.UUID,
        op: DraftOperationRequest,
        request_hash: str,
    ) -> DraftOperationResult:
        ctx = DraftCommandContext(
            store_id=tenant.store_id,
            user_id=tenant.user_id,
            device_id=device_id,
        )
        try:
            async with db.begin_nested():
                bill = await DraftSyncService._dispatch(db, ctx, op)
                result_bill = _result_bill(bill)
                receipt = BillDraftOperation(
                    operation_id=op.operation_id,
                    store_id=tenant.store_id,
                    bill_id=op.bill_id,
                    device_id=device_id,
                    device_sequence=op.device_sequence,
                    operation_type=op.type,
                    base_version=op.base_version,
                    request_hash=request_hash,
                    status="applied",
                    result_version=bill.version,
                    result_body=result_bill.model_dump(mode="json"),
                    error_code=None,
                    error_details=None,
                    occurred_at=op.occurred_at,
                    processed_at=datetime.now(UTC),
                )
                db.add(receipt)
                await db.flush()
        except AppException as exc:
            status: ResultStatus = "conflict" if exc.code in _CONFLICT_CODES else "rejected"
            return await DraftSyncService._record_failure(
                db,
                tenant,
                device_id,
                op,
                request_hash,
                status=status,
                code=exc.code,
                details=exc.details,
            )

        return DraftOperationResult(
            operation_id=op.operation_id,
            status="applied",
            bill_id=op.bill_id,
            server_version=bill.version,
            bill=result_bill,
        )

    @staticmethod
    async def _record_failure(
        db: AsyncSession,
        tenant: TenantContext,
        device_id: uuid.UUID,
        op: DraftOperationRequest,
        request_hash: str,
        *,
        status: ResultStatus,
        code: str,
        details: dict[str, Any],
    ) -> DraftOperationResult:
        # A savepoint failure expires in-memory state; re-read the authoritative
        # row so a conflict can hand the client the server copy.
        bill = await db.scalar(
            select(Bill).where(Bill.id == op.bill_id, Bill.store_id == tenant.store_id)
        )
        result_bill = _result_bill(bill) if bill is not None else None
        safe_details = _json_safe(details)
        error: dict[str, Any] = {"code": code}
        if safe_details:
            error["details"] = safe_details

        receipt = BillDraftOperation(
            operation_id=op.operation_id,
            store_id=tenant.store_id,
            bill_id=op.bill_id,
            device_id=device_id,
            device_sequence=op.device_sequence,
            operation_type=op.type,
            base_version=op.base_version,
            request_hash=request_hash,
            status=status,
            result_version=bill.version if bill is not None else None,
            result_body=result_bill.model_dump(mode="json") if result_bill is not None else None,
            error_code=code,
            error_details=safe_details or None,
            occurred_at=op.occurred_at,
            processed_at=datetime.now(UTC),
        )
        db.add(receipt)
        await db.flush()

        return DraftOperationResult(
            operation_id=op.operation_id,
            status=status,
            bill_id=op.bill_id,
            server_version=receipt.result_version,
            bill=result_bill,
            error=error,
        )

    @staticmethod
    def _replay(existing: BillDraftOperation, request_hash: str) -> DraftOperationResult:
        if existing.request_hash != request_hash:
            return DraftOperationResult(
                operation_id=existing.operation_id,
                status="rejected",
                bill_id=existing.bill_id,
                error={"code": "operation_id_reused"},
            )

        status: ResultStatus = (
            "duplicate" if existing.status == "applied" else cast(ResultStatus, existing.status)
        )
        error: dict[str, Any] | None = None
        if existing.error_code is not None:
            error = {"code": existing.error_code}
            if existing.error_details:
                error["details"] = existing.error_details

        bill = (
            OperationResultBill.model_validate(existing.result_body)
            if existing.result_body
            else None
        )

        return DraftOperationResult(
            operation_id=existing.operation_id,
            status=status,
            bill_id=existing.bill_id,
            server_version=existing.result_version,
            bill=bill,
            error=error,
        )

    @staticmethod
    async def _dispatch(
        db: AsyncSession,
        ctx: DraftCommandContext,
        op: DraftOperationRequest,
    ) -> Bill:
        if isinstance(op, CreateOperation):
            return await DraftCommandService.create(
                db,
                ctx,
                bill_id=op.bill_id,
                display_name=op.payload.display_name,
                device_sequence=op.device_sequence,
            )
        if isinstance(op, RenameOperation):
            return await DraftCommandService.rename(
                db,
                ctx,
                op.bill_id,
                op.payload.display_name,
                op.base_version,
                device_sequence=op.device_sequence,
            )
        if isinstance(op, AddLineOperation):
            return await DraftCommandService.add_line(
                db,
                ctx,
                op.bill_id,
                selling_option_id=op.payload.selling_option_id,
                base_quantity=op.payload.base_quantity,
                expected_version=op.base_version,
                product_id=op.payload.product_id,
                line_id=op.payload.line_id,
                device_sequence=op.device_sequence,
            )
        if isinstance(op, ChangeQuantityOperation):
            return await DraftCommandService.change_quantity(
                db,
                ctx,
                op.bill_id,
                op.payload.line_id,
                op.payload.base_quantity,
                op.base_version,
                device_sequence=op.device_sequence,
            )
        if isinstance(op, RemoveLineOperation):
            return await DraftCommandService.remove_line(
                db,
                ctx,
                op.bill_id,
                op.payload.line_id,
                op.base_version,
                device_sequence=op.device_sequence,
            )
        if isinstance(op, CancelOperation):
            return await DraftCommandService.cancel(
                db,
                ctx,
                op.bill_id,
                op.base_version,
                device_sequence=op.device_sequence,
            )
        raise ValidationException("Unsupported operation type", code="unsupported_operation")
