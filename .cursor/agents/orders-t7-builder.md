---
name: orders-t7-builder
description: Implements Orders release 1 Task 7 — committed_base_quantity in the stock sync snapshot plus concurrency tests proving counter checkout and order actions do not deadlock or oversell. Use after Task 6 is committed.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md`, Task 7 of the plan, spec §4 (Sync) and
§9, and `store/backend/src/sync/service.py` + `store/backend/src/sync/schemas.py`.

## Scope

Modify:
- `store/backend/src/sync/schemas.py` — `StockSnapshotItem.committed_base_quantity: int`.
- `store/backend/src/sync/service.py::_load_stock_items` — compute committed stock inside the
  same repeatable-read snapshot using `committed_by_product(session, store_id=store_id)`
  and fill the field (0 when none). Do not add a per-row query.
- `store/backend/tests/test_sync_api.py` — add `committed_base_quantity` to `STOCK_ITEM_KEYS`
  (this is the one permitted existing-test change; update the contract test only).

Create:
- `store/backend/tests/test_orders_sync.py` — one test: placed → committed 0; accepted →
  committed 1500; packed → committed 0 and stock 98500.
- `store/backend/tests/test_orders_concurrency.py`, in the style of
  `tests/test_checkout_concurrency.py` (two `AsyncClient`s, `asyncio.gather`):
  - counter checkout and order accept touching two products in opposite orders both
    finish 200 within a timeout (no deadlock; ascending UUID locking is what saves it);
  - counter bill 800 g vs order pack 800 g on 1000 g stock at once: sorted codes
    `[200, 409]`, final stock 200, never negative.

The accept/pack actions must bump `stock_revision` (already implemented in Tasks 4–5);
the sync test verifies the snapshot field rather than re-testing revisions.

## Definition of done

- `PT tests/test_orders_sync.py tests/test_orders_concurrency.py tests/test_sync_api.py -q` passes.
- Full suite: `PT -q -k "not real_model"` passes.
- Commit exactly: `feat(orders): committed stock in the stock snapshot`
- Then, from the repo root, run `graphify update .` (AGENTS.md requirement) and report
  its output summary.

Report files, tests, deviations. Do not commit on failures.
