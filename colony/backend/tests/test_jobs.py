import asyncio
import importlib.util
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from typing import Any

import pytest
import pytest_asyncio
from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

import src.files.jobs  # noqa: F401
import src.notifications.jobs  # noqa: F401
from src import main
from src.shared import jobs, runner
from src.shared.database import async_session_factory, engine
from src.shared.jobs import enqueue, job_handler, periodic
from src.shared.models import Job, utc_now
from src.shared.runner import JobRunner, load_handlers, retry_delay

# Taken before the tests below swap the registries for empty ones.
REGISTERED_JOBS = set(jobs.JOB_HANDLERS)
REGISTERED_PERIODIC = {name: every for name, (every, _) in jobs.PERIODIC_HANDLERS.items()}


class Clock:
    def __init__(self) -> None:
        self.now = utc_now()
        self.seconds = 0.0

    def __call__(self) -> datetime:
        return self.now

    def monotonic(self) -> float:
        return self.seconds


@pytest.fixture(autouse=True)
def empty_registries(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(jobs, "JOB_HANDLERS", {})
    monkeypatch.setattr(jobs, "PERIODIC_HANDLERS", {})


@pytest.fixture
def clock() -> Clock:
    return Clock()


def make_runner(clock: Clock | None = None, **options: Any) -> JobRunner:
    if clock is not None:
        options |= {"clock": clock, "monotonic": clock.monotonic}
    return JobRunner(engine, async_session_factory, **options)


@pytest_asyncio.fixture
async def running() -> AsyncIterator[list[JobRunner]]:
    started: list[JobRunner] = []
    yield started
    for one in started:
        await one.stop()


async def queue(db: AsyncSession, kind: str, **payload: Any) -> None:
    enqueue(db, kind, payload, run_after=utc_now() - timedelta(seconds=1))
    await db.commit()


async def the_job(db: AsyncSession) -> Job:
    return (await db.scalars(select(Job).execution_options(populate_existing=True))).one()


async def test_a_due_job_runs_once_and_is_finished(db: AsyncSession) -> None:
    seen: list[dict[str, Any]] = []

    @job_handler("hello")
    async def hello(session: AsyncSession, payload: dict[str, Any]) -> None:
        seen.append(payload)

    await queue(db, "hello", n=1)
    one = make_runner()
    assert await one.run_next() is True
    assert await one.run_next() is False
    assert seen == [{"n": 1}]
    job = await the_job(db)
    assert job.finished_at is not None
    assert (job.attempts, job.locked_until, job.last_error) == (1, None, None)


async def test_a_job_for_later_waits(db: AsyncSession, clock: Clock) -> None:
    @job_handler("later")
    async def later(session: AsyncSession, payload: dict[str, Any]) -> None:
        pass

    enqueue(db, "later", {}, run_after=clock.now + timedelta(minutes=5))
    await db.commit()
    one = make_runner(clock)
    assert await one.run_next() is False
    clock.now += timedelta(minutes=5, seconds=1)
    assert await one.run_next() is True


async def test_two_runners_never_run_one_job_at_the_same_moment(db: AsyncSession) -> None:
    started, release = asyncio.Event(), asyncio.Event()
    calls = 0

    @job_handler("slow")
    async def slow(session: AsyncSession, payload: dict[str, Any]) -> None:
        nonlocal calls
        calls += 1
        started.set()
        await release.wait()

    await queue(db, "slow")
    first = asyncio.create_task(make_runner().run_next())
    await asyncio.wait_for(started.wait(), 5)
    assert await asyncio.wait_for(make_runner().run_next(), 5) is False
    release.set()
    assert await first is True
    assert calls == 1


async def test_runners_working_together_run_each_job_once(db: AsyncSession) -> None:
    seen: list[int] = []

    @job_handler("count")
    async def count(session: AsyncSession, payload: dict[str, Any]) -> None:
        await asyncio.sleep(0)
        seen.append(payload["n"])

    for n in range(12):
        enqueue(db, "count", {"n": n}, run_after=utc_now() - timedelta(seconds=1))
    await db.commit()

    async def drain(one: JobRunner) -> None:
        while await one.run_next():
            pass

    await asyncio.gather(*(drain(make_runner()) for _ in range(3)))
    assert sorted(seen) == list(range(12))


async def test_a_row_locked_by_another_claim_is_skipped(db: AsyncSession) -> None:
    await queue(db, "any")
    async with async_session_factory() as other:
        await other.scalar(select(Job).with_for_update())
        assert await asyncio.wait_for(make_runner().run_next(), 5) is False


async def test_a_claim_left_by_a_dead_process_is_taken_over(db: AsyncSession, clock: Clock) -> None:
    ran: list[int] = []

    @job_handler("orphan")
    async def orphan(session: AsyncSession, payload: dict[str, Any]) -> None:
        ran.append(1)

    await queue(db, "orphan")
    job = await the_job(db)
    job.attempts, job.locked_until = 1, clock.now + timedelta(minutes=5)
    await db.commit()
    one = make_runner(clock)
    assert await one.run_next() is False
    clock.now += timedelta(minutes=5, seconds=1)
    assert await one.run_next() is True
    assert ran == [1]


async def test_a_job_that_keeps_killing_the_process_is_given_up(db: AsyncSession) -> None:
    ran: list[int] = []

    @job_handler("poison")
    async def poison(session: AsyncSession, payload: dict[str, Any]) -> None:
        ran.append(1)

    await queue(db, "poison")
    job = await the_job(db)
    job.attempts, job.locked_until = 8, utc_now() - timedelta(seconds=1)
    await db.commit()
    assert await make_runner().run_next() is True
    job = await the_job(db)
    assert (ran, job.attempts, job.last_error) == ([], 8, "Abandoned")
    assert job.finished_at is not None


async def test_a_handler_that_hangs_is_stopped_before_its_claim_ends(db: AsyncSession) -> None:
    @job_handler("hang")
    async def hang(session: AsyncSession, payload: dict[str, Any]) -> None:
        await asyncio.Event().wait()

    await queue(db, "hang")
    assert await make_runner(handler_timeout=0.05).run_next() is True
    assert (await the_job(db)).last_error == "TimeoutError"


def test_the_platform_handlers_register_and_the_runner_polls_every_second() -> None:
    assert {"push", "delete_stored_file"} <= REGISTERED_JOBS
    assert REGISTERED_PERIODIC["delete_old_jobs"] == 3600
    assert make_runner()._poll_seconds == 1.0


def test_retry_delays_double_up_to_one_hour() -> None:
    assert [retry_delay(n).total_seconds() for n in (1, 2, 3, 7)] == [20, 40, 80, 1280]
    assert retry_delay(9) == retry_delay(30) == timedelta(hours=1)


async def test_a_failing_job_is_retried_later_then_given_up(db: AsyncSession, clock: Clock) -> None:
    @job_handler("boom")
    async def boom(session: AsyncSession, payload: dict[str, Any]) -> None:
        session.add(Job(kind="half-done", payload={}, run_after=datetime(2100, 1, 1, tzinfo=UTC)))
        await session.flush()
        raise ValueError("token abc123 must not be stored")

    await queue(db, "boom")
    one = make_runner(clock)
    for attempt in range(1, 8):
        assert await one.run_next() is True
        job = await the_job(db)  # also proves the handler's writes were rolled back
        assert (job.attempts, job.finished_at, job.last_error) == (attempt, None, "ValueError")
        assert job.run_after == clock.now + retry_delay(attempt)
        clock.now = job.run_after - timedelta(seconds=1)
        assert await one.run_next() is False
        clock.now = job.run_after
    assert await one.run_next() is True
    job = await the_job(db)
    assert (job.attempts, job.last_error) == (8, "ValueError")
    assert job.finished_at is not None
    clock.now += timedelta(days=1)
    assert await one.run_next() is False


async def test_a_database_error_in_a_handler_is_recorded(db: AsyncSession) -> None:
    @job_handler("bad-sql")
    async def bad_sql(session: AsyncSession, payload: dict[str, Any]) -> None:
        await session.execute(text("SELECT nothing FROM nowhere"))

    await queue(db, "bad-sql")
    assert await make_runner().run_next() is True
    assert (await the_job(db)).last_error == "ProgrammingError"


async def test_a_job_without_a_handler_is_kept_for_later(db: AsyncSession) -> None:
    await queue(db, "nobody")
    assert await make_runner().run_next() is True
    job = await the_job(db)
    assert (job.finished_at, job.last_error) == (None, "UnknownJobKind")


async def test_a_failing_handler_does_not_stop_the_loop(
    db: AsyncSession, running: list[JobRunner]
) -> None:
    done = asyncio.Event()

    @job_handler("boom")
    async def boom(session: AsyncSession, payload: dict[str, Any]) -> None:
        raise RuntimeError

    @job_handler("fine")
    async def fine(session: AsyncSession, payload: dict[str, Any]) -> None:
        done.set()

    await queue(db, "boom")
    await queue(db, "fine")
    one = make_runner()
    running.append(one)
    one.start()
    await asyncio.wait_for(done.wait(), 5)


async def test_a_database_outage_does_not_stop_the_loop(
    db: AsyncSession, running: list[JobRunner], monkeypatch: pytest.MonkeyPatch
) -> None:
    done = asyncio.Event()

    @job_handler("fine")
    async def fine(session: AsyncSession, payload: dict[str, Any]) -> None:
        done.set()

    one = make_runner(poll_seconds=0.01)
    real = one.run_next
    failures = 0

    async def flaky() -> bool:
        nonlocal failures
        if not failures:
            failures += 1
            raise OSError
        return await real()

    monkeypatch.setattr(one, "run_next", flaky)
    await queue(db, "fine")
    running.append(one)
    one.start()
    await asyncio.wait_for(done.wait(), 5)


async def test_a_commit_wakes_the_runner_at_once(
    db: AsyncSession, running: list[JobRunner]
) -> None:
    done = asyncio.Event()

    @job_handler("now")
    async def now(session: AsyncSession, payload: dict[str, Any]) -> None:
        done.set()

    one = make_runner(poll_seconds=600)
    running.append(one)
    one.start()
    await asyncio.wait_for(one.idle.wait(), 5)
    enqueue(db, "now", {})
    await db.commit()
    await asyncio.wait_for(done.wait(), 5)


async def test_only_the_outer_commit_of_a_queued_job_wakes(db: AsyncSession) -> None:
    woken: list[int] = []
    remove = jobs.on_jobs_committed(lambda: woken.append(1))
    try:
        await db.commit()
        async with db.begin_nested():
            enqueue(db, "x", {})
        await asyncio.sleep(0)
        assert woken == []
        await db.commit()
        await asyncio.sleep(0)
        assert woken == [1]
        await db.commit()
        await asyncio.sleep(0)
        assert woken == [1]
    finally:
        remove()


async def test_shutdown_lets_the_current_job_finish(db: AsyncSession) -> None:
    started, release = asyncio.Event(), asyncio.Event()

    @job_handler("slow")
    async def slow(session: AsyncSession, payload: dict[str, Any]) -> None:
        started.set()
        await release.wait()

    await queue(db, "slow")
    one = make_runner()
    one.start()
    await asyncio.wait_for(started.wait(), 5)
    stopping = asyncio.create_task(one.stop())
    await asyncio.sleep(0.05)
    assert not stopping.done()
    release.set()
    await asyncio.wait_for(stopping, 5)
    assert (await the_job(db)).finished_at is not None


async def test_shutdown_stops_waiting_after_its_limit(db: AsyncSession) -> None:
    started = asyncio.Event()

    @job_handler("stuck")
    async def stuck(session: AsyncSession, payload: dict[str, Any]) -> None:
        started.set()
        await asyncio.Event().wait()

    await queue(db, "stuck")
    one = make_runner(shutdown_seconds=0.05)
    assert JobRunner(engine, async_session_factory).shutdown_seconds == 10
    one.start()
    await asyncio.wait_for(started.wait(), 5)
    await asyncio.wait_for(one.stop(), 5)
    assert (await the_job(db)).finished_at is None


async def test_periodic_handlers_run_on_their_interval_and_commit(
    db: AsyncSession, clock: Clock
) -> None:
    runs: list[int] = []

    @periodic("tick", every_seconds=60)
    async def tick(session: AsyncSession) -> None:
        runs.append(1)
        session.add(Job(kind="from-tick", payload={}))

    one = make_runner(clock)
    await one.run_due_periodic()
    await one.run_due_periodic()
    clock.seconds = 59
    await one.run_due_periodic()
    assert len(runs) == 1
    clock.seconds = 60
    await one.run_due_periodic()
    assert len(runs) == 2
    assert len((await db.scalars(select(Job))).all()) == 2


async def test_a_periodic_handler_runs_in_one_place_at_a_time() -> None:
    started, release = asyncio.Event(), asyncio.Event()
    runs: list[int] = []

    @periodic("alone", every_seconds=60)
    async def alone(session: AsyncSession) -> None:
        runs.append(1)
        await session.commit()  # committing part way must not give up the lock
        started.set()
        await release.wait()

    first = asyncio.create_task(make_runner().run_due_periodic())
    await asyncio.wait_for(started.wait(), 5)
    await asyncio.wait_for(make_runner().run_due_periodic(), 5)
    assert len(runs) == 1
    release.set()
    await first
    await make_runner().run_due_periodic()
    assert len(runs) == 2


async def test_a_failing_periodic_handler_does_not_block_the_others() -> None:
    runs: list[int] = []

    @periodic("broken", every_seconds=60)
    async def broken(session: AsyncSession) -> None:
        raise RuntimeError

    @periodic("works", every_seconds=60)
    async def works(session: AsyncSession) -> None:
        runs.append(1)

    await make_runner().run_due_periodic()
    assert runs == [1]


async def test_old_finished_jobs_are_deleted(db: AsyncSession) -> None:
    now = utc_now()
    for name, finished in (
        ("old", now - timedelta(days=7, minutes=1)),
        ("recent", now - timedelta(days=6)),
        ("waiting", None),
    ):
        db.add(
            Job(kind=name, payload={}, finished_at=finished, created_at=now - timedelta(days=30))
        )
    await db.commit()
    await runner.delete_old_jobs(db)
    await db.commit()
    assert sorted(await db.scalars(select(Job.kind))) == ["recent", "waiting"]


def test_handler_modules_are_loaded_and_missing_ones_skipped(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    imported: list[str] = []
    monkeypatch.setattr(importlib, "import_module", imported.append)
    real = importlib.util.find_spec
    monkeypatch.setattr(
        importlib.util,
        "find_spec",
        lambda name: None if name == "src.requests.auto_close" else real("src.shared.jobs"),
    )
    load_handlers()
    assert imported == ["src.files.jobs", "src.notifications.jobs", "src.gate.retention"]


@pytest.mark.parametrize("enabled", [True, False])
async def test_the_app_starts_the_runner_only_when_asked(
    monkeypatch: pytest.MonkeyPatch, enabled: bool
) -> None:
    calls: list[str] = []

    class Spy:
        def __init__(self, *args: object) -> None:
            pass

        def start(self) -> None:
            calls.append("start")

        async def stop(self) -> None:
            calls.append("stop")

    monkeypatch.setattr(main, "JobRunner", Spy)
    monkeypatch.setattr(main.settings, "RUN_BACKGROUND_JOBS", enabled)
    async with main.app.router.lifespan_context(main.app):
        assert calls == (["start"] if enabled else [])
    assert calls == (["start", "stop"] if enabled else [])
