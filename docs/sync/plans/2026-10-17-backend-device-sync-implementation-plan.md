# Backend Device Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add store-scoped manifest, catalogue, stock, and embedding snapshot APIs with transactionally correct dataset revisions.

**Architecture:** A new `src.sync` package owns store sync state, schemas, snapshot reads, and the router. Existing top-level domain services mark affected datasets before their existing commits; a transaction-aware helper coalesces and atomically flushes revision increments. Snapshot services open short read-only repeatable-read sessions so the returned revision and rows describe one database snapshot.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy async, PostgreSQL, Alembic, Pydantic v2, pytest.

**Spec:** `docs/sync/specs/2026-10-17-device-data-sync-design.md`

## Global Constraints

- All sync reads are store-scoped through the existing authenticated `TenantContext`; callers never select an arbitrary store.
- `catalog.read` is required for all sync endpoints.
- Existing product, inventory, billing, checkout, image, and payment endpoints remain the only mutation APIs.
- Dataset revisions are opaque positive `BIGINT` counters and are separate from entity `version` fields.
- One committed transaction increments each affected dataset at most once; rollback changes neither data nor revision.
- Catalogue, stock, and embedding snapshots are complete snapshots, not deltas.
- Catalogue and stock snapshots include active and inactive products.
- Embedding snapshots include only active, barcode-less products with vectors matching `dinov2-small-onnx-v1`.
- Embeddings are 384-dimensional, little-endian Float32, Base64 encoded in JSON.
- Snapshot revision and rows are read in one short PostgreSQL `REPEATABLE READ` transaction.
- Do not add ETag/304 handling in this MVP; the manifest decides whether a snapshot is requested.
- Do not change `/api/v1/product-matches` behaviour.

## Review Focus

- A failed or rolled-back mutation must leave all dataset revisions unchanged; Task 2 owns the rollback test.
- Checkout changes several products but advances `stock_revision` exactly once; Task 4 owns the multi-product checkout test.
- Concurrent committed mutations must not lose a revision increment; Task 2 owns the concurrency test.
- A snapshot racing with a mutation must return rows consistent with its own returned revision; Task 7 owns the repeatable-read test.
- Barcode and lifecycle changes must remove or restore embedding eligibility without exposing mixed-model vectors; Tasks 3, 5, and 8 own those tests.

---

## File Structure

| File | Responsibility |
|---|---|
| `store/backend/src/sync/models.py` | `StoreSyncState` persistence model |
| `store/backend/src/sync/revisions.py` | Dataset names, transaction-local marking, atomic revision flush |
| `store/backend/src/sync/schemas.py` | Manifest and three snapshot response contracts |
| `store/backend/src/sync/service.py` | Manifest and repeatable-read snapshot queries |
| `store/backend/src/sync/router.py` | `/api/v1/sync/*` read endpoints and permissions |
| `store/backend/tests/test_sync_revisions.py` | Revision initialization, rollback, coalescing, concurrency |
| `store/backend/tests/test_sync_mutation_hooks.py` | Domain mutation-to-dataset revision matrix |
| `store/backend/tests/test_sync_api.py` | Tenant isolation and manifest/catalogue/stock response contracts |
| `store/backend/tests/test_sync_embeddings_api.py` | Embedding eligibility, encoding, model, and revision contract |

## Task 1: Persist Per-Store Sync Revisions

**Files:**
- Create: `store/backend/src/sync/__init__.py`
- Create: `store/backend/src/sync/models.py`
- Create: `store/backend/alembic/versions/<revision>_store_sync_states.py`
- Modify: `store/backend/alembic/env.py`
- Test: `store/backend/tests/test_sync_revisions.py`

**Interfaces:**
- Produces: `StoreSyncState(store_id, catalog_revision, stock_revision, embedding_revision, updated_at)`.
- Produces: database defaults of `1` for all three positive `BIGINT` revisions.
- Consumes: existing `Store` model and `Base` metadata.

