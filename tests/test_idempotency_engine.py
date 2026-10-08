import asyncio
import uuid
from dataclasses import dataclass

import pytest
from sqlalchemy import func, select

from src.shared.database import async_session_factory
from src.shared.errors import IdempotencyConflictException
from src.shared.idempotency import IdempotencyClaim, ScopedIdempotency
from src.shared.idempotency_models import IdempotencyRecord


@dataclass
class RollbackResult:
    key: uuid.UUID
    waiter: IdempotencyClaim


class IdempotencyHarness:
    async def count_records(self, key: uuid.UUID) -> int:
        async with async_session_factory() as session:
            count = await session.scalar(
                select(func.count(IdempotencyRecord.id)).where(
                    IdempotencyRecord.idempotency_key == key
                )
            )
            return int(count or 0)

    async def commit_response(
        self,
        key: uuid.UUID,
        request_hash: str,
        response_body: str,
        response_code: int = 200,
    ) -> IdempotencyClaim:
        async with async_session_factory() as session:
            claim = await ScopedIdempotency.claim(
                db=session,
                scope_type="test",
                scope_id="harness",
                http_method="POST",
                route_template="/test",
                idempotency_key=key,
                request_hash=request_hash,
            )
            assert claim.is_owner is True
            await ScopedIdempotency.complete(
                db=session,
                claim=claim,
                response_code=response_code,
                response_body=response_body,
            )
            await session.commit()
            return claim

    async def claim(self, key: uuid.UUID, request_hash: str) -> IdempotencyClaim:
        async with async_session_factory() as session:
            return await ScopedIdempotency.claim(
                db=session,
                scope_type="test",
                scope_id="harness",
                http_method="POST",
                route_template="/test",
                idempotency_key=key,
                request_hash=request_hash,
            )

    async def run_same_key_pair(
        self,
        key: uuid.UUID,
        request_hash: str,
        response_body: str,
        release_event: asyncio.Event,
    ) -> tuple[IdempotencyClaim, IdempotencyClaim]:
        async def task1() -> IdempotencyClaim:
            async with async_session_factory() as session:
                claim = await ScopedIdempotency.claim(
                    db=session,
                    scope_type="test",
                    scope_id="harness",
                    http_method="POST",
                    route_template="/test",
                    idempotency_key=key,
                    request_hash=request_hash,
                )
                assert claim.is_owner is True
                await release_event.wait()
                await ScopedIdempotency.complete(
                    db=session,
                    claim=claim,
                    response_code=200,
                    response_body=response_body,
                )
                await session.commit()
                return claim

        async def task2() -> IdempotencyClaim:
            # Short sleep to ensure task1 claims first
            await asyncio.sleep(0.05)
            async with async_session_factory() as session:
                claim = await ScopedIdempotency.claim(
                    db=session,
                    scope_type="test",
                    scope_id="harness",
                    http_method="POST",
                    route_template="/test",
                    idempotency_key=key,
                    request_hash=request_hash,
                )
                return claim

        t1 = asyncio.create_task(task1())
        t2 = asyncio.create_task(task2())

        # Let task2 start and block on task1
        await asyncio.sleep(0.1)
        release_event.set()
        c1, c2 = await asyncio.gather(t1, t2)
        return c1, c2

    async def run_rollback_then_waiter(
        self,
        key: uuid.UUID,
        request_hash: str,
    ) -> RollbackResult:
        started_event = asyncio.Event()

        async def task_winner_rolls_back() -> None:
            async with async_session_factory() as session:
                claim = await ScopedIdempotency.claim(
                    db=session,
                    scope_type="test",
                    scope_id="harness",
                    http_method="POST",
                    route_template="/test",
                    idempotency_key=key,
                    request_hash=request_hash,
                )
                assert claim.is_owner is True
                started_event.set()
                await asyncio.sleep(0.1)
                await session.rollback()

        async def task_waiter() -> IdempotencyClaim:
            await started_event.wait()
            # Give task 1 time to lock row
            await asyncio.sleep(0.02)
            async with async_session_factory() as session:
                claim = await ScopedIdempotency.claim(
                    db=session,
                    scope_type="test",
                    scope_id="harness",
                    http_method="POST",
                    route_template="/test",
                    idempotency_key=key,
                    request_hash=request_hash,
                )
                await ScopedIdempotency.complete(
                    db=session,
                    claim=claim,
                    response_code=200,
                    response_body='{"recovered": true}',
                )
                await session.commit()
                return claim

        t1 = asyncio.create_task(task_winner_rolls_back())
        t2 = asyncio.create_task(task_waiter())
        _, waiter_claim = await asyncio.gather(t1, t2)
        return RollbackResult(key=key, waiter=waiter_claim)


@pytest.fixture
def idempotency_harness() -> IdempotencyHarness:
    return IdempotencyHarness()


@pytest.mark.asyncio
async def test_simultaneous_same_key_has_one_owner_and_one_replay(
    idempotency_harness: IdempotencyHarness,
) -> None:
    key = uuid.uuid4()
    release = asyncio.Event()
    first, second = await idempotency_harness.run_same_key_pair(
        key=key,
        request_hash="same-hash",
        response_body='{"result":"winner"}',
        release_event=release,
    )
    assert sorted([first.is_owner, second.is_owner]) == [False, True]
    replay = first if not first.is_owner else second
    assert replay.response_body == '{"result":"winner"}'
    assert await idempotency_harness.count_records(key) == 1


@pytest.mark.asyncio
async def test_winner_rollback_allows_waiter_to_own_claim(
    idempotency_harness: IdempotencyHarness,
) -> None:
    result = await idempotency_harness.run_rollback_then_waiter(uuid.uuid4(), "same-hash")
    assert result.waiter.is_owner is True
    assert await idempotency_harness.count_records(result.key) == 1


@pytest.mark.asyncio
async def test_same_key_different_hash_is_conflict(
    idempotency_harness: IdempotencyHarness,
) -> None:
    key = uuid.uuid4()
    await idempotency_harness.commit_response(key, "hash-a", '{"ok":true}')
    with pytest.raises(IdempotencyConflictException):
        await idempotency_harness.claim(key, "hash-b")
