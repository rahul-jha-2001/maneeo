# Store Type Contract Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Persist a validated store type and return it through every store contract used by Flutter onboarding.

**Architecture:** Add one non-null string column guarded by a database check constraint and a shared Pydantic literal. Existing rows become `general_retail`; new store creation requires an explicit type. Store type is descriptive metadata only and does not enter authorization or retail calculations.

**Tech Stack:** Python 3.13, FastAPI, Pydantic v2, SQLAlchemy async, PostgreSQL, Alembic, pytest

**Spec:** `docs/mobile/specs/2026-10-14-ink-ledger-onboarding-and-store-type-design.md`

## Global Constraints

- Allowed values are exactly `kirana_grocery`, `pharmacy`, `stationery`, `hardware`, `clothing`, `electronics_mobile`, `food_beverage`, and `general_retail`.
- Existing stores migrate to `general_retail`.
- New store requests must provide `store_type`; do not silently default new requests.
- Store type must not affect permissions, product behavior, billing, inventory, barcode resolution or tenant isolation.
- Preserve create-store idempotency; the canonical body hash includes `store_type`.
- Do not add a store-type editing endpoint in this phase.

## Review Focus

- An old database containing stores upgrades with every existing row set to `general_retail`.
- An unknown store-type code receives 422 before service mutation.
- Reusing an idempotency key with a different store type produces the existing idempotency conflict behavior.
- Bootstrap returns the type for owners and staff without changing permission calculations.
- Test helpers specify a type explicitly so production-required input is never hidden by fixtures.

---

### Task 1: Migrate and constrain store type

**Files:**
- Create: `store/backend/alembic/versions/f2c4d6e8a0b1_add_store_type.py`
- Modify: `store/backend/src/stores/models.py`
- Test: `store/backend/tests/test_migrations.py`

**Interfaces:**
- Consumes: existing `stores` table at Alembic head `e4a1c7d90b26`
- Produces: `Store.store_type: Mapped[str]`, non-null with `chk_stores_store_type`

- [ ] **Step 1: Write a migration test for existing data**

Add a test that downgrades to the previous head, inserts a store, upgrades to the new revision and asserts:

```python
row = connection.execute(
    sa.text("SELECT store_type FROM stores WHERE id = :id"),
    {"id": store_id},
).one()
assert row.store_type == "general_retail"
```

Also attempt `UPDATE stores SET store_type = 'unknown'` and assert PostgreSQL raises an integrity error.

- [ ] **Step 2: Run the migration test and verify failure**

Run: `cd backend && pytest tests/test_migrations.py -k store_type -v`
Expected: FAIL because `stores.store_type` does not exist.

- [ ] **Step 3: Add the migration and model field**

Migration upgrade order:

```python
revision: str = "f2c4d6e8a0b1"
down_revision: str | Sequence[str] | None = "e4a1c7d90b26"

allowed = (
    "'kirana_grocery', 'pharmacy', 'stationery', 'hardware', "
    "'clothing', 'electronics_mobile', 'food_beverage', 'general_retail'"
)
op.add_column(
    "stores",
    sa.Column(
        "store_type",
        sa.String(length=40),
        nullable=False,
        server_default="general_retail",
    ),
)
op.create_check_constraint(
    "chk_stores_store_type",
    "stores",
    f"store_type IN ({allowed})",
)
op.alter_column("stores", "store_type", server_default=None)
```

Downgrade drops the constraint before the column. Add to `Store.__table_args__`:

```python
CheckConstraint(
    "store_type IN ('kirana_grocery', 'pharmacy', 'stationery', 'hardware', "
    "'clothing', 'electronics_mobile', 'food_beverage', 'general_retail')",
    name="chk_stores_store_type",
),
```

and add:

```python
store_type: Mapped[str] = mapped_column(String(40), nullable=False)
```

- [ ] **Step 4: Verify migration and model sync**

Run: `cd backend && pytest tests/test_migrations.py -k store_type -v`
Expected: PASS.

Run: `cd backend && alembic upgrade head && alembic check`
Expected: upgrade succeeds and Alembic reports no new upgrade operations.

- [ ] **Step 5: Commit**

```bash
git add store/backend/alembic/versions store/backend/src/stores/models.py store/backend/tests/test_migrations.py
git commit -m "feat(stores): persist validated store type"
```

### Task 2: Require store type during creation

