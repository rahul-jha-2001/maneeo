# Phase A — Backend Contract Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Every numbered or lettered task has its own test gate and commit.

**Status:** Awaiting review. Coding is not authorized.  
**Parent plan:** [`2026-10-12-loose-and-packaged-selling-implementation-plan.md`](2026-10-12-loose-and-packaged-selling-implementation-plan.md) — its Decisions and Global Constraints apply to every task here.  
**Specs:** [`../specs/2026-10-12-product-entry-stock-and-billing-workflow.md`](../specs/2026-10-12-product-entry-stock-and-billing-workflow.md), [`../specs/2026-10-12-barcode-resolution-contract.md`](../specs/2026-10-12-barcode-resolution-contract.md)  
**Goal:** The backend can express measured and fixed options, retire options, resolve pack barcodes, and record stock receipts.  
**Working directory:** `backend/`. **Alembic head before this phase:** `f4c8a21d9b70`.

## Graph Impact Map

Produced with `graphify affected` on graph revision 2026-10-12 (3,227 nodes). Line numbers are from commit `2d945ad`; re-check them before editing.

| Symbol | Constructed or used at | Consequence |
|---|---|---|
| `SellingOption` (`src/catalog/models.py:84`) | `catalog/service.py:119` create, `:342` update, `imports/service.py:208` import; read at `billing/service.py:366` | Three writers must set `kind`. T1A covers derivation; T1B replaces destructive lifecycle updates. |
| `BillLine` (`src/billing/models.py:88`) | `billing/service.py:414` add-line, `imports/service.py:239` import; queried at `catalog/service.py:329` and `:390` | Two writers must set `selling_option_kind`. T2 covers both. |
| `InventoryLedgerEntry` (`src/inventory/models.py`) | `checkout_service.py:200`, `catalog/service.py:132`, `imports/service.py:258`, `inventory/service.py:68` | Only `inventory/service.py` writes receipt fields (T6). The other three leave them null. |
| `price_for_base_quantity` (`src/shared/money.py`) | `billing/service.py:403`, `:507`, `imports/service.py:157` | Unchanged. It is the documented rounding rule. |
| `CatalogService.get_by_barcode` | `catalog/router.py:61` only | T5B makes it a generic-assignment-only compatibility endpoint. |
| `CatalogService.delete_product` | `catalog/router.py:109` only | T3 changes its signature. |
| `InventoryService.adjust_stock` | `inventory/router.py:30` only | T6 extends the request. |
| Alembic model discovery | `alembic/env.py:8-15` imports each models module | New model modules need imports in T4A and T5A. |

**Existing tests that must change**

| Test | Why |
|---|---|
| `tests/test_catalog.py:393` `test_product_edit_rejects_removing_a_selling_option_used_by_a_bill` | Asserts `selling_option_in_use`; T1B replaces it with a deactivation test. |
| `tests/test_catalog.py:233` `test_product_edit_updates_existing_selling_option_referenced_by_bill` | Must keep passing after the in-place update; add a version assertion. |
| `tests/test_catalog.py:523` `test_delete_product` | Creates opening stock then deletes; under T3 that product is undeletable. Rewrite. |
| `tests/test_imports.py:11` `test_mobile_snapshot_import_lifecycle` | Must keep passing with derived kinds (T1A, T2). |

Every request body in the existing tests omits `kind`. T1A keeps `kind` optional on input so those bodies stay valid during the staged rollout.

**Test conventions** (from `tests/test_catalog.py`): `async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client`, then `_, _, headers = await bootstrap_test_store(client=client, uid=..., phone=..., store_name=...)`. Each test uses a unique `uid` and `phone`. Mutations add `"Idempotency-Key": str(uuid.uuid4())` and, where versioned, `"If-Match": '"<version>"'`.

**Commands:** focused `./scripts/run_tests.sh tests/<file>.py`; full gate `./scripts/run_tests.sh` (migrations, `alembic check`, ruff, mypy, pytest). New migration: `.venv/bin/alembic revision -m "<slug>"`, then write `upgrade` and `downgrade` by hand.

---

## Task 1A: Selling-option kind and explicit cost basis

**Files:**
- Create: `alembic/versions/<rev>_selling_option_kind_active_and_cost_basis.py`
- Modify: `src/catalog/models.py`, `src/catalog/schemas.py`, `src/catalog/service.py`, `src/imports/schemas.py`, `src/imports/service.py`
- Test: `tests/test_catalog.py`, `tests/test_migrations.py`

**Interfaces produced**

```python
# src/catalog/models.py — SellingOption
kind: Mapped[str] = mapped_column(String(20), nullable=False)
is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default=text("true"))
# __table_args__ adds:
CheckConstraint("kind IN ('measured', 'fixed')", name="chk_selling_options_kind")
```

