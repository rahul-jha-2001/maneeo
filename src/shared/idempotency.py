import hashlib
import json
import uuid
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.errors import IdempotencyConflictException
from src.shared.idempotency_models import IdempotencyRecord


def canonical_hash(payload: Any) -> str:
    if isinstance(payload, bytes):
        raw = payload
    elif isinstance(payload, str):
        raw = payload.encode("utf-8")
    else:
        raw = json.dumps(payload, sort_keys=True, default=str).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


class ScopedIdempotency:
    @staticmethod
    async def check(
        db: AsyncSession,
        scope_type: str,
        scope_id: str,
        http_method: str,
        route_template: str,
        idempotency_key: uuid.UUID,
        request_hash: str,
    ) -> str | None:
        rec = await db.scalar(
            select(IdempotencyRecord).where(
                IdempotencyRecord.scope_type == scope_type,
                IdempotencyRecord.scope_id == scope_id,
                IdempotencyRecord.http_method == http_method,
                IdempotencyRecord.route_template == route_template,
                IdempotencyRecord.idempotency_key == idempotency_key,
            )
        )
        if rec is not None:
            if rec.request_hash != request_hash:
                raise IdempotencyConflictException()
            return rec.response_body
        return None

    @staticmethod
    def record(
        db: AsyncSession,
        scope_type: str,
        scope_id: str,
        http_method: str,
        route_template: str,
        idempotency_key: uuid.UUID,
        request_hash: str,
        response_code: int,
        response_body: str,
        user_id: uuid.UUID | None = None,
        store_id: uuid.UUID | None = None,
    ) -> None:
        rec = IdempotencyRecord(
            scope_type=scope_type,
            scope_id=scope_id,
            user_id=user_id,
            store_id=store_id,
            http_method=http_method,
            route_template=route_template,
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            response_code=response_code,
            response_body=response_body,
        )
        db.add(rec)