- [x] **Step 1: Write failing model and migration tests**

Add tests named:

```python
async def test_existing_stores_are_backfilled_with_revision_one() -> None: ...
async def test_new_store_can_own_one_sync_state_row() -> None: ...
async def test_sync_revisions_reject_non_positive_values() -> None: ...
```

Assert one row per store, all revisions equal `1`, the store FK cascades on delete, and zero revisions violate database checks.

- [x] **Step 2: Run the focused tests and confirm failure**

Run:

```bash
cd backend
unset PYTHONPATH
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_embeddings .venv/bin/pytest tests/test_sync_revisions.py -q
```

Expected: FAIL because `store_sync_states` does not exist.

- [x] **Step 3: Add the model and migration**

Define:

```python
class StoreSyncState(Base):
    __tablename__ = "store_sync_states"
```

Use `store_id` as UUID PK/FK, positive check constraints for all revisions, and `updated_at`. The migration creates the table and inserts one revision-1 row for every existing store. Import `src.sync.models` in Alembic metadata discovery.

- [x] **Step 4: Verify model, upgrade, downgrade, and model sync**

Run the focused tests, then:

```bash
cd backend && ./scripts/run_tests.sh
```

Expected: focused tests PASS; Alembic upgrade/check and existing suite PASS.

- [x] **Step 5: Commit**

```bash
git add store/backend/src/sync store/backend/alembic store/backend/tests/test_sync_revisions.py
git commit -m "feat(sync): add per-store dataset revisions"
```

## Task 2: Add Transaction-Aware Revision Marking

**Files:**
- Create: `store/backend/src/sync/revisions.py`
- Modify: `store/backend/tests/test_sync_revisions.py`

**Interfaces:**
- Produces: `SyncDataset = Literal["catalog", "stock", "embeddings"]`.
- Produces: `mark_sync_changed(db: AsyncSession, store_id: UUID, *datasets: SyncDataset) -> None`.
- Produces: `flush_sync_changes(db: AsyncSession) -> None`.
- Contract: marking is synchronous and transaction-local; flushing issues one atomic increment per distinct store/dataset pair before the caller's existing commit.

- [x] **Step 1: Write failing unit and integration tests**

Add:

```python
async def test_repeated_marks_coalesce_before_commit() -> None: ...
async def test_rollback_does_not_advance_revision() -> None: ...
async def test_concurrent_transactions_do_not_lose_increments() -> None: ...
async def test_flush_creates_missing_state_row_defensively() -> None: ...
```

Assert two concurrent committed transactions advance `1 -> 3`, while three marks for stock inside one session advance `1 -> 2`.

- [x] **Step 2: Run tests and confirm failure**

Run the four named tests. Expected: FAIL because the revision helper is absent.

- [x] **Step 3: Implement marking and atomic flush**

Store distinct pairs in `db.info`. `flush_sync_changes` groups them by store and performs PostgreSQL upsert/update expressions such as `stock_revision = StoreSyncState.stock_revision + 1`; update `updated_at` in the same statement. Clear pending marks only after SQL execution succeeds. Do not commit inside the helper.

- [x] **Step 4: Run revision tests**

Expected: all `test_sync_revisions.py` tests PASS, including concurrency and rollback.

- [x] **Step 5: Commit**

```bash
git add store/backend/src/sync/revisions.py store/backend/tests/test_sync_revisions.py
git commit -m "feat(sync): coordinate transactional revision changes"
```

## Task 3: Hook Catalogue, Lifecycle, and Barcode Mutations

**Files:**
- Modify: `store/backend/src/catalog/service.py`
- Test: `store/backend/tests/test_sync_mutation_hooks.py`

**Interfaces:**
- Consumes: `mark_sync_changed()` and `flush_sync_changes()` from Task 2.
- Produces: catalogue revision changes for committed catalogue mutations.
- Produces: embedding revision changes when product activity or active barcode eligibility changes.