```python
# src/catalog/schemas.py
SellingOptionKind = Literal["measured", "fixed"]

def derive_option_kind(base_unit: str, is_first: bool) -> SellingOptionKind:
    return "measured" if base_unit in ("gram", "millilitre") and is_first else "fixed"

class SellingOptionInput(BaseModel):
    ...
    kind: SellingOptionKind | None = None      # None → derived, for older clients

class SellingOptionResponse(BaseModel):
    ...
    kind: SellingOptionKind
    is_active: bool

class ProductCreateRequest(BaseModel):
    # Amount whose estimated purchase cost is cost_price_paise.
    # Nullable preserves old clients without inventing a basis.
    cost_basis_base_quantity: int | None = Field(default=None, gt=0)

class ProductUpdateRequest(BaseModel):
    cost_basis_base_quantity: int | None = Field(default=None, gt=0)

class ProductResponse(BaseModel):
    cost_basis_base_quantity: int | None

# src/catalog/models.py — Product
cost_basis_base_quantity: Mapped[int | None] = mapped_column(Integer, nullable=True)
```

`validate_option_rules(base_unit, options)` in `schemas.py`, called from the service after kinds are resolved, raises `ValidationException(code="invalid_selling_option")` when:
- a `measured` option is on a `piece` product;
- a `fixed` option has `base_units_per_input_unit != priced_base_quantity`.

On update, use `model_fields_set` so omission preserves the cost basis while an explicit null clears it. A positive cost with a null basis remains allowed only for compatibility and is presented later as “basis not recorded,” never as a per-unit margin.

`derive_option_kind` is applied after sorting request options by `(sort_order, original_request_index)`. Create, update, import and migration therefore choose the same legacy default. This is migration compatibility only; it is not considered verified store data.

**Migration**

```python
def upgrade() -> None:
    op.add_column("selling_options", sa.Column("kind", sa.String(20), nullable=True))
    op.add_column("selling_options", sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("true")))
    op.add_column("products", sa.Column("cost_basis_base_quantity", sa.Integer(), nullable=True))
    op.execute("""
        UPDATE selling_options so SET kind = CASE
          WHEN p.base_unit IN ('gram', 'millilitre') AND so.id = (
              SELECT s2.id FROM selling_options s2 WHERE s2.product_id = so.product_id
              ORDER BY s2.sort_order ASC, s2.created_at ASC, s2.id ASC LIMIT 1)
          THEN 'measured' ELSE 'fixed' END
        FROM products p WHERE p.id = so.product_id
    """)
    op.alter_column("selling_options", "kind", nullable=False)
    op.create_check_constraint("chk_selling_options_kind", "selling_options", "kind IN ('measured', 'fixed')")
    op.create_check_constraint("chk_products_cost_basis_positive", "products", "cost_basis_base_quantity IS NULL OR cost_basis_base_quantity > 0")

def downgrade() -> None:
    op.drop_constraint("chk_products_cost_basis_positive", "products", type_="check")
    op.drop_column("products", "cost_basis_base_quantity")
    op.drop_constraint("chk_selling_options_kind", "selling_options", type_="check")
    op.drop_column("selling_options", "is_active")
    op.drop_column("selling_options", "kind")
```

**Import** — `SnapshotSellingOption.kind: SellingOptionKind | None = None`; `imports/service.py:208` sets `kind=opt.kind or derive_option_kind(<product base unit>, <lowest sort_order for that product>)`.

