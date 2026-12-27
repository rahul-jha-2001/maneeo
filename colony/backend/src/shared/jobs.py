"""Background work. Save jobs with the change that caused them; run them after commit."""

import asyncio
from collections.abc import Awaitable, Callable
from datetime import datetime
from typing import Any

from sqlalchemy import event
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import Session

from src.shared.models import Job, utc_now

JobHandler = Callable[[AsyncSession, dict[str, Any]], Awaitable[None]]
PeriodicHandler = Callable[[AsyncSession], Awaitable[None]]

JOB_HANDLERS: dict[str, JobHandler] = {}
PERIODIC_HANDLERS: dict[str, tuple[float, PeriodicHandler]] = {}

_QUEUED = "colony_jobs_queued"
_listeners: set[tuple[asyncio.AbstractEventLoop, Callable[[], None]]] = set()


def enqueue(
    db: AsyncSession, kind: str, payload: dict[str, Any], *, run_after: datetime | None = None
) -> None:
    """Add a job to the current transaction. The payload must be JSON-friendly."""
    db.add(Job(kind=kind, payload=payload, run_after=run_after or utc_now()))
    db.info[_QUEUED] = True


def on_jobs_committed(callback: Callable[[], None]) -> Callable[[], None]:
    """Call ``callback`` on this event loop after a commit that queued a job.

    Returns the function that stops the calls.
    """
    entry = (asyncio.get_running_loop(), callback)
    _listeners.add(entry)
    return lambda: _listeners.discard(entry)


@event.listens_for(Session, "after_commit")
def _announce_queued_jobs(session: Session) -> None:
    # Releasing a savepoint also lands here; the jobs are not visible to others yet.
    if session.in_nested_transaction() or not session.info.pop(_QUEUED, False):
        return
    for loop, callback in tuple(_listeners):
        if not loop.is_closed():
            loop.call_soon_threadsafe(callback)


def job_handler(kind: str) -> Callable[[JobHandler], JobHandler]:
    """Register the function for a job kind. It may run twice, so it must be repeatable.

    The runner commits after the handler returns, and retries if it raises.
    """

    def register(handler: JobHandler) -> JobHandler:
        JOB_HANDLERS[kind] = handler
        return handler

    return register


def periodic(name: str, *, every_seconds: float) -> Callable[[PeriodicHandler], PeriodicHandler]:
    """Register a function the runner calls every ``every_seconds``, then commits."""

    def register(handler: PeriodicHandler) -> PeriodicHandler:
        PERIODIC_HANDLERS[name] = (every_seconds, handler)
        return handler

    return register
