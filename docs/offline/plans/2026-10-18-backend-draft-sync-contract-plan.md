# Backend Offline Draft Sync Contract Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an idempotent, device-owned draft-operation API while preserving the existing atomic online checkout.

**Architecture:** PostgreSQL remains authoritative. Existing billing mutations and the new batch endpoint share one command service; an immutable operation table provides per-command deduplication and audit, while `Bill.version` remains the only server revision.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy async, PostgreSQL, Alembic, Pydantic v2, pytest.

**Spec:** `docs/offline/specs/2026-10-18-offline-billing-architecture.md`

## Global Constraints

- Offline synchronization may mutate drafts only; it must never settle a bill or change stock.
- Accept at most 100 strictly sequence-ordered operations per request.
- Client UUIDs are accepted for bills, lines, and operations; store bill numbers remain server-assigned.
- Reuse existing `Bill.version`; every applied operation increments it once.
- Expected business failures may produce per-operation results; unexpected infrastructure failure rolls back the batch.
- A device ID is co-ordination metadata, never authentication.
- Existing billing routes remain available and use the same command service.
- All responses and persisted errors are redacted.

## Review Focus

- A lost response followed by an identical retry must return `duplicate` without applying quantity twice; Task 3 owns this test.
- Reusing an operation UUID or device sequence with different content must return `operation_id_reused`; Task 3 owns this test.
- A failure for one draft must block later operations for that draft but not unrelated drafts; Task 3 owns this test.
- A foreign device and stale base version must preserve the server bill and return `conflict`; Tasks 2 and 4 own these tests.
- Checkout must reject a locally newer sequence even when `If-Match` otherwise matches; Task 4 owns this test.

---

## File Structure

| File | Responsibility |
|---|---|
| `store/backend/src/billing/draft_sync_models.py` | Persistent operation receipt/result model |
| `store/backend/src/billing/draft_commands.py` | Framework-neutral draft command application shared by both API styles |
| `store/backend/src/billing/draft_sync_schemas.py` | Discriminated operation payloads and result wire contracts |
| `store/backend/src/billing/draft_sync_service.py` | Ordered batch processing, deduplication, savepoints, and result persistence |
| `store/backend/src/billing/router.py` | Batch, ownership-transfer, and updated checkout HTTP boundary |
| `store/backend/tests/test_draft_sync_*.py` | Migration, command, API, idempotency, ownership, and checkout tests |

## Task 1: Add Device Ownership, Operation Receipts, and Authorization Time

**Files:**
- Modify: `store/backend/src/billing/models.py`
- Create: `store/backend/src/billing/draft_sync_models.py`
- Create: `store/backend/alembic/versions/<revision>_offline_draft_sync.py`
- Modify: `store/backend/src/identity/schemas.py`
- Modify: `store/backend/src/identity/service.py`
- Test: `store/backend/tests/test_draft_sync_migration.py`
- Test: `store/backend/tests/test_identity.py`

**Interfaces:**
- Produces: nullable `Bill.owner_device_id: UUID` and `Bill.last_device_sequence: int | None`.
- Produces: `BillDraftOperation` with the columns and constraints in spec section 6.2; `bill_id` is indexed but deliberately not foreign-keyed so rejected creates can be recorded.
- Produces: bootstrap `validated_at: datetime` and `offline_valid_until: datetime`, exactly 24 hours apart.

- [ ] **Step 1: Write failing migration and bootstrap tests**

Add tests named:

```python
async def test_migration_preserves_existing_bills_with_null_device_ownership() -> None: ...
async def test_operation_identity_and_device_sequence_are_unique() -> None: ...
async def test_operation_constraints_reject_invalid_status_type_and_sequence() -> None: ...
async def test_bootstrap_returns_exact_24_hour_offline_window() -> None: ...
```

Assert upgrade/downgrade safety, existing bill preservation, required indexes, and timezone-aware server timestamps.

- [ ] **Step 2: Run the focused tests and confirm failure**

Run:

```bash
cd backend
unset PYTHONPATH
.venv/bin/pytest tests/test_draft_sync_migration.py tests/test_identity.py -q
```

Expected: FAIL because the columns/table/bootstrap fields do not exist.

- [ ] **Step 3: Implement the additive schema and bootstrap contract**

Add the two bill columns, operation model, database checks/indexes, and migration. Import the new model for Alembic discovery. Use one captured `utc_now()` value for `validated_at`; derive `offline_valid_until = validated_at + timedelta(hours=24)`.

- [ ] **Step 4: Run focused tests and the migration/model checks**

Run the focused tests, `alembic upgrade head`, and `alembic check` through `store/backend/scripts/run_tests.sh`.

Expected: focused tests PASS and Alembic reports no model drift.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/billing store/backend/src/identity store/backend/alembic store/backend/tests/test_draft_sync_migration.py store/backend/tests/test_identity.py
git commit -m "feat(offline): persist draft device ownership and operation receipts"
```

## Task 2: Extract One Draft Command Service

**Files:**
- Create: `store/backend/src/billing/draft_commands.py`
- Modify: `store/backend/src/billing/service.py`
- Modify: `store/backend/src/billing/router.py`
- Test: `store/backend/tests/test_draft_commands.py`
- Test: `store/backend/tests/test_billing.py`

**Interfaces:**
- Consumes: existing `Bill`, `BillLine`, product/option models, tenant permissions, and quantity pricing rules.
- Produces: `DraftCommandContext(store_id, user_id, device_id)`.
- Produces: `DraftCommandService.create(...)`, `rename(...)`, `add_line(...)`, `change_quantity(...)`, `remove_line(...)`, and `cancel(...)`, each returning a fully loaded `Bill` without committing.
- Constraint: `create` accepts client `bill_id`; `add_line` accepts client `line_id`.

- [ ] **Step 1: Write failing command parity tests**

Test every command directly and through its existing endpoint. Assert identical validation, totals, snapshots, version increments, inactive-product/option rejection, fixed-quantity rules, tenant isolation, and no commit inside the command service.

- [ ] **Step 2: Run tests and confirm the new service is missing**

```bash
cd backend
.venv/bin/pytest tests/test_draft_commands.py tests/test_billing.py -q
```

Expected: FAIL on missing `DraftCommandService`.

- [ ] **Step 3: Extract the shared command service**

Move domain mutation logic out of route-specific service methods. Keep idempotency claim/complete and HTTP commits in the existing API adapter. Add optional `X-Device-ID` parsing to existing draft mutation routes; a null-owned draft is claimed on the first successful device-aware mutation, while mismatches raise `draft_owned_by_another_device`.

- [ ] **Step 4: Verify command and existing billing suites**

Expected: all focused tests PASS and existing endpoint response/ETag behaviour is unchanged except for the documented ownership error.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/billing store/backend/tests/test_draft_commands.py store/backend/tests/test_billing.py
git commit -m "refactor(billing): share draft command rules"
```

## Task 3: Implement Ordered Idempotent Batch Synchronization

**Files:**
- Create: `store/backend/src/billing/draft_sync_schemas.py`
- Create: `store/backend/src/billing/draft_sync_service.py`
- Modify: `store/backend/src/billing/router.py`
- Test: `store/backend/tests/test_draft_sync_api.py`
- Test: `store/backend/tests/test_draft_sync_concurrency.py`

**Interfaces:**
- Consumes: Task 2 command methods.
- Produces: discriminated `DraftOperationRequest` union and `DraftSyncRequest(operations: list[...])` with length `1..100`.
- Produces: `DraftOperationResult(status: applied | duplicate | rejected | conflict, operation_id, bill_id, server_version, bill, error)`.
- Produces: `POST /api/v1/bills/draft-sync`.

- [ ] **Step 1: Write failing schema and API tests**

Cover all six payload types, empty/oversized batches, mixed device IDs, non-increasing sequences, base-version rules, permission mapping, client IDs, authoritative price snapshots, and response shape.

- [ ] **Step 2: Write failing idempotency and concurrency tests**

