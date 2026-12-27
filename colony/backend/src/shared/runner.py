"""Runs queued and periodic jobs inside the API process. See ``jobs`` for how to add one."""

import asyncio
import importlib
import importlib.util
import time
from collections.abc import Callable
from contextlib import suppress
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any
from uuid import UUID

from sqlalchemy import delete, func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker

from src.shared import jobs
from src.shared.logging import get_logger
from src.shared.models import Job, utc_now

MAX_ATTEMPTS = 8
_MAX_DELAY_SECONDS = 3600
_KEEP_FINISHED = timedelta(days=7)
_HANDLER_MODULES = ("src.files.jobs", "src.notifications.jobs")
# Written by other modules; imported only when they exist.
_OPTIONAL_HANDLER_MODULES = ("src.gate.retention", "src.requests.auto_close")

events = get_logger(__name__)


class UnknownJobKind(Exception):
    pass


@dataclass(frozen=True)
class _Claim:
    id: UUID
    kind: str
    payload: dict[str, Any]
    attempts: int


def load_handlers() -> None:
    """Import the modules whose decorators register handlers."""
    optional = [name for name in _OPTIONAL_HANDLER_MODULES if importlib.util.find_spec(name)]
    for name in (*_HANDLER_MODULES, *optional):
        importlib.import_module(name)


def retry_delay(attempts: int) -> timedelta:
    return timedelta(seconds=min(10 * 2**attempts, _MAX_DELAY_SECONDS))


@jobs.periodic("delete_old_jobs", every_seconds=3600)
async def delete_old_jobs(db: AsyncSession) -> None:
    await db.execute(delete(Job).where(Job.finished_at < utc_now() - _KEEP_FINISHED))


class JobRunner:
    """Several may run at once: a claim is a lease that other runners respect."""

    def __init__(
        self,
        engine: AsyncEngine,
        sessions: async_sessionmaker[AsyncSession],
        *,
        clock: Callable[[], datetime] = utc_now,
        monotonic: Callable[[], float] = time.monotonic,
        poll_seconds: float = 1.0,
        shutdown_seconds: float = 10.0,
        lease: timedelta = timedelta(minutes=5),
        # Must stay well under the lease, or a slow job could be claimed twice.
        handler_timeout: float = 240.0,
    ) -> None:
        self._engine = engine
        self._sessions = sessions
        self._clock = clock
        self._monotonic = monotonic
        self._poll_seconds = poll_seconds
        self.shutdown_seconds = shutdown_seconds
        self._lease = lease
        self._handler_timeout = handler_timeout
        self._periodic_due: dict[str, float] = {}
        self._wake = asyncio.Event()
        self._stopping = asyncio.Event()
        self.idle = asyncio.Event()
        """Set once the job loop has found nothing to do."""
        self._tasks: list[asyncio.Task[None]] = []
        self._unsubscribe: Callable[[], None] | None = None

    def start(self) -> None:
        self._stopping.clear()
        self._unsubscribe = jobs.on_jobs_committed(self._wake.set)
        self._tasks = [
            asyncio.create_task(self._job_loop()),
            asyncio.create_task(self._periodic_loop()),
        ]

    async def stop(self) -> None:
        """Let work in hand finish for a while, then cancel it; its lease expires later."""
        self._stopping.set()
        self._wake.set()
        if self._unsubscribe is not None:
            self._unsubscribe()
        if not self._tasks:
            return
        _, pending = await asyncio.wait(self._tasks, timeout=self.shutdown_seconds)
        for task in pending:
            task.cancel()
        await asyncio.gather(*pending, return_exceptions=True)
        self._tasks = []

    async def run_next(self) -> bool:
        """Claim and run one due job. False when there was none."""
        now = self._clock()
        async with self._sessions() as db:
            job = await db.scalar(
                select(Job)
                .where(
                    Job.finished_at.is_(None),
                    Job.run_after <= now,
                    or_(Job.locked_until.is_(None), Job.locked_until < now),
                )
                .order_by(Job.run_after)
                .limit(1)
                .with_for_update(skip_locked=True)
            )
            if job is None:
                return False
            if job.attempts >= MAX_ATTEMPTS:
                # Every try ended without an answer, so the job takes the process down.
                job.finished_at, job.locked_until, job.last_error = now, None, "Abandoned"
                await db.commit()
                return True
            job.attempts += 1
            job.locked_until = now + self._lease
            await db.commit()
            claim = _Claim(job.id, job.kind, job.payload, job.attempts)
        await self._run(claim)
        return True

    async def run_due_periodic(self) -> None:
        for name, (every_seconds, handler) in list(jobs.PERIODIC_HANDLERS.items()):
            now = self._monotonic()
            due = self._periodic_due.get(name)
            if self._stopping.is_set() or (due is not None and now < due):
                continue
            self._periodic_due[name] = now + every_seconds
            try:
                await self._run_alone(name, handler)
            except Exception as err:
                events.error("periodic.failed", job=name, error=type(err).__name__)

    async def _run_alone(self, name: str, handler: jobs.PeriodicHandler) -> None:
        # The lock lives in its own transaction, so the handler may commit as it goes.
        async with self._engine.connect() as lock, lock.begin():
            key = func.hashtextextended(f"colony:periodic:{name}", 0)
            if await lock.scalar(select(func.pg_try_advisory_xact_lock(key))):
                async with self._sessions() as db:
                    await handler(db)
                    await db.commit()

    async def _run(self, claim: _Claim) -> None:
        try:
            handler = jobs.JOB_HANDLERS.get(claim.kind)
            if handler is None:
                raise UnknownJobKind
            async with self._sessions() as db:
                async with asyncio.timeout(self._handler_timeout):
                    await handler(db, claim.payload)
                await self._record(db, claim, finished_at=self._clock(), last_error=None)
        except Exception as err:
            # The type only: messages can carry tokens or phone numbers.
            error = type(err).__name__
            events.warning("job.failed", kind=claim.kind, attempts=claim.attempts, error=error)
            async with self._sessions() as db:
                if claim.attempts >= MAX_ATTEMPTS:
                    await self._record(db, claim, finished_at=self._clock(), last_error=error)
                else:
                    run_after = self._clock() + retry_delay(claim.attempts)
                    await self._record(db, claim, run_after=run_after, last_error=error)

    async def _record(self, db: AsyncSession, claim: _Claim, **values: Any) -> None:
        await db.execute(
            update(Job)
            .where(Job.id == claim.id, Job.attempts == claim.attempts)
            .values(locked_until=None, **values)
        )
        await db.commit()

    async def _job_loop(self) -> None:
        while not self._stopping.is_set():
            self._wake.clear()
            try:
                ran = await self.run_next()
            except Exception as err:
                events.error("jobs.loop_failed", error=type(err).__name__)
                ran = False
            if ran or self._stopping.is_set():
                continue
            self.idle.set()
            with suppress(TimeoutError):
                await asyncio.wait_for(self._wake.wait(), self._poll_seconds)

    async def _periodic_loop(self) -> None:
        while not self._stopping.is_set():
            await self.run_due_periodic()
            with suppress(TimeoutError):
                await asyncio.wait_for(self._stopping.wait(), self._poll_seconds)