- [x] **Step 1: Write the failing mutation matrix tests**

Cover create, ordinary edit, option edit, deactivate, restore, permanent delete, product barcode set/clear, and fixed-option barcode set/clear. Assert:

```text
create                 -> catalog + stock
ordinary edit          -> catalog
option edit            -> catalog
deactivate/restore     -> catalog + embeddings
permanent delete       -> catalog + stock + embeddings
barcode eligibility    -> catalog + embeddings
idempotent replay      -> no additional revision
failed mutation        -> no revision
```

- [x] **Step 2: Run the new test file and confirm failure**

Expected: mutations succeed but revisions remain unchanged.

- [x] **Step 3: Mark and flush revisions at CatalogService transaction boundaries**

Place marks only on owner paths after validation and before the existing commit. Compare barcode eligibility before/after so a purely textual option edit does not unnecessarily advance embeddings. Flush once at each top-level mutation boundary; low-level barcode helpers do not flush or commit.

- [x] **Step 4: Run catalogue, barcode, and hook tests**

Run:

```bash
cd backend
unset PYTHONPATH
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_embeddings .venv/bin/pytest tests/test_sync_mutation_hooks.py tests/test_catalog.py tests/test_barcode_assignments.py tests/test_barcode_change.py -q
```

Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add store/backend/src/catalog/service.py store/backend/tests/test_sync_mutation_hooks.py
git commit -m "feat(sync): track catalogue and barcode revisions"
```

## Task 4: Hook Inventory and Checkout Stock Mutations

**Files:**
- Modify: `store/backend/src/inventory/service.py`
- Modify: `store/backend/src/billing/checkout_service.py`
- Modify: `store/backend/tests/test_sync_mutation_hooks.py`

**Interfaces:**
- Consumes: Task 2 revision functions.
- Produces: one stock revision increment for each committed stock adjustment or checkout transaction.

- [x] **Step 1: Add failing stock revision tests**

Add:

```python
async def test_stock_adjustment_advances_stock_only() -> None: ...
async def test_failed_stock_adjustment_does_not_advance_revision() -> None: ...
async def test_multi_product_checkout_advances_stock_once() -> None: ...
async def test_checkout_idempotent_replay_does_not_advance_again() -> None: ...
```

- [x] **Step 2: Run the four tests and confirm failure**

Expected: stock values change but `stock_revision` does not.

- [x] **Step 3: Add stock marks to existing owner transaction paths**

Mark stock after stock validation and before idempotency completion; flush before the existing commit. Checkout marks once after all product deductions, regardless of line/product count. Replay paths return before marking.

- [x] **Step 4: Run inventory, checkout, and concurrency tests**

Run `test_sync_mutation_hooks.py`, `test_inventory.py`, `test_checkout.py`, and `test_checkout_concurrency.py`. Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add store/backend/src/inventory/service.py store/backend/src/billing/checkout_service.py store/backend/tests/test_sync_mutation_hooks.py
git commit -m "feat(sync): track stock revisions"
```

## Task 5: Hook Image Metadata and Embedding Writes

**Files:**
- Modify: `store/backend/src/catalog/image_service.py`
- Modify: `store/backend/src/visual/matcher.py`
- Modify: `store/backend/tests/test_sync_mutation_hooks.py`
- Modify: `store/backend/tests/test_visual_matcher.py`

**Interfaces:**
- Consumes: Task 2 revision functions.
- Produces: catalogue bumps for upload/reorder/delete image metadata.
- Produces: embedding bumps only when a vector is successfully committed or an eligible stored vector is deleted.

- [x] **Step 1: Write failing image and embedding revision tests**

Test new upload, duplicate upload, reorder, deletion with/without vector, successful `index_image`, and failed embedding. Assert duplicate/failure paths do not bump revisions.

