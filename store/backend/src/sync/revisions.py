"""Transaction-aware dataset revision marking.

Domain services call :func:`mark_sync_changed` as they mutate data and then
:func:`flush_sync_changes` immediately before their own commit. Marking is
synchronous and transaction-local: it only records ``(store_id, dataset)``
pairs on the session. Flushing issues one atomic increment statement per
distinct store, so any number of marks for the same dataset inside a single
transaction advance its revision by exactly one.

The helpers never commit. Durability, rollback, and concurrency are owned by
the caller's surrounding transaction.
"""

import uuid
from typing import Any, Literal, cast

from sqlalchemy import func, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.sync.models import StoreSyncState

SyncDataset = Literal["catalog", "stock", "embeddings"]

_PENDING_KEY = "sync_pending_revisions"

_REVISION_COLUMNS: dict[SyncDataset, str] = {
    "catalog": "catalog_revision",
    "stock": "stock_revision",
    "embeddings": "embedding_revision",
}

_REVISION_ATTRIBUTES: dict[SyncDataset, Any] = {
    "catalog": StoreSyncState.catalog_revision,
    "stock": StoreSyncState.stock_revision,
    "embeddings": StoreSyncState.embedding_revision,
}


def _pending(db: AsyncSession) -> set[tuple[uuid.UUID, SyncDataset]]:
    """Return the session-local set of pending ``(store_id, dataset)`` pairs."""
    pending = db.info.get(_PENDING_KEY)
    if pending is None:
        pending = set()
        db.info[_PENDING_KEY] = pending
    return cast(set[tuple[uuid.UUID, SyncDataset]], pending)


def mark_sync_changed(
    db: AsyncSession,
    store_id: uuid.UUID,
    *datasets: SyncDataset,
) -> None:
    """Record that ``datasets`` changed for ``store_id`` in this transaction.

    Repeated marks for the same pair coalesce into a single revision bump.
    """
    pending = _pending(db)
    for dataset in datasets:
        pending.add((store_id, dataset))


async def flush_sync_changes(db: AsyncSession) -> None:
    """Apply one atomic increment per store for every pending dataset mark.

    A missing ``store_sync_states`` row is created defensively at revision ``1``
    before the increment, so a store without a state row still advances.
    Pending marks are cleared only after every statement has executed
    successfully; the caller still owns the commit.
    """
    pending = _pending(db)
    if not pending:
        return

    datasets_by_store: dict[uuid.UUID, set[SyncDataset]] = {}
    for store_id, dataset in pending:
        datasets_by_store.setdefault(store_id, set()).add(dataset)

    for store_id, datasets in datasets_by_store.items():
        await db.execute(
            pg_insert(StoreSyncState)
            .values(store_id=store_id)
            .on_conflict_do_nothing(index_elements=["store_id"])
        )

        values: dict[str, Any] = {"updated_at": func.now()}
        for dataset in datasets:
            values[_REVISION_COLUMNS[dataset]] = _REVISION_ATTRIBUTES[dataset] + 1

        await db.execute(
            update(StoreSyncState).where(StoreSyncState.store_id == store_id).values(**values)
        )

    pending.clear()
