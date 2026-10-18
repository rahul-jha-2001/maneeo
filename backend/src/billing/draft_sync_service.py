"""Ordered, idempotent batch synchronization for offline draft operations."""

import uuid
from datetime import datetime, timezone

from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.draft_sync_schemas import DraftOperationResult, DraftSyncRequest, DraftSyncResponse
from src.shared.models import utc_now


class DraftSyncService:
    @staticmethod
    async def process_batch(
        db: AsyncSession,
        tenant,
        device_id: uuid.UUID,
        request: DraftSyncRequest,
    ) -> DraftSyncResponse:
        # Placeholder orchestration: full command extraction is pending.
        # Returns empty-ish response to keep contract shape.
        results: list[DraftOperationResult] = []
        for op in request.operations:
            results.append(
                DraftOperationResult(
                    operation_id=op.operation_id,
                    status="rejected",
                    bill_id=op.bill_id,
                    error={"code": "not_implemented"},
                )
            )
        return DraftSyncResponse(server_time=utc_now().isoformat(), results=results)
