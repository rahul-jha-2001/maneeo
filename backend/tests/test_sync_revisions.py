import asyncio
import uuid
from collections.abc import Iterator

import psycopg
import pytest
from sqlalchemy import delete, func, select, text
from sqlalchemy.exc import IntegrityError

from src.shared.database import async_session_factory
from src.stores.models import Store
from src.sync.models import StoreSyncState
from src.sync.revisions import flush_sync_changes, mark_sync_changed
from tests.test_migrations import MigrationDatabase

# Head revision immediately before `store_sync_states` is introduced.
_PRIOR_REVISION = "a1b2c3d4e5f6"
_REVISION_COLUMNS = ("catalog_revision", "stock_revision", "embedding_revision")
_ADMIN_URL = "postgresql://postgres:postgres@localhost:5434/postgres"


@pytest.fixture
def migration_db() -> Iterator[MigrationDatabase]:
    """Ephemeral database used to exercise the migration's store backfill."""
    db_name = f"retail_mig_{uuid.uuid4().hex[:12]}"
    with psycopg.connect(_ADMIN_URL, autocommit=True) as conn:
        with conn.cursor() as cur:
            cur.execute(f"CREATE DATABASE {db_name}")

    mig_db = MigrationDatabase(
        name=db_name,
        url=f"postgresql://postgres:postgres@localhost:5434/{db_name}",
    )
    try:
        yield mig_db
    finally:
        with psycopg.connect(_ADMIN_URL, autocommit=True) as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT pg_terminate_backend(pid) "
                    f"FROM pg_stat_activity WHERE datname = '{db_name}'"
                )
                cur.execute(f"DROP DATABASE IF EXISTS {db_name}")


def _store(join_code: str) -> Store:
    return Store(
        name=f"Sync Store {join_code}",
        currency_code="INR",
        store_type="general_retail",
        join_code=join_code,
    )


async def _commit_store(join_code: str, *, with_state: bool) -> uuid.UUID:
    """Commit a store, optionally with its revision-1 sync state row."""
    async with async_session_factory() as session:
        store = _store(join_code)
        session.add(store)
        await session.flush()
        store_id = store.id
        if with_state:
            session.add(StoreSyncState(store_id=store_id))
        await session.commit()
    return store_id


async def _revisions(store_id: uuid.UUID) -> tuple[int, int, int]:
    async with async_session_factory() as session:
        state = await session.scalar(
            select(StoreSyncState).where(StoreSyncState.store_id == store_id)
        )
    assert state is not None
    return state.catalog_revision, state.stock_revision, state.embedding_revision


def test_existing_stores_are_backfilled_with_revision_one(
    migration_db: MigrationDatabase,
) -> None:
    prior = migration_db.run_alembic("upgrade", _PRIOR_REVISION)
    assert prior.returncode == 0, prior.stderr

    store_ids = [uuid.uuid4() for _ in range(3)]
    for index, store_id in enumerate(store_ids):
        migration_db.execute(
            "INSERT INTO stores (id, name, currency_code, join_code, store_type, "
            "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, now(), now())",
            (store_id, f"Existing Store {index}", "INR", f"SYNC{index:02d}", "general_retail"),
        )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr

    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT store_id, catalog_revision, stock_revision, embedding_revision "
                "FROM store_sync_states"
            )
            rows = cur.fetchall()

    assert len(rows) == len(store_ids)
    assert {row[0] for row in rows} == set(store_ids)
    for _store_id, catalog_revision, stock_revision, embedding_revision in rows:
        assert (catalog_revision, stock_revision, embedding_revision) == (1, 1, 1)


@pytest.mark.asyncio
async def test_new_store_can_own_one_sync_state_row() -> None:
    async with async_session_factory() as session:
        store = _store("SYNCA1")
        session.add(store)
        await session.flush()
        store_id = store.id

        session.add(StoreSyncState(store_id=store_id))
        await session.commit()

    async with async_session_factory() as session:
        states = (
            (
                await session.execute(
                    select(StoreSyncState).where(StoreSyncState.store_id == store_id)
                )
            )
            .scalars()
            .all()
        )

    assert len(states) == 1
    state = states[0]
    assert state.catalog_revision == 1
    assert state.stock_revision == 1
    assert state.embedding_revision == 1
    assert state.updated_at is not None

    async with async_session_factory() as session:
        await session.execute(delete(Store).where(Store.id == store_id))
        await session.commit()

    async with async_session_factory() as session:
        remaining = await session.scalar(
            select(func.count())
            .select_from(StoreSyncState)
            .where(StoreSyncState.store_id == store_id)
        )

    assert remaining == 0


@pytest.mark.asyncio
async def test_sync_revisions_reject_non_positive_values() -> None:
    async with async_session_factory() as session:
        store = _store("SYNCB1")
        session.add(store)
        await session.flush()
        store_id = store.id

        session.add(StoreSyncState(store_id=store_id))
        await session.commit()

    for column in _REVISION_COLUMNS:
        for value in (0, -1):
            async with async_session_factory() as session:
                with pytest.raises(IntegrityError):
                    await session.execute(
                        text(
                            f"UPDATE store_sync_states SET {column} = :value "
                            "WHERE store_id = :store_id"
                        ),
                        {"value": value, "store_id": store_id},
                    )
                    await session.commit()


@pytest.mark.asyncio
async def test_repeated_marks_coalesce_before_commit() -> None:
    store_id = await _commit_store("SYNCC1", with_state=True)

    async with async_session_factory() as session:
        mark_sync_changed(session, store_id, "stock")
        mark_sync_changed(session, store_id, "stock")
        mark_sync_changed(session, store_id, "stock")
        await flush_sync_changes(session)
        await session.commit()

    assert await _revisions(store_id) == (1, 2, 1)


@pytest.mark.asyncio
async def test_rollback_does_not_advance_revision() -> None:
    store_id = await _commit_store("SYNCC2", with_state=True)

    async with async_session_factory() as session:
        mark_sync_changed(session, store_id, "catalog", "stock", "embeddings")
        await flush_sync_changes(session)
        await session.rollback()

    assert await _revisions(store_id) == (1, 1, 1)


@pytest.mark.asyncio
async def test_concurrent_transactions_do_not_lose_increments() -> None:
    store_id = await _commit_store("SYNCC3", with_state=True)

    async with async_session_factory() as first, async_session_factory() as second:
        mark_sync_changed(first, store_id, "catalog")
        await flush_sync_changes(first)

        mark_sync_changed(second, store_id, "catalog")
        second_flush = asyncio.create_task(flush_sync_changes(second))
        await asyncio.sleep(0.1)

        await first.commit()
        await second_flush
        await second.commit()

    assert await _revisions(store_id) == (3, 1, 1)


@pytest.mark.asyncio
async def test_flush_creates_missing_state_row_defensively() -> None:
    store_id = await _commit_store("SYNCC4", with_state=False)

    async with async_session_factory() as session:
        mark_sync_changed(session, store_id, "embeddings")
        await flush_sync_changes(session)
        await session.commit()

    assert await _revisions(store_id) == (1, 1, 2)