- [x] **Step 2: Run focused image/visual tests and confirm failure**

Expected: images/vectors change without corresponding revisions.

- [x] **Step 3: Add transactionally paired revision hooks**

Image metadata mutations mark catalogue before their existing commits. `index_image` marks embeddings in the same second session that writes the vector. Deleting an embedded eligible image marks embeddings in the delete transaction. Never increment for caught embedding failures.

- [x] **Step 4: Run product-image and visual suites**

Run `test_product_images.py`, `test_visual_matcher.py`, `test_visual_embedder.py`, and the sync hook tests. Expected: PASS; real-model test may retain its documented skip when no model path is configured.

- [x] **Step 5: Commit**

```bash
git add store/backend/src/catalog/image_service.py store/backend/src/visual/matcher.py store/backend/tests
git commit -m "feat(sync): track image and embedding revisions"
```

## Task 6: Expose the Sync Manifest

**Files:**
- Create: `store/backend/src/sync/schemas.py`
- Create: `store/backend/src/sync/service.py`
- Create: `store/backend/src/sync/router.py`
- Modify: `store/backend/src/main.py`
- Test: `store/backend/tests/test_sync_api.py`

**Interfaces:**
- Produces: `SyncManifestResponse` and `EmbeddingModelDescriptor`.
- Produces: `SyncService.get_manifest(db: AsyncSession, store_id: UUID) -> SyncManifestResponse`.
- Produces: `GET /api/v1/sync/manifest` guarded by `catalog.read`.

- [x] **Step 1: Write failing manifest API tests**

Assert exact keys, revision values, `dinov2-small-onnx-v1`, dimension `384`, encoding `float32_le_base64`, store isolation, missing store context rejection, and cashier access.

- [x] **Step 2: Run manifest tests and confirm 404**

Expected: FAIL because the router is not registered.

- [x] **Step 3: Implement schemas, service, router, and registration**

Use `MODEL_ID` and `EMBEDDING_DIM` from `src.visual.embedder`; do not duplicate constants. Defensively create a missing state row at revision 1 only for the already-authorized tenant store.