- [ ] **Step 1: Failing tests** in `tests/test_catalog.py`:
  - `test_selling_option_kinds_round_trip` — gram product with a measured option (1000 / ₹60 / 1000) and a fixed "25 kg sack" (25000 / ₹1,350 / 25000); response returns both kinds and `is_active: true`.
  - `test_kind_is_derived_when_omitted` — gram product, two options, no `kind`; first is `measured`, second `fixed`.
  - `test_measured_option_rejected_on_piece_product` → 422 `invalid_selling_option`.
  - `test_fixed_option_requires_equal_quantities` → 422 `invalid_selling_option`.
  - `test_cost_basis_round_trips` — `cost_price_paise=105000` and `cost_basis_base_quantity=25000` remain paired.
  - `test_old_client_may_omit_cost_basis` — response returns `null`, never an inferred value.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_catalog.py`. Expected: the new tests fail on a missing `kind` key.
- [ ] **Step 3:** Write the migration, model columns, schema fields, validator and deterministic import derivation. Do not change removal/reactivation behavior in this task.
- [ ] **Step 4:** Add `test_selling_option_kind_backfill` to `tests/test_migrations.py`, following the `migration_db` pattern at line 245: upgrade to `f4c8a21d9b70`, insert one gram product with two options and one piece product with one, upgrade to head, assert `measured`, `fixed`, `fixed`.
- [ ] **Step 5:** Run `./scripts/run_tests.sh`. Expected: all pass, 1 skipped.
- [ ] **Step 6:** Commit `feat(catalog): add option kind and explicit cost basis`.

**Acceptance criteria:** kinds round-trip, legacy derivation is deterministic, and a non-null cost estimate has a stored base-quantity basis.

---

## Task 1B: Stable option lifecycle without accidental reactivation

**Files:**
- Modify: `src/catalog/schemas.py`, `src/catalog/service.py`
- Test: `tests/test_catalog.py`

**Interfaces produced**

`ProductResponse.selling_options` contains active options only, preserving the meaning older Flutter clients already assume. Add `ProductResponse.retired_selling_options`, defaulting to an empty list, for audit/management UI. Standard product PATCH never reactivates a retired option; future reactivation requires a dedicated operation outside Phase A.

**Update algorithm** — replace `product.selling_options.clear()` and the recreate loop:

1. Lock the product with all options and build `existing` by ID.
2. Resolve submitted new-option kinds in deterministic `(sort_order, request_index)` order.
3. Update an existing active option in place and increment its version. If the submitted ID belongs to an inactive option, return `409 selling_option_inactive`; never set `is_active = true` implicitly.
4. Insert new options with `is_active = true`.
5. For each previously active row omitted from the request, deactivate it when any bill line references it; otherwise delete it.
6. Validate that at least one active option remains, then increment the product version once.
7. Serialize active and retired options into their separate response fields.

- [ ] **Step 1: Write failing tests**:
  - `test_removing_billed_option_moves_it_to_retired_options` — same ID, `is_active: false`, absent from `selling_options`.
  - `test_removing_unbilled_option_deletes_it`.
  - `test_update_preserves_option_id_and_increments_version`.
  - `test_update_rejects_product_with_no_active_option`.
  - `test_resubmitting_retired_option_does_not_reactivate_it` → 409 `selling_option_inactive`.
  - `test_legacy_round_trip_cannot_reactivate_retired_option` — GET, submit only `selling_options`, retired row stays retired.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_catalog.py`; confirm lifecycle tests fail.
- [ ] **Step 3:** Implement the in-place algorithm and split response fields.
- [ ] **Step 4:** Run `./scripts/run_tests.sh`; expected all pass.
- [ ] **Step 5:** Commit `feat(catalog): add stable selling option lifecycle`.

**Acceptance criteria:** billed options retain history, active clients never receive retired rows in the compatibility list, and no ordinary edit reactivates a retired option.

---

## Task 2: Billing enforces option kind

**Files:**
- Create: `alembic/versions/<rev>_bill_line_option_kind.py`
- Modify: `src/billing/models.py`, `src/billing/schemas.py`, `src/billing/service.py`, `src/catalog/service.py`, `src/imports/schemas.py`, `src/imports/service.py`, `src/shared/errors.py`
- Test: `tests/test_billing.py`, `tests/test_checkout.py`, `tests/test_migrations.py`

**Interfaces produced**

```python
# src/billing/models.py — BillLine
selling_option_kind: Mapped[str] = mapped_column(String(20), nullable=False)
product_base_unit: Mapped[str] = mapped_column(String(20), nullable=False)
# src/billing/schemas.py — BillLineResponse
selling_option_kind: Literal["measured", "fixed"]
product_base_unit: Literal["piece", "gram", "millilitre"]
```

`product_base_unit` is snapshotted so a client can state "uses 25 kg from stock" from the line alone.

```python
# src/shared/errors.py
class InvalidFixedQuantityException(ValidationException):      # 422 invalid_fixed_quantity
class SellingOptionInactiveException(ConflictException):       # 409 selling_option_inactive
```

```python
# src/billing/service.py
def _require_whole_packs(kind: str, base_quantity: int, pack_base_quantity: int) -> None:
    if kind == "fixed" and base_quantity % pack_base_quantity != 0:
        raise InvalidFixedQuantityException(
            message="This option is sold in whole packs",
            details={"pack_base_quantity": pack_base_quantity},
        )
```

Call sites:
- `add_line`, after the option lookup at line 366: raise `SellingOptionInactiveException` when `not selling_opt.is_active`; call `_require_whole_packs(selling_opt.kind, request.base_quantity, selling_opt.base_units_per_input_unit)`; pass `selling_option_kind=selling_opt.kind` and `product_base_unit=product.base_unit` to `BillLine(...)` at line 414. The merge branch at line 400 needs no extra check because both addends are whole multiples.
- `update_line_quantity`, before line 506: when `request.base_quantity != 0`, call `_require_whole_packs(line.selling_option_kind, request.base_quantity, line.base_units_per_input_unit)`.
- `_to_bill_response` at line 66 passes both new fields.
- `imports/service.py:239` sets `product_base_unit` from the imported product and `selling_option_kind` from the imported option's kind; `SnapshotBillLine` gains an optional `selling_option_kind` that wins when present.
- `CatalogService.update_product` rejects a base-unit change when either an `InventoryLedgerEntry` or any `BillLine` exists. The error is `422 base_unit_locked` with `details.reason` equal to `stock_history` or `bill_history`.

