import hashlib
import json
import uuid
from dataclasses import dataclass
from typing import Any

from sqlalchemy import select, update
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.errors import IdempotencyConflictException, IdempotencyIncompleteException
from src.shared.idempotency_models import IdempotencyRecord
from src.shared.observability.tracing import traced


@dataclass(frozen=True)
class IdempotencyClaim:
    record_id: uuid.UUID
    is_owner: bool
    response_code: int | None = None
    response_body: str | None = None


def canonical_hash(payload: Any) -> str:
    """Legacy helper maintained during transition to canonical_request_hash."""
    if isinstance(payload, bytes):
        raw = payload
    elif isinstance(payload, str):
        raw = payload.encode("utf-8")
    else:
        raw = json.dumps(payload, sort_keys=True, default=str).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


class ScopedIdempotency:
    @staticmethod
    @traced("ScopedIdempotency.claim")
    async def claim(
        db: AsyncSession,
        scope_type: str,
        scope_id: str,
        http_method: str,
        route_template: str,
        idempotency_key: uuid.UUID,
        request_hash: str,
        user_id: uuid.UUID | None = None,
        store_id: uuid.UUID | None = None,
    ) -> IdempotencyClaim:
        stmt = (
            insert(IdempotencyRecord)
            .values(
                id=uuid.uuid4(),
                scope_type=scope_type,
                scope_id=scope_id,
                user_id=user_id,
                store_id=store_id,
                http_method=http_method,
                route_template=route_template,
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                status="in_progress",
            )
            .on_conflict_do_nothing(
                constraint="uq_idempotency_scoped_key",
            )
            .returning(IdempotencyRecord.id)
        )

        for _ in range(2):
            inserted_id = await db.scalar(stmt)
            if inserted_id is not None:
                return IdempotencyClaim(
                    record_id=inserted_id,
                    is_owner=True,
                )

            existing = await db.scalar(
                select(IdempotencyRecord).where(
                    IdempotencyRecord.scope_type == scope_type,
                    IdempotencyRecord.scope_id == scope_id,
                    IdempotencyRecord.http_method == http_method,
                    IdempotencyRecord.route_template == route_template,
                    IdempotencyRecord.idempotency_key == idempotency_key,
                )
            )
            if existing is not None:
                if existing.request_hash != request_hash:
                    raise IdempotencyConflictException()
                if existing.status != "completed":
                    raise IdempotencyIncompleteException()
                return IdempotencyClaim(
                    record_id=existing.id,
                    is_owner=False,
                    response_code=existing.response_code,
                    response_body=existing.response_body,
                )

        raise IdempotencyIncompleteException()

    @staticmethod
    @traced("ScopedIdempotency.complete")
    async def complete(
        db: AsyncSession,
        claim: IdempotencyClaim,
        response_code: int,
        response_body: str,
        user_id: uuid.UUID | None = None,
        store_id: uuid.UUID | None = None,
    ) -> None:
        values: dict[str, Any] = {
            "status": "completed",
            "response_code": response_code,
            "response_body": response_body,
        }
        if user_id is not None:
            values["user_id"] = user_id
        if store_id is not None:
            values["store_id"] = store_id
        await db.execute(
            update(IdempotencyRecord)
            .where(IdempotencyRecord.id == claim.record_id)
            .values(**values)
        )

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
            if rec.status == "completed":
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
            status="completed",
            response_code=response_code,
            response_body=response_body,
        )
        db.add(rec)