- [x] **Step 4: Run manifest and authorization tests**

Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add store/backend/src/sync store/backend/src/main.py store/backend/tests/test_sync_api.py
git commit -m "feat(sync): expose dataset manifest"
```

## Task 7: Add Complete Catalogue and Stock Snapshots

**Files:**
- Modify: `store/backend/src/sync/schemas.py`
- Modify: `store/backend/src/sync/service.py`
- Modify: `store/backend/src/sync/router.py`
- Test: `store/backend/tests/test_sync_api.py`

**Interfaces:**
- Produces: `CatalogProductSnapshot` containing billing catalogue fields but not `stock_base_quantity`.
- Produces: `CatalogSnapshotResponse(store_id, revision, products)` using `CatalogProductSnapshot` items.
- Produces: `StockSnapshotItem(product_id, stock_base_quantity, product_version, updated_at)`.
- Produces: `StockSnapshotResponse(store_id, revision, items)`.
- Produces: `GET /api/v1/sync/catalog` and `GET /api/v1/sync/stock`.

- [x] **Step 1: Write failing snapshot contract tests**

Assert catalogue includes active/inactive products, all options, assignment-derived product/pack barcodes, image summary, product/option versions, and excludes vector/image bytes. Assert stock includes every product and its current version. Add a cross-store isolation test.

- [x] **Step 2: Write the repeatable-read race test**

Pause a snapshot between revision and row queries, commit a concurrent mutation, then assert the response contains either the complete before-state with old revision or complete after-state with new revision—never new rows under the old revision.

- [x] **Step 3: Run snapshot tests and confirm failure**

Expected: endpoints absent.

- [x] **Step 4: Implement repeatable-read snapshot services and routes**

Open a fresh session from `async_session_factory`, set `REPEATABLE READ` before its first statement, and read revision plus rows inside it. Map products directly into `CatalogProductSnapshot`, deriving product/option barcodes from active assignments and attaching image summaries in bulk. Do not include `stock_base_quantity`; stock remains authoritative in the stock snapshot. Order catalogue by product ID and stock by product ID for deterministic payloads.

- [x] **Step 5: Run sync, catalogue, inventory, and tenant tests**

Expected: PASS, including the race test.

- [x] **Step 6: Commit**

```bash
git add store/backend/src/sync store/backend/tests/test_sync_api.py
git commit -m "feat(sync): serve catalogue and stock snapshots"
```

## Task 8: Add the Embedding Snapshot

**Files:**
- Modify: `store/backend/src/sync/schemas.py`
- Modify: `store/backend/src/sync/service.py`
- Modify: `store/backend/src/sync/router.py`
- Modify: `store/backend/src/main.py`
- Test: `store/backend/tests/test_sync_embeddings_api.py`

**Interfaces:**
- Produces: `EmbeddingSnapshotItem(image_id, product_id, vector)`.
- Produces: `EmbeddingSnapshotResponse(store_id, revision, model_id, dimension, encoding, items)`.
- Produces: `GET /api/v1/sync/embeddings`.

- [x] **Step 1: Write failing eligibility and encoding tests**

Create products covering active barcode-less, inactive, product-barcode, pack-barcode, missing-vector, stale-model, and current-model cases. Assert only the active barcode-less current-model row appears; Base64 decodes to exactly `384 * 4` bytes and round-trips through `unpack_vector`. Use a sufficiently large response to assert HTTP compression is enabled.

- [x] **Step 2: Add model and tenant isolation tests**

Assert the response advertises `MODEL_ID`, never returns another store's vector, and never loads image content or thumbnails into the response.

- [x] **Step 3: Run tests and confirm failure**

Expected: endpoint absent.

- [x] **Step 4: Implement the embedding snapshot query**

Mirror `visual.matcher.match` eligibility predicates without embedding the query or scoring. Select only image ID, product ID, and deferred embedding bytes; Base64 encode the stored bytes unchanged. Use the same repeatable-read pattern as Task 7 and deterministic image-ID ordering. Register FastAPI `GZipMiddleware` with a documented minimum size so large catalogue and embedding JSON responses are compressed.

- [x] **Step 5: Run sync embedding and visual matcher tests**

Expected: PASS and `/product-matches` remains unchanged.

- [x] **Step 6: Commit**

```bash
git add store/backend/src/sync store/backend/src/main.py store/backend/tests/test_sync_embeddings_api.py
git commit -m "feat(sync): serve product embedding snapshots"
```

## Task 9: Full Backend Verification and Documentation

**Files:**
- Modify: `store/backend/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/sync/plans/2026-10-17-backend-device-sync-implementation-plan.md`

**Interfaces:**
- Consumes: Tasks 1–8.
- Produces: verified backend sync API and checked implementation-plan boxes.

- [x] **Step 1: Document endpoints and operational invariants**

Document manifest-first usage, complete snapshots, permissions, embedding encoding, current model ID, revision semantics, and that writes remain on existing domain APIs.

- [x] **Step 2: Run the complete backend gate**

```bash
cd backend && ./scripts/run_tests.sh
```

Expected: Alembic check, Ruff format/check, strict Mypy, and all pytest tests PASS; only the already-documented optional real Firebase/model tests may skip.

- [x] **Step 3: Inspect generated migration and diff**

Run:

```bash
git diff --check
git status --short
```

Confirm no development database, model weights, credentials, generated caches, or unrelated files are staged.

- [x] **Step 4: Mark completed checkboxes and commit documentation**

```bash
git add store/backend/README.md docs/PROJECT_PROGRESS.md docs/sync/plans/2026-10-17-backend-device-sync-implementation-plan.md
git commit -m "docs(sync): record verified backend sync contract"
```