**Migration:** add both columns nullable; `UPDATE bill_lines bl SET selling_option_kind = so.kind FROM selling_options so WHERE so.id = bl.selling_option_id`; `UPDATE bill_lines bl SET product_base_unit = p.base_unit FROM products p WHERE p.id = bl.product_id`; set both not null; add `chk_bill_lines_selling_option_kind` and `chk_bill_lines_product_base_unit`. Downgrade drops the constraints and columns.

- [ ] **Step 1: Failing tests:**
  - `tests/test_billing.py::test_fixed_pack_rejects_fractional_quantity_on_add` — sack 25000; add `base_quantity: 12500` → 422 `invalid_fixed_quantity`, `details.pack_base_quantity == 25000`.
  - `::test_fixed_pack_rejects_fractional_quantity_on_patch` — add one sack, PATCH to 30000 → 422.
  - `::test_two_fixed_packs_priced_at_twice_pack_price` — 50000 → `line_total_paise == 270000`.
  - `::test_measured_line_prices_exactly` — 2500 g at 6000 per 1000 → 15000; 2355 g → 14130.
  - `::test_add_line_rejects_inactive_option` → 409 `selling_option_inactive`.
  - `::test_bill_line_response_includes_option_kind_and_base_unit`.
  - `tests/test_catalog.py::test_base_unit_change_rejected_after_draft_bill_line` — zero-stock product, draft line, then product PATCH → 422 `base_unit_locked`, `details.reason == "bill_history"`.
  - `tests/test_checkout.py::test_checkout_allows_line_on_option_deactivated_after_add` — add sack, deactivate it through a product PATCH, cash checkout → 200 and stock falls by 25000.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_billing.py tests/test_checkout.py`. Expected: fail.
- [ ] **Step 3:** Implement migration, column, exceptions, guard and the three call sites.
- [ ] **Step 4:** Add `test_bill_line_kind_and_base_unit_backfill` to `tests/test_migrations.py`.
- [ ] **Step 5:** Run `./scripts/run_tests.sh`. Expected: all pass.
- [ ] **Step 6:** Commit `feat(billing): enforce whole packs and snapshot option kind and base unit`.

---

## Task 3: Safe product deletion

**Files:**
- Create: `alembic/versions/<rev>_protect_inventory_ledger_history.py`
- Modify: `src/inventory/models.py` (change the product FK from `CASCADE` to `RESTRICT`)
- Modify: `src/catalog/router.py` (`delete_product`, line 100), `src/catalog/service.py` (`delete_product`, line 375)
- Test: `tests/test_catalog.py`, `tests/test_mutation_safety.py`, `tests/test_migrations.py`

**Interfaces produced**

```python
# router
async def delete_product(
    product_id: uuid.UUID,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> Response
# service
async def delete_product(db, tenant, product_id, expected_version: int, idempotency_key: uuid.UUID) -> None
```

Service order: claim idempotency (`http_method="DELETE"`, `route_template="/api/v1/products/{id}"`, hash of `path_params` and `preconditions={"if_match": expected_version}`); a non-owner claim returns immediately. Then `SELECT ... FOR UPDATE` the product; 404 if absent; `VersionConflictException` on a stale version; `ValidationException(code="product_in_use", details={"reason": "bill_history"})` when a bill line exists; the same code with `"stock_history"` when any `InventoryLedgerEntry` exists; delete; complete the claim with `response_code=204, response_body=""`; commit.

The migration drops the existing `inventory_ledger_entries.product_id` foreign key and recreates it with `ON DELETE RESTRICT`. The service check supplies a useful API error; PostgreSQL is the final protection against administrative, migration or future-code deletion paths.

- [ ] **Step 1: Failing tests** — rewrite `test_delete_product` at `tests/test_catalog.py:523` into:
  - `test_delete_unused_product` — created with `opening_stock_base_quantity: 0`; DELETE with `If-Match` and `Idempotency-Key` → 204; GET → 404.
  - `test_delete_refuses_product_with_stock_history` — created with opening stock 5 → 422 `product_in_use`, `details.reason == "stock_history"`; the ledger endpoint still returns one entry.
  - `test_delete_refuses_product_with_bill_history` → `details.reason == "bill_history"`.
  - `test_delete_requires_if_match` → 428; `test_delete_rejects_stale_version` → 409 `version_conflict`.
  - `tests/test_mutation_safety.py::test_delete_product_replay_is_idempotent` — same key twice → 204 both times.
  - `tests/test_migrations.py::test_database_restricts_product_delete_with_ledger_history` — direct SQL deletion raises an integrity error and the ledger row remains.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_catalog.py tests/test_mutation_safety.py`. Expected: fail.
- [ ] **Step 3:** Implement the migration, model FK and guarded/idempotent service deletion.
- [ ] **Step 4:** Run `./scripts/run_tests.sh`. Expected: all pass.
- [ ] **Step 5:** Commit `fix(catalog): protect stock history on product delete`.

---

## Task 4A: Store barcode assignment schema and generic product compatibility

**Files:**
- Create: `src/barcodes/__init__.py`, `src/barcodes/models.py`, `src/barcodes/service.py`, `alembic/versions/<rev>_store_barcode_assignments.py`, `tests/test_barcode_assignments.py`
- Modify: `alembic/env.py`, `src/catalog/models.py`, `src/catalog/service.py`, `src/imports/service.py`
- Test: `tests/test_catalog.py`, `tests/test_migrations.py`

**Interfaces produced**

```python
# src/barcodes/models.py
class StoreBarcodeAssignment(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "store_barcode_assignments"
    # columns exactly as the barcode contract table:
    # store_id, code(64), product_id, selling_option_id (nullable),
    # is_active, origin ('manual'|'catalog_import'), catalog_entry_id (nullable, no FK until T5A),
    # created_by_user_id, created_at, deactivated_at, deactivated_by_user_id
    # partial unique indexes:
    #   active (store_id, code)
    #   active generic (store_id, product_id) WHERE selling_option_id IS NULL
    #   active pack target (store_id, selling_option_id) WHERE selling_option_id IS NOT NULL
    # CheckConstraint("origin IN ('manual','catalog_import')")
```

Add database-enforced ownership keys:

- `products`: `UniqueConstraint("id", "store_id", name="uq_products_id_store")`;
- `selling_options`: `UniqueConstraint("id", "product_id", "store_id", name="uq_selling_options_id_product_store")`;
- assignment `(product_id, store_id)` → `products(id, store_id)`;
- assignment `(selling_option_id, product_id, store_id)` → `selling_options(id, product_id, store_id)`.

The composite option FK is nullable when `selling_option_id` is null. These constraints make cross-store and wrong-product assignments impossible even outside the service layer. Phase A intentionally allows one active generic code per product and one active code per fixed option; supporting aliases later requires an explicit contract change.

```python
# src/barcodes/service.py
class BarcodeAssignmentService:
    @staticmethod
    def normalize(code: str | None) -> str | None          # strip; None if empty; ValidationException if > 64
    @staticmethod
    async def set_product_code(db, tenant, product: Product, code: str | None,
                               origin: str = "manual", catalog_entry_id: uuid.UUID | None = None) -> None
    @staticmethod
```

`set_product_code` loads the target's single active generic row, returns when unchanged, otherwise deactivates it and inserts the new row. It maps every relevant unique-constraint race to `409 duplicate_barcode`. The assignment table is authoritative. `products.barcode` remains a transactional compatibility mirror: every service write updates both in the same transaction, while reads build `ProductResponse.barcode` from the active assignment. Add an assertion/test that the mirror never differs.

Catalog service changes:
- `create_product`: replace the direct duplicate check with `set_product_code`; still mirror the value to `product.barcode` in the same transaction.
- `update_product`: the barcode block calls `set_product_code` and updates the mirror.
- `_to_product_response` reads the generic barcode from the active assignment rather than trusting the mirror.
- `imports/service.py`: after products are flushed, insert a generic assignment for each imported barcode.

**Migration:** create the table and indexes, then

```sql
INSERT INTO store_barcode_assignments
  (id, store_id, code, product_id, selling_option_id, is_active, origin, created_by_user_id, created_at)
SELECT gen_random_uuid(), p.store_id, p.barcode, p.id, NULL, true, 'manual',
       (SELECT m.user_id FROM store_memberships m
         WHERE m.store_id = p.store_id AND m.membership_type = 'owner' LIMIT 1),
       now()
FROM products p WHERE p.barcode IS NOT NULL;
```

Downgrade drops the table. `products.barcode` and `ix_products_store_barcode` are untouched in both directions.

- [ ] **Step 1: Failing tests** in `tests/test_barcode_assignments.py`. Assert through the API where possible and through a direct `async_session_factory()` query for assignment rows:
  - `test_product_barcode_creates_generic_assignment`
  - `test_clearing_barcode_deactivates_assignment_and_frees_code`
  - `test_only_one_active_generic_code_per_product`
  - `test_product_response_uses_assignment_as_authority`
  - `test_database_rejects_cross_store_product_assignment`
  - `test_concurrent_assignment_of_same_code_has_one_winner` — two `asyncio.gather` product creates with the same barcode from two users of one store; exactly one 201 and one 409. Follow the harness in `tests/test_idempotency_concurrency.py`.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_barcode_assignments.py`. Expected: fail on the missing table.
- [ ] **Step 3:** Implement model, composite constraints, migration, generic-assignment service and product/import dual-write compatibility.
- [ ] **Step 4:** Add `test_barcode_assignment_backfill` to `tests/test_migrations.py`.
- [ ] **Step 5:** Run `./scripts/run_tests.sh`. Expected: all pass; `tests/test_catalog.py:98` (by-barcode lookup) still passes untouched.
- [ ] **Step 6:** Commit `feat(barcodes): add authoritative store product assignments`.

---

## Task 4B: Fixed-option barcode assignment and lifecycle

**Files:**
- Modify: `src/barcodes/service.py`, `src/catalog/schemas.py`, `src/catalog/service.py`
- Test: `tests/test_barcode_assignments.py`, `tests/test_catalog.py`

**Interfaces produced**

```python
class SellingOptionInput(BaseModel):
    barcode: str | None = Field(default=None, max_length=64)

class SellingOptionResponse(BaseModel):
    barcode: str | None

class BarcodeAssignmentService:
    @staticmethod
    async def set_option_code(db, tenant, product: Product, option: SellingOption, code: str | None) -> None: ...

    @staticmethod
    async def deactivate_for_option(db, tenant, option_id: uuid.UUID) -> None: ...
```

Only a fixed option may have a barcode. Setting or changing it deactivates that option's previous assignment and inserts the replacement atomically. Retiring or deleting an option deactivates its assignment first. Product responses populate active option barcodes with one assignment query; retired options retain no resolvable barcode.

- [ ] **Step 1: Write failing tests**:
  - `test_pack_barcode_creates_option_assignment`.
  - `test_pack_barcode_conflicts_with_other_product_barcode` → 409 `duplicate_barcode` with the holder IDs.
  - `test_product_barcode_conflicts_with_pack_barcode`.
  - `test_barcode_on_measured_option_rejected` → 422 `invalid_selling_option`.
  - `test_deactivating_option_deactivates_its_barcode`.
  - `test_database_rejects_option_assignment_for_wrong_product`.
  - `test_only_one_active_code_per_fixed_option`.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_barcode_assignments.py tests/test_catalog.py`; confirm failures.
- [ ] **Step 3:** Implement option assignment, lifecycle hooks and response mapping.
- [ ] **Step 4:** Run the full gate; expected all pass.
- [ ] **Step 5:** Commit `feat(barcodes): assign codes to fixed selling options`.

---

## Task 5A: Shared-catalogue storage and source governance

**Files:**
- Create: `src/barcodes/catalog_models.py`, `alembic/versions/<rev>_shared_barcode_catalog.py`, `tests/test_shared_barcode_catalog.py`
- Modify: `alembic/env.py`

**Interfaces produced**

```python
# src/barcodes/catalog_models.py
class SharedBarcodeCatalogSource(Base):
    __tablename__ = "shared_barcode_catalog_sources"
    # key (PK), display_name, licence_name, licence_url, attribution_text,
    # permitted_use ('pending'|'approved'|'blocked'), created_at, updated_at

class SharedBarcodeCatalogEntry(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "shared_barcode_catalog_entries"
    # code(64), suggested_name(255), brand, suggested_category, net_content_value, net_content_unit,
    # source_key FK to shared_barcode_catalog_sources.key,
    # source_record_ref, confidence, last_verified_at, first_ingested_at, updated_at, status
    # UniqueConstraint("code", "source_key"); Index on code
    # checks: confidence IN ('high','medium','low'); status IN ('active','withdrawn');
    #         net_content_unit IS NULL OR net_content_unit IN ('gram','millilitre','piece')
```

Only sources with `permitted_use = 'approved'` are eligible for resolution. The same migration adds the foreign key `store_barcode_assignments.catalog_entry_id → shared_barcode_catalog_entries.id ON DELETE SET NULL`. Nothing in `src/` writes sources or entries; ingestion remains out of scope and tests insert fixtures directly.

- [ ] **Step 1: Write failing migration/model tests**:
  - `test_catalog_entry_requires_registered_source`.
  - `test_catalog_entry_unique_per_code_and_source`.
  - `test_catalog_entry_validates_confidence_status_and_unit`.
  - `test_assignment_catalog_provenance_sets_null_when_entry_deleted`.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_shared_barcode_catalog.py`; confirm the missing tables fail.
- [ ] **Step 3:** Implement source and entry models, constraints, migration and Alembic discovery imports.
- [ ] **Step 4:** Run the full gate; expected all pass.
- [ ] **Step 5:** Commit `feat(barcodes): add governed shared catalogue storage`.

---

## Task 5B: Deterministic barcode resolution API

**Files:**
- Create: `src/barcodes/schemas.py`, `src/barcodes/router.py`, `tests/test_barcode_resolution.py`
- Modify: `src/barcodes/service.py`, `src/main.py`, `src/catalog/schemas.py`, `src/catalog/service.py`

**Interfaces produced**

```python
# src/barcodes/schemas.py
class CatalogSuggestion(BaseModel):
    catalog_entry_id: uuid.UUID
    code: str
    suggested_name: str
    brand: str | None
    suggested_category: str | None
    net_content_value: int | None
    net_content_unit: Literal["gram", "millilitre", "piece"] | None
    source: str
    confidence: Literal["high", "medium", "low"]
    last_verified_at: datetime | None

class StoreAssignmentResolution(BaseModel):
    resolution: Literal["store_assignment"]
    product: ProductResponse
    selling_option_id: uuid.UUID | None

class CatalogSuggestionResolution(BaseModel):
    resolution: Literal["catalog_suggestion"]
    suggestion: CatalogSuggestion

class UnknownResolution(BaseModel):
    resolution: Literal["unknown"]

BarcodeResolution = Annotated[
    StoreAssignmentResolution | CatalogSuggestionResolution | UnknownResolution,
    Field(discriminator="resolution"),
]
```

```python
# src/barcodes/router.py — prefix /api/v1/barcodes
@barcodes_router.get("/resolve", response_model=BarcodeResolution)
async def resolve_barcode(code: str, tenant = Depends(require_permission("catalog.read")), db = Depends(get_db_session))
# src/barcodes/service.py
class BarcodeResolutionService:
    @staticmethod
    async def resolve(db, tenant, code: str) -> BarcodeResolution
```

`resolve` algorithm:
1. Normalize. An empty code is `unknown`.
2. Load the active assignment for `(tenant.store_id, code)`. Return it only when its product is in the store and, for a pack, its option is still active. A stale pack assignment is ignored; never substitute a different generic barcode belonging to that product.
3. In a nested read savepoint, select active catalogue rows from approved sources for the same scanned code, ordered by confidence then verification recency. An isolated catalogue-query error rolls back the savepoint, logs a warning and degrades to `unknown`. A database-wide connection failure remains `503`; the plan does not promise that one PostgreSQL database survives its own outage.
4. Return `unknown`.

`CatalogService.get_by_barcode` is a compatibility endpoint and resolves **generic assignments only**. A fixed-option code returns 404 there; only `/api/v1/barcodes/resolve` may resolve a pack. This prevents the current Flutter app from silently applying the product's default option to a scanned pack.

Add `ProductCreateRequest.catalog_entry_id`. Saving a confirmed suggestion sets assignment origin to `catalog_import`; a missing or withdrawn entry stores null provenance without blocking product creation.

- [ ] **Step 1: Failing tests** in `tests/test_barcode_resolution.py`:
  - `test_store_assignment_wins_over_catalog`
  - `test_pack_code_resolves_to_option`
  - `test_catalog_only_code_returns_suggestion_without_ids` — assert the body has no `product` and no `selling_option_id`, and has `source`, `confidence`, `last_verified_at`.
  - `test_unknown_code_returns_200_unknown`
  - `test_other_store_assignment_is_invisible`
  - `test_deactivated_pack_does_not_resolve_as_pack`
  - `test_deactivated_pack_does_not_fall_back_to_different_generic_code`
  - `test_legacy_product_lookup_rejects_pack_code`
  - `test_withdrawn_catalog_entry_does_not_resolve`
  - `test_catalog_ranking_prefers_confidence_then_recency`
  - `test_isolated_catalog_failure_degrades_to_unknown_and_session_recovers`.
  - `test_catalog_from_unapproved_source_does_not_resolve`.
  - `test_resolve_requires_catalog_read`
  - `test_create_product_from_suggestion_records_origin` — POST a product with `catalog_entry_id`; its assignment row has `origin = 'catalog_import'`.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_barcode_resolution.py`. Expected: fail with 404 on the route.
- [ ] **Step 3:** Implement schemas, resolver, savepoint isolation, router registration, confirmed-import provenance and the generic-only compatibility lookup.
- [ ] **Step 4:** Run `./scripts/run_tests.sh`. Expected: all pass.
- [ ] **Step 5:** Commit `feat(barcodes): add deterministic barcode resolution`.

---

## Task 6: Receipt-oriented stock input

**Files:**
- Create: `alembic/versions/<rev>_ledger_receipt_fields.py`
- Modify: `src/inventory/models.py`, `src/inventory/schemas.py`, `src/inventory/service.py`
- Test: `tests/test_inventory.py`, `tests/test_migrations.py`

**Interfaces produced**

```python
# src/inventory/schemas.py
class PackStockReceiptInput(BaseModel):
    kind: Literal["pack"]
    selling_option_id: uuid.UUID
    pack_count: int = Field(gt=0)
    total_cost_paise: int | None = Field(default=None, ge=0)

class CustomStockReceiptInput(BaseModel):
    kind: Literal["custom"]
    # JSON string, parsed with Decimal; never binary floating point.
    input_quantity: str = Field(min_length=1, max_length=32)
    input_unit: Literal["piece", "gram", "kilogram", "millilitre", "litre"]
    total_cost_paise: int | None = Field(default=None, ge=0)

StockReceiptInput = Annotated[
    PackStockReceiptInput | CustomStockReceiptInput,
    Field(discriminator="kind"),
]

class StockAdjustmentRequest(BaseModel):
    delta_base_quantity: int | None = None
    receipt: StockReceiptInput | None = None
    # Legacy adjustment/correction: delta is required and receipt is absent.
    # Receipt addition: receipt is required and delta must be absent; backend computes it.

class LedgerEntryResponse(BaseModel):
    ...
    receipt_kind: Literal["pack", "custom"] | None = None
    receipt_selling_option_id: uuid.UUID | None = None
    receipt_input_quantity: str | None = None
    receipt_input_unit: str | None = None
    receipt_unit_label: str | None = None
    receipt_unit_base_quantity: int | None = None
    receipt_total_cost_paise: int | None = None
```

Ledger columns mirror those response fields and are nullable; `receipt_input_quantity` uses `NUMERIC(18, 6)` rather than float, and `receipt_selling_option_id` uses `ON DELETE SET NULL`. `delta_base_quantity` remains the authoritative normalized result.

**Backend conversion**

- Pack: lock/load the active fixed option belonging to this store and product; compute `delta = pack_count * option.base_units_per_input_unit`; snapshot count, label and conversion.
- Custom: parse `input_quantity` with `Decimal`; select a conversion of 1 for base units or 1000 for kilogram/litre; require the unit family to match the product base unit; multiply exactly and reject when the result is not a positive integer base quantity.
- Use `422 invalid_stock_receipt` for incompatible units, inactive/wrong options, float-like invalid strings, zero/negative values, overflow, or nonrepresentable quantities.
- The computed delta, receipt snapshots, cached product balance and ledger row are written in the existing single idempotent transaction. `product.cost_price_paise` and `cost_basis_base_quantity` are not changed.

- [ ] **Step 1: Failing tests** in `tests/test_inventory.py`:
  - `test_pack_receipt_computes_delta_and_records_input` — `pack_count: 2` for a 25 kg sack; backend records +50000 g, count 2, conversion 25000 and total cost.
  - `test_custom_receipt_converts_exact_decimal` — `input_quantity: "7.5"`, `input_unit: "kilogram"`; backend records +7500 g and preserves 7.5/kg.
  - `test_receipt_rejected_on_correction` → 422.
  - `test_receipt_rejects_client_supplied_delta` — receipt plus `delta_base_quantity` → 422.
  - `test_custom_receipt_rejects_unrepresentable_quantity` — `0.0005 kilogram` → 422 with no stock change.
  - `test_piece_receipt_rejects_fraction` — `1.5 piece` → 422.
  - `test_custom_receipt_rejects_wrong_unit_family` — litre for a gram product → 422.
  - `test_receipt_rejects_option_of_another_product` → 422 `invalid_stock_receipt`.
  - `test_receipt_rejects_inactive_pack_option` → 422.
  - `test_receipt_does_not_change_product_cost_price`.
  - The existing `test_stock_adjustments_and_idempotency` passes unchanged.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_inventory.py`. Expected: fail.
- [ ] **Step 3:** Implement migration, discriminated schemas, exact Decimal conversion helper, locked option validation and atomic ledger mapping.
- [ ] **Step 4:** Run `./scripts/run_tests.sh`. Expected: all pass.
- [ ] **Step 5:** Commit `feat(inventory): record receipt unit and purchase cost on stock additions`.

---

## Task 7: Documentation and import verification

**Files:**
- Modify: `README.md` (backend), `../docs/architecture/entity-relationship-diagram.md`
- Test: `tests/test_imports.py`

- [ ] **Step 1: Failing tests:**
  - `test_snapshot_without_kinds_imports_with_derived_kinds` — the product response after import shows `measured` then `fixed` for a gram product.
  - `test_imported_barcode_resolves` — `GET /api/v1/barcodes/resolve?code=` returns `store_assignment`.
  - `test_imported_bill_lines_carry_option_kind`.
- [ ] **Step 2:** Run `./scripts/run_tests.sh tests/test_imports.py`; fix any gap left by T1A–T5B.
- [ ] **Step 3:** Update the backend README: routes `GET /api/v1/barcodes/resolve` and `DELETE /api/v1/products/{id}` (headers), the `receipt` body, and error codes `invalid_selling_option`, `invalid_fixed_quantity`, `selling_option_inactive`, `invalid_stock_receipt`, `duplicate_barcode` details, `product_in_use` reasons. Remove `selling_option_in_use`.
- [ ] **Step 4:** Update the ERD: product cost basis; option kind/lifecycle; bill-line kind/base-unit snapshots; all receipt-input snapshot columns; `STORE_BARCODE_ASSIGNMENTS`, `SHARED_BARCODE_CATALOG_SOURCES` and `SHARED_BARCODE_CATALOG_ENTRIES`; composite ownership FKs and delete restrictions.
- [ ] **Step 5:** Run `./scripts/run_tests.sh`, then `graphify update .` from the repository root.
- [ ] **Step 6:** Commit `docs: record selling-option, barcode and receipt contracts`.

## Phase Exit Gate

- `./scripts/run_tests.sh` passes with `alembic check` clean.
- From an empty database, `alembic upgrade head` then `alembic downgrade f4c8a21d9b70` both succeed.
- A direct SQL attempt to delete a product with ledger history fails at the FK.
- Current Flutter can still read product responses; retired options are never included in its active compatibility list, and the legacy barcode endpoint never treats a pack code as a generic scan.
- The development backend is redeployed before Phase B starts.