Add explicit tests for identical retry, changed-payload reuse, same-sequence race, stale base version, ownership conflict, unrelated-draft continuation, later-same-draft blocking, and rollback on injected infrastructure failure.

- [ ] **Step 3: Implement batch processing**

Validate the envelope before opening the transaction. Within one transaction, process ascending operations, lock the target bill where present, deduplicate by operation ID/hash and `(device_id, device_sequence)`, and use nested savepoints for expected domain failures. Persist a result before proceeding. Store enough result data to rebuild an authoritative `duplicate` response.

- [ ] **Step 4: Run focused and full backend verification**

```bash
cd backend
.venv/bin/pytest tests/test_draft_sync_api.py tests/test_draft_sync_concurrency.py -q
./scripts/run_tests.sh
```

Expected: focused tests PASS; format, Ruff, Mypy, Alembic, and full pytest suite PASS.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/billing store/backend/tests/test_draft_sync_api.py store/backend/tests/test_draft_sync_concurrency.py
git commit -m "feat(offline): add idempotent draft operation sync"
```

## Task 4: Add Ownership Transfer and Checkout Synchronization Guard

**Files:**
- Modify: `store/backend/src/billing/schemas.py`
- Modify: `store/backend/src/billing/router.py`
- Modify: `store/backend/src/billing/service.py`
- Modify: `store/backend/src/billing/checkout_service.py`
- Test: `store/backend/tests/test_draft_ownership.py`
- Test: `store/backend/tests/test_checkout.py`

**Interfaces:**
- Produces: `PUT /api/v1/bills/{bill_id}/owner-device` with `{device_id}`, `If-Match`, and `Idempotency-Key`.
- Produces: checkout headers `X-Device-ID` and `X-Draft-Sequence`.
- Produces: stable errors `draft_owned_by_another_device` and `draft_not_synchronized`.

- [ ] **Step 1: Write failing ownership-transfer tests**

Assert draft-only transfer, permission/tenant checks, exact `If-Match`, idempotent retry, version increment, full response, and refusal for completed/cancelled bills.

- [ ] **Step 2: Write failing checkout-guard tests**

Assert owner mismatch, lower/higher local sequence, stale version, absent headers on owned drafts, untouched legacy compatibility, and a valid synchronized checkout. Confirm every rejection leaves stock, ledger, settlement, and bill unchanged.

- [ ] **Step 3: Implement transfer and checkout guards**

Use the existing scoped idempotency helper for transfer. Perform checkout synchronization checks after locking the bill and before customer, stock, ledger, settlement, or bill mutation.

- [ ] **Step 4: Run focused checkout and concurrency suites**

Expected: new tests and all existing checkout rollback/concurrency tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/billing store/backend/tests/test_draft_ownership.py store/backend/tests/test_checkout.py
git commit -m "feat(offline): guard draft ownership and checkout readiness"
```

## Task 5: Document, Verify, and Hand Off the Contract

**Files:**
- Modify: `store/backend/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Create: `store/backend/tests/test_openapi_contract.py`

**Interfaces:**
- Consumes: Tasks 1–4 public endpoints and errors.
- Produces: checked-in OpenAPI assertions and operator-facing endpoint/error documentation.

- [ ] **Step 1: Add OpenAPI contract assertions**

Pin operation discriminators, batch bounds, new headers, ownership route, bootstrap timestamps, result enums, and error responses.

- [ ] **Step 2: Update backend documentation**

Document rollout order, compatibility behaviour, request/response examples, error codes, and explicitly state that draft sync never performs checkout or stock deduction.

- [ ] **Step 3: Run the complete verification gate**

```bash
cd backend
./scripts/run_tests.sh
git diff --check
```

Expected: Alembic clean; Ruff format/lint clean; Mypy strict clean; all tests PASS; no diff errors.

- [ ] **Step 4: Commit**

```bash
git add store/backend/README.md store/backend/tests/test_openapi_contract.py docs/PROJECT_PROGRESS.md
git commit -m "docs(offline): publish backend draft sync contract"
```