**Files:**
- Modify: `store/backend/src/stores/schemas.py`
- Modify: `store/backend/src/stores/service.py`
- Modify: `store/backend/tests/conftest.py`
- Test: `store/backend/tests/test_stores.py`

**Interfaces:**
- Consumes: `Store.store_type` from Task 1
- Produces: `StoreType`, `StoreCreateRequest.store_type`, and store response `store_type` fields

- [ ] **Step 1: Write request validation and creation tests**

Add parameterized schema/API tests covering all eight valid values, plus:

```python
response = await client.post(
    "/api/v1/stores",
    headers=auth_and_idempotency_headers,
    json={"name": "Invalid Mart", "store_type": "unknown"},
)
assert response.status_code == 422
```

Add a missing-field test expecting 422. Add a successful create assertion:

```python
assert response.json()["store_type"] == "kirana_grocery"
```

Add an idempotency test that retries the identical name/type successfully, then reuses the key with `pharmacy` and expects the existing idempotency-key-reuse error.

- [ ] **Step 2: Run the targeted tests and verify failure**

Run: `cd backend && pytest tests/test_stores.py -k 'store_type or idempotency' -v`
Expected: FAIL because the request and response omit store type.

- [ ] **Step 3: Add the shared type and propagate it**

In `schemas.py` define:

```python
StoreType = Literal[
    "kirana_grocery",
    "pharmacy",
    "stationery",
    "hardware",
    "clothing",
    "electronics_mobile",
    "food_beverage",
    "general_retail",
]
```

Add `store_type: StoreType` to `StoreCreateRequest` and `store_type: StoreType` to both store detail/create responses. In `StoreService.create_store`, include `store_type=request.store_type` in the insert and response.

Change the shared fixture signature to:

```python
async def bootstrap_test_store(
    ...,
    store_type: str = "general_retail",
) -> tuple[str, str, dict[str, str]]:
```

and send `{"name": store_name, "store_type": store_type}`. The fixture default exists only to keep unrelated tests focused; direct API tests must prove the production field is required.

- [ ] **Step 4: Run store and idempotency tests**

Run: `cd backend && pytest tests/test_stores.py tests/test_idempotency_concurrency.py -v`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/stores store/backend/tests/conftest.py store/backend/tests/test_stores.py store/backend/tests/test_idempotency_concurrency.py
git commit -m "feat(stores): require type when creating a store"
```

### Task 3: Expose store type through bootstrap

**Files:**
- Modify: `store/backend/src/identity/schemas.py`
- Modify: `store/backend/src/identity/service.py`
- Modify: `store/backend/src/stores/router.py`
- Test: `store/backend/tests/test_stores.py`
- Test: `store/backend/tests/test_store_access_and_rbac.py`

**Interfaces:**
- Consumes: `StoreType` and `Store.store_type`
- Produces: `StoreMembershipSummary.store_type` in bootstrap/me responses and `StoreDetailResponse.store_type`

- [ ] **Step 1: Write owner and staff bootstrap tests**

Create a `pharmacy` store, bootstrap its owner and an approved staff member, and assert both membership summaries contain:

```python
assert membership["store_type"] == "pharmacy"
```

Add an assertion that `GET /api/v1/stores/current` returns the same code.

- [ ] **Step 2: Run the tests and verify failure**

Run: `cd backend && pytest tests/test_stores.py tests/test_store_access_and_rbac.py -k store_type -v`
Expected: FAIL because membership summaries omit `store_type`.

- [ ] **Step 3: Map the field without changing authorization**

Add `store_type: StoreType` to `identity.schemas.StoreMembershipSummary`. Set `store_type=store.store_type` in `IdentityService._get_store_memberships`. Return `tenant.store.store_type` from the current-store router. Do not branch permissions, roles or membership status on this value.

- [ ] **Step 4: Run backend verification**

Run: `cd backend && ./scripts/run_tests.sh`
Expected: Alembic check, Ruff, Mypy and pytest all pass; only the opt-in Firebase emulator test may remain skipped.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/identity store/backend/src/stores/router.py store/backend/tests
git commit -m "feat(identity): include store type in store summaries"
```

## Phase Exit Gate

- [ ] Migration upgrade, downgrade and model-sync checks pass.
- [ ] All eight valid values and invalid/missing values are covered.
- [ ] Create-store retry semantics include store type.
- [ ] Owner and staff bootstrap contracts include store type.
- [ ] `./scripts/run_tests.sh` passes.
- [ ] Run `graphify update .` and confirm it completes.
