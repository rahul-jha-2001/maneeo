# Loose and Packaged Selling Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Complete and verify one task before starting the next, and commit each task separately.

**Status:** Awaiting review. Coding is not authorized until this plan is approved and an execution method is chosen.  
**Written:** 2026-10-12, against monorepo commit `2d945ad`  
**Goal:** Let a shop configure a product once and sell it loose or in fixed packs from one stock pool, with pack barcodes, receipt-style stock entry and exact arithmetic end to end.

**Architecture:** The backend stays authoritative. Selling options gain an explicit kind and lifecycle, barcodes move to a store-scoped assignment table with a read-only shared catalogue behind it, and stock entry records how goods arrived. Flutter maps those contracts into typed domain objects, then rebuilds product setup, stock receipt, the quantity sheet and the cart on top of them.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy 2 async, Alembic, PostgreSQL 17, Pydantic 2; Flutter (Material 3), Dart, Riverpod, Drift, mobile_scanner.

**Specs:**
- [`../specs/2026-10-12-product-entry-stock-and-billing-workflow.md`](../specs/2026-10-12-product-entry-stock-and-billing-workflow.md) — product and UX authority
- [`../specs/2026-10-12-barcode-resolution-contract.md`](../specs/2026-10-12-barcode-resolution-contract.md) — barcode data and API contract

## Detailed Phase Plans

This document is the entry point: decisions, constraints, traceability and the task contracts. Each phase has a detailed plan with a graph-derived impact map, exact signatures, named tests and commit messages. Execute from the phase plans.

| Phase | Tasks | Detailed plan |
|---|---|---|
| A — Backend contract | 1–7 | [`2026-10-12-phase-a-backend-contract-plan.md`](2026-10-12-phase-a-backend-contract-plan.md) |
| B — Flutter domain | 8–9 | [`2026-10-12-phase-b-flutter-domain-plan.md`](2026-10-12-phase-b-flutter-domain-plan.md) |
| C and D — Product setup and stock receipt | 10–13 | [`2026-10-12-phase-c-d-product-setup-and-stock-plan.md`](2026-10-12-phase-c-d-product-setup-and-stock-plan.md) |
| E — Billing | 14–16 | [`2026-10-12-phase-e-billing-plan.md`](2026-10-12-phase-e-billing-plan.md) |
| F — Verification | 17 | This document |

Where a phase plan and this document differ on a detail, the phase plan is newer and wins.

## Reading Order

1. This plan's Decisions, Global Constraints and Source Traceability sections.
2. The workflow spec, then the barcode contract.
3. The research report [`../research/2026-10-12-loose-and-packaged-retail-research.md`](../research/2026-10-12-loose-and-packaged-retail-research.md) for rationale only.
4. The task you are executing. Each task lists its own files and interfaces.

The earlier [`2026-10-11-product-form-base-unit-and-selling-options-remediation.md`](2026-10-11-product-form-base-unit-and-selling-options-remediation.md) is superseded by this plan. Do not execute it.

## Decisions

| # | Decision | Source |
|---|---|---|
| D1 | Storage and API keep `base_unit = piece`. The UI says "item". No rename migration. | Owner, 2026-10-12 |
| D2 | Barcodes use a store-scoped assignment table, with a shared catalogue for suggestions only. | Barcode contract |
| D3 | Existing development options are backfilled mechanically so the migration can run; the result is not treated as verified business data. Development data may be recreated. | Migration compatibility decision; the owner asked not to spend product effort on legacy classification |
| D4 | Cost price stays on the product form as a provisional estimate. Its basis is persisted explicitly rather than inferred from a later default option. Stock receipt adds an optional actual total purchase cost and does not silently rewrite the estimate. | Owner, 2026-10-12 |
| D5 | Opening stock stays on the product form, with its own unit selector that is independent of the sale unit. | Research change 2; owner (no receipt screen yet) |
| D6 | Line totals use integer half-up rounding once, at the line boundary. This is the existing `price_for_base_quantity` and Dart `priceForBaseQuantity`; it is now the documented rule. | Research gap on rounding; current code |
| D7 | A bill line stores the option kind and product base unit as snapshots in addition to the existing names, conversion, price basis and exact base quantity. Product base unit becomes immutable after either ledger or bill-line history exists. | Spec "Bill line"; base-unit audit |
| D8 | An option referenced by any bill line is deactivated on removal, not deleted and not rejected. Checkout of a draft that already holds a line on a deactivated option is allowed. | Research change 5 |
| D9 | A product with any ledger entry or bill line cannot be deleted. | Code finding: ledger rows cascade on product delete |
| D10 | No category or jurisdiction policy engine in this plan. Guardrails are copy-only. A compliance review is a launch gate, not a task here. | Research priority 5 |

## Global Constraints

- Money is integer paise. Quantity is an integer in the product base unit. No `double` or `float` in any calculation that feeds a stored or displayed amount.
- Base units are exactly `piece`, `gram`, `millilitre`. Kilogram and litre are input and display conversions of 1000.
- Every backend mutation requires `Idempotency-Key`, uses `ScopedIdempotency` with `canonical_request_hash`, and runs in one transaction. Updates to versioned rows require `If-Match`.
- Every query is filtered by `tenant.store_id`. New routes use `require_permission`.
- Errors use the existing envelope `{"error": {"code", "message", "details"}}`.
- Draft bills never reserve or decrement stock. Checkout stays one ACID transaction that locks the bill, then products in ascending UUID order.
- Bill-line snapshots are never rewritten by later catalogue edits.
- The base unit cannot change after the first ledger entry or bill line, including a line on a draft bill.
- Flutter: minimum 48 × 48 logical-pixel targets, usable at 360 × 640 with the keyboard open and at 200% text scale, and no state shown by color alone.
- Copy: never use cigarettes or loose edible oil as an example. Never describe the phone as a measuring instrument. Never promise that a sealed pack is available.
- The spec wins over a mockup wherever they conflict.
- Documentation lives only under `docs/`.

**Commands**

- Backend, full gate: `cd backend && ./scripts/run_tests.sh`
- Backend, focused: `cd backend && ./scripts/run_tests.sh tests/test_catalog.py`
- Flutter, focused: `cd app && flutter test --concurrency=1 --no-pub test/<path>`
- Flutter, static: `cd app && flutter analyze`
- After any code change: `graphify update .` from the repository root.

## Review Focus

Input classes the specs imply that are most likely to hurt a shopkeeper. Each is pinned to a test in the task named.

1. A fractional count of a fixed pack, sent through add-line or through the line-quantity PATCH — rejected, never billed at a fraction of the pack price. (T2)
2. A scan of a pack barcode whose option has since been deactivated — never adds that pack. (T5, T15)
3. Two staff assigning the same code to different products at the same moment — exactly one succeeds. (T4)
4. A typed quantity the base unit cannot hold, such as `0.0005 kg`, or one with many decimals, such as `2.355 kg` — rejected or priced exactly, with the preview equal to the server total. (T14)
5. A legacy option whose input unit differs from its priced quantity — the preview still equals the server total. (T14)
6. A retired option returned by an API and submitted by an older client — it stays retired unless a dedicated reactivation operation is used. (T1)
7. A stock receipt whose displayed amount cannot convert exactly to the product base unit — it is rejected without changing stock. (T6)

## Source Traceability

### Research

| Finding | Where it lands |
|---|---|
| One stock pool, many ways to receive and sell; no `is_loose_product` flag | T1 kinds; Global Constraints |
| Measured versus fixed are distinct; a pack price is independent of the loose price | T1, T11, T12 |
| Opening stock and low-stock alert independent of the sale quantity (change 2) | T11 |
| Cost belongs with receipt; label the basis on the form (change 3) | D4, T6, T11, T13 |
| Pack-specific barcodes; deterministic dispatch; ambiguous never guesses (change 4) | T4, T5, T15 |
| Deactivate referenced options instead of deleting (change 5) | D8, T1, T12 |
| Policy and copy guardrails for oil and tobacco (change 6) | D10, Global Constraints, T10, T17 |
| Append-only ledger, cached balance updated in the same transaction | Preserved; T3 closes the delete hole |
| Exact arithmetic, one rounding rule at the line boundary | D6, T14 |
| Barcode resolution returns product and optional option | T5 |
| Returns reverse the original line snapshot | Enabled by D7; returns themselves are out of scope |
| Presets and Custom are exclusive; one editable source of truth | T11, T14 |
| Cart line shows commercial and stock meaning | T16 |
| Shortage keeps the requested amount visible and offers inline correction | T16 |
| 48 dp targets, 200% text, sheet above keyboard | T10–T16 acceptance; T17 |
| Uncertain network keeps the same idempotency key | Preserved in every Flutter mutation task |
| MVP exclusions: sealed-pack tracking, lots, expiry, density, scales, GS1 variable-measure, catch-weight, FIFO cost | Out of scope below |

### Current code

| Finding (2026-10-12 read) | Task |
|---|---|
| `SellingOption` has no kind, barcode or active flag — `store/backend/src/catalog/models.py` | T1, T4 |
| Update clears and recreates every option row — `store/backend/src/catalog/service.py` | T1 |
| Removing an in-use option is rejected with `selling_option_in_use` | T1 |
| `add_line` and line PATCH accept any positive base quantity — `store/backend/src/billing/service.py` | T2 |
| `delete_product` only checks bill lines; ledger rows cascade; no `If-Match` or idempotency | T3 |
| Barcode lives only on `products`; lookup is `GET /products/by-barcode/{code}` | T4, T5 |
| Stock adjustment takes a raw base-unit integer — `inventory_controller.dart`, `stock_entry_sheet.dart` | T6, T13 |
| Opening stock is multiplied by the regular-sale unit — `product_form_page.dart` `_stockUnitMultiplier` | T11 |
| Quantity sheet previews `quantity × price` in `double` and lets packs take decimals — `quantity_sheet.dart` | T14 |
| `requiresQuantity` exists twice — `billing_controller.dart`, `billing_workspace_controller.dart` | T9 |
| `product_form_page.dart` is 1,480 lines in one file | T10 |
| Checkout sums stored line totals and required stock per product — `checkout_service.py` | Preserved; T2 keeps stored totals canonical |

### Mockups

| Mockup | Use | Conflict resolved in favor of the spec |
|---|---|---|
| `docs/inventory/assets/product-entry-and-stock-workflow-v1.png` | T10–T13 layout | The mockup has no cost or opening-stock fields; D4 and D5 add a "Stock and cost" section |
| `docs/inventory/assets/product-to-billing-workflow-v1.png` | T14–T16 layout | Loose lines show a −/+ stepper in the mockup; measured lines are edited through the sheet. "47.5 kg will remain" becomes "47.5 kg available afterward" because drafts do not reserve stock |
| `docs/inventory/assets/product-form-selling-options-flow-v1.png` | Historical only | Single long form, "Per piece", cost per sale amount, and "removes 25,000 g" are all superseded |
| `app/.impeccable/mocks/decision/inventory-home-v1.png`, `inventory-scan-found-v1.png` | Not implemented here | "Loose sale" filter, a tobacco example, and stock shown as "14 packs" contradict the research; inventory home is out of scope |

### Earlier remediation plan

| Earlier task | Status |
|---|---|
| 1 Explicit option identity | Present in code (`SellingOptionInput.id`); kept |
| 2 Separate primary from additional options | Present in code; replaced by default-option semantics in T11 |
| 3 Stock-method and regular-sale UX | Present in code; reworked in T10 and T11 |
| 4 Optional pack-size management | Present in code; reworked in T12 with barcode and deactivation |
| 5 Base-unit lock from ledger presence | Present in code; kept and re-verified in T10 |
| 6 Cross-feature compatibility checks | Folded into T9 and T15 |

"Present in code" was checked by reading the files, not by running the suite. T8's first step runs the suite to confirm the baseline.

## Out of Scope

Returns and refunds; sealed or open package-instance tracking; lots, batches and expiry; serial numbers; multi-level cartons; density conversion; electronic scales; weight- or price-encoded barcodes; FIFO or average-cost profit; any scraper, connector or source for the shared catalogue; category or jurisdiction policy enforcement; the inventory home redesign; offline mutation.

---

## Phase A — Backend contract

### Task 1: Selling-option kind and lifecycle

**Purpose:** Every option states whether it is measured or fixed and whether it is still offered.

**Prerequisites:** None. Alembic head is `f4c8a21d9b70`.

**Files:**
- Create: `store/backend/alembic/versions/<rev>_selling_option_kind_and_active.py`
- Modify: `store/backend/src/catalog/models.py`, `store/backend/src/catalog/schemas.py`, `store/backend/src/catalog/service.py`, `store/backend/src/shared/errors.py`
- Test: `store/backend/tests/test_catalog.py`, `store/backend/tests/test_migrations.py`

**Interfaces and invariants:**
- Produces: `selling_options.kind` (`measured` | `fixed`, not null), `selling_options.is_active` (boolean, not null, default true). `SellingOptionInput` and `SellingOptionResponse` gain `kind`; the response gains `is_active`.
- Meaning of existing integers. Measured: `price_paise` buys `priced_base_quantity`; `base_units_per_input_unit` is the default entry unit. Fixed: `base_units_per_input_unit` is the contained quantity and must equal `priced_base_quantity`; `price_paise` is the pack price.
- API validation, error `422 invalid_selling_option`: a `piece` product has only fixed options; a fixed option has equal conversion and priced quantity; at least one option is active.
- Database check constraint covers only the `kind` values, so legacy rows cannot block the migration.
- Migration backfill: on a `gram` or `millilitre` product the option with the lowest `sort_order` becomes `measured`; every other row becomes `fixed`.
- Update no longer clears and recreates rows. Options are matched by `id`: active matched rows are updated in place; new rows are inserted; a missing row is deleted when unused and otherwise retired. Ordinary product PATCH never reactivates a retired row.
- `selling_option_in_use` is no longer raised.
- Preserves: stable option IDs, `sort_order` ordering, product `If-Match`, idempotency replay.

- [ ] Step 1: Write failing tests: create with kinds round-trips; measured on a `piece` product is rejected; fixed with unequal quantities is rejected; removing a billed option leaves it inactive with the same ID; removing an unbilled option deletes it; an untouched option keeps its ID and gains one version; a request that leaves no active option is rejected.
- [ ] Step 2: Run `./scripts/run_tests.sh tests/test_catalog.py` and confirm they fail on the missing field.
- [ ] Step 3: Add the migration with backfill and downgrade, the model columns, schema fields and validators, and the in-place update.
- [ ] Step 4: Add a migration test: upgrade a database holding one gram product with two options and one piece product; assert the kinds.
- [ ] Step 5: Run the full gate and commit.

**Acceptance criteria:**
- The compatibility `selling_options` list contains active options only; retired rows are returned separately for audit/management.
- An option that appears on any bill can be removed from the product and still exists, inactive.
- `alembic check` is clean and downgrade restores the previous schema.

**Verification:** `./scripts/run_tests.sh` → all pass, 1 skipped (emulator smoke).

### Task 2: Billing enforces option kind

**Purpose:** A pack is always sold whole, and a bill line remembers what kind of sale it was.

**Prerequisites:** T1.

**Files:**
- Create: `store/backend/alembic/versions/<rev>_bill_line_option_kind.py`
- Modify: `store/backend/src/billing/models.py`, `store/backend/src/billing/schemas.py`, `store/backend/src/billing/service.py`, `store/backend/src/shared/errors.py`
- Test: `store/backend/tests/test_billing.py`, `store/backend/tests/test_checkout.py`, `store/backend/tests/test_migrations.py`

**Interfaces and invariants:**
- Produces: `bill_lines.selling_option_kind` and `bill_lines.product_base_unit` (not null; existing rows backfilled from the option and product), both returned on `BillLineResponse`.
- `add_line`: an inactive option returns `409 selling_option_inactive`. A fixed option requires `base_quantity % base_units_per_input_unit == 0`, else `422 invalid_fixed_quantity` with `details.pack_base_quantity`.
- `update_line_quantity`: the same multiple rule, using the line's snapshotted kind and conversion. Zero still deletes the line.
- Lines still merge only when product, option and price snapshot match.
- Preserves: checkout sums stored `line_total_paise`; no recalculation from the live catalogue.

- [ ] Step 1: Write failing tests: half a pack through add-line is rejected; half a pack through PATCH is rejected; two packs are accepted and priced at twice the pack price; a measured line accepts 2,500 g at ₹60 per 1,000 g and totals 15,000 paise; adding an inactive option is rejected; a draft that already holds a line on a now-inactive option still checks out.
- [ ] Step 2: Run `./scripts/run_tests.sh tests/test_billing.py tests/test_checkout.py` and confirm the failures.
- [ ] Step 3: Add the migration, column, response field and the two guards.
- [ ] Step 4: Run the full gate and commit.

**Acceptance criteria:**
- No request path stores a bill line whose base quantity is a fraction of a fixed pack.
- Every bill line response states its kind.

**Verification:** `./scripts/run_tests.sh` → all pass.

### Task 3: Safe product deletion

**Purpose:** Deleting a product can never erase stock history.

**Prerequisites:** None.

**Files:**
- Create: `store/backend/alembic/versions/<rev>_protect_inventory_ledger_history.py`
- Modify: `store/backend/src/inventory/models.py`
- Modify: `store/backend/src/catalog/router.py`, `store/backend/src/catalog/service.py`
- Test: `store/backend/tests/test_catalog.py`, `store/backend/tests/test_mutation_safety.py`

**Interfaces and invariants:**
- `DELETE /api/v1/products/{product_id}` requires `If-Match` and `Idempotency-Key`, locks the product row, and returns `204`.
- Returns `422 product_in_use` when any bill line **or any inventory ledger entry** references the product. `details.reason` is `bill_history` or `stock_history`.
- A stale version returns `409 version_conflict`; a missing header returns `428 precondition_required`.
- PostgreSQL changes `inventory_ledger_entries.product_id` from `ON DELETE CASCADE` to `ON DELETE RESTRICT`; the service supplies the friendly error but the database protects history for every deletion path.

- [ ] Step 1: Write failing tests: a product created with opening stock cannot be deleted; a product with a correction entry cannot be deleted; a never-stocked, never-billed product is deleted; a replayed key returns the same result; a stale `If-Match` conflicts.
- [ ] Step 2: Run `./scripts/run_tests.sh tests/test_catalog.py tests/test_mutation_safety.py` and confirm the failures.
- [ ] Step 3: Implement the guard, the lock, the precondition and the idempotency claim.
- [ ] Step 4: Run the full gate and commit.

**Acceptance criteria:** After any delete attempt, the ledger row count for a product with history is unchanged.

**Verification:** `./scripts/run_tests.sh` → all pass.

### Task 4: Store barcode assignments

**Purpose:** One authoritative, store-scoped answer for every scanned code, including pack codes.

**Prerequisites:** T1.

**Files:**
- Create: `store/backend/src/barcodes/__init__.py`, `store/backend/src/barcodes/models.py`, `store/backend/src/barcodes/service.py`, `store/backend/alembic/versions/<rev>_store_barcode_assignments.py`, `store/backend/tests/test_barcode_assignments.py`
- Modify: `store/backend/src/catalog/schemas.py`, `store/backend/src/catalog/service.py`, `store/backend/alembic/env.py` (model import)
- Test: `store/backend/tests/test_catalog.py`, `store/backend/tests/test_migrations.py`

**Interfaces and invariants:**
- Produces table `store_barcode_assignments` with partial unique indexes for active `(store_id, code)`, active generic target and active fixed-option target. Composite foreign keys enforce that product, option and store agree.
- Produces `BarcodeAssignmentService.normalize(code) -> str`, `set_product_code(db, tenant, product, code | None)`, `set_option_code(db, tenant, product, option, code | None)`. All run inside the caller's transaction.
- The assignment table is authoritative. `products.barcode` stays as a temporary compatibility mirror written in the same transaction; `ProductResponse.barcode` is sourced from the assignment.
- `SellingOptionInput.barcode` (optional, fixed options only) and `SellingOptionResponse.barcode`. A barcode on a measured option returns `422 invalid_selling_option`.
- Reassigning or clearing a code deactivates the old row and stamps `deactivated_at` and `deactivated_by_user_id`. Deactivating an option (T1) deactivates its pack assignment in the same transaction.
- A collision returns `409 duplicate_barcode` with `details.product_id` and `details.selling_option_id` of the holder. A unique-index violation from a concurrent writer is mapped to the same error.
- Migration copies every non-null `products.barcode` into one generic assignment with `origin = manual`.

- [ ] Step 1: Write failing tests: a product code creates one generic assignment; a pack code creates an assignment with the option ID; a pack code equal to another product's code is rejected with the holder named; clearing a code deactivates the row and frees the code; a barcode on a measured option is rejected; two concurrent requests assigning one code produce exactly one success (Review Focus 3).
- [ ] Step 2: Run `./scripts/run_tests.sh tests/test_barcode_assignments.py` and confirm the failures.
- [ ] Step 3: Add the model, migration with data copy and downgrade, the service, and the calls from product create and update.
- [ ] Step 4: Add the migration test for the data copy.
- [ ] Step 5: Run the full gate and commit.

**Acceptance criteria:**
- No store can hold two active assignments for one code, under concurrency.
- Existing product-barcode behavior and responses are unchanged for clients that ignore the new fields.

**Verification:** `./scripts/run_tests.sh` → all pass.

### Task 5: Barcode resolution and the shared-catalogue boundary

**Purpose:** One lookup that answers store assignment, suggestion or unknown, in that order.

**Prerequisites:** T4.

**Files:**
- Create: `store/backend/src/barcodes/catalog_models.py`, `store/backend/src/barcodes/schemas.py`, `store/backend/src/barcodes/router.py`, `store/backend/alembic/versions/<rev>_shared_barcode_catalog.py`, `store/backend/tests/test_barcode_resolution.py`
- Modify: `store/backend/src/barcodes/service.py`, `store/backend/src/main.py`, `store/backend/src/catalog/service.py`, `store/backend/alembic/env.py` (model import)

**Interfaces and invariants:**
- Produces a governed source registry plus `shared_barcode_catalog_entries`: unique `(code, source)`, no `store_id`, no price, stock, tax or option fields. Only approved/licensed sources resolve.
- Produces `GET /api/v1/barcodes/resolve?code=` with permission `catalog.read` and the three response shapes in the contract.
- A pack assignment whose option is inactive is ignored and resolution continues for the same scanned code; a different generic barcode belonging to the product is never substituted.
- When several sources hold a code, return the entry with the highest confidence, then the latest `last_verified_at`. `withdrawn` rows never resolve.
- An isolated catalogue-read error is contained in a savepoint and returns `unknown`; a database-wide outage may return 503.
- `GET /api/v1/products/by-barcode/{code}` resolves generic assignments only. Pack codes require `/barcodes/resolve`.
- No writer for the catalogue table exists in this task. Tests insert rows directly.

- [ ] Step 1: Write failing tests: a store assignment wins over a catalogue row for the same code; a pack code returns the product and option ID; a catalogue-only code returns a suggestion with source, confidence and last-verified time and no product or option ID; an unknown code returns `200` with `resolution: unknown`; another store's assignment is invisible; a deactivated pack option does not resolve as a pack (Review Focus 2); a simulated catalogue failure returns `unknown`; ranking across two sources.
- [ ] Step 2: Run `./scripts/run_tests.sh tests/test_barcode_resolution.py` and confirm the failures.
- [ ] Step 3: Add the table, schemas, resolver and router, and register the router.
- [ ] Step 4: Run the full gate and commit.

**Acceptance criteria:** The six acceptance criteria of the barcode contract hold in tests.

**Verification:** `./scripts/run_tests.sh` → all pass.

### Task 6: Receipt-oriented stock input

**Purpose:** The ledger records how stock arrived and what it cost, not only the base-unit delta.

**Prerequisites:** T1.

**Files:**
- Create: `store/backend/alembic/versions/<rev>_ledger_receipt_fields.py`
- Modify: `store/backend/src/inventory/models.py`, `store/backend/src/inventory/schemas.py`, `store/backend/src/inventory/service.py`
- Test: `store/backend/tests/test_inventory.py`, `store/backend/tests/test_migrations.py`

**Interfaces and invariants:**
- `StockAdjustmentRequest` gains optional `receipt`:

```json
{ "type": "addition", "reason": null,
  "receipt": { "kind": "pack", "selling_option_id": "uuid",
               "pack_count": 2, "total_cost_paise": 210000 } }
```

```json
{ "type": "addition", "reason": null,
  "receipt": { "kind": "custom", "input_quantity": "7.5",
               "input_unit": "kilogram", "total_cost_paise": 210000 } }
```

- Receipt requests omit `delta_base_quantity`; the backend parses exact decimal input, validates the unit family and computes the integer base-unit delta.
- Ledger snapshots preserve receipt kind, original count/quantity and unit, conversion, optional option ID and total cost alongside the computed delta.
- Values that cannot be represented exactly in the product base unit are rejected without changing stock.
- `products.cost_price_paise` is not changed by a receipt (D4).
- Errors use `422 invalid_stock_receipt`.

- [ ] Step 1: Write failing tests: two 25 kg sacks for ₹2,100 are converted by the backend to 50,000 g; custom `7.5 kilogram` becomes 7,500 g; `0.0005 kilogram`, fractional pieces, incompatible units, client-supplied receipt deltas, inactive/wrong options and receipt corrections are rejected without changing stock; a plain legacy adjustment behaves as before.
- [ ] Step 2: Run `./scripts/run_tests.sh tests/test_inventory.py` and confirm the failures.
- [ ] Step 3: Add the migration, columns, schema and validation.
- [ ] Step 4: Run the full gate and commit.

**Acceptance criteria:** A ledger reader can tell "2 sacks of 25 kg for ₹2,100" from "50,000 g".

**Verification:** `./scripts/run_tests.sh` → all pass.

### Task 7: Import verification and backend documentation

**Purpose:** The older mobile snapshot import is verified end to end and the documents match the schema. The import's own code changes land in T1, T2 and T4, because the graph shows `imports/service.py` constructs options, bill lines and products directly.

**Prerequisites:** T1–T6.

**Files:**
- Modify: `store/backend/src/imports/schemas.py`, `store/backend/src/imports/service.py`, `store/backend/README.md`, `docs/architecture/entity-relationship-diagram.md`
- Test: `store/backend/tests/test_imports.py`

**Interfaces and invariants:**
- `SnapshotSellingOption.kind` is optional. When absent it is derived with the T1 backfill rule. Imported product barcodes create generic assignments.
- The backend README lists the new routes and error codes. The ERD adds the two barcode tables and the new columns.

- [ ] Step 1: Write failing tests: a snapshot without kinds imports with derived kinds; an imported product barcode resolves through `/barcodes/resolve`.
- [ ] Step 2: Implement, update both documents, run the full gate and commit.

**Verification:** `./scripts/run_tests.sh` → all pass.

---

## Phase B — Flutter domain

### Task 8: Domain and repository mapping

**Purpose:** The app can represent everything the backend now returns.

**Prerequisites:** Phase A deployed to the development backend.

**Files:**
- Create: `store/app/lib/features/inventory/domain/barcode_resolution.dart`
- Modify: `store/app/lib/features/inventory/domain/product.dart`, `store/app/lib/features/inventory/data/product_repository.dart`, `store/app/lib/features/inventory/data/remote_product_repository.dart`, `store/app/lib/features/billing/domain/bill.dart`, `store/app/lib/features/billing/data/remote_billing_repository.dart`, `store/app/lib/core/database/app_database.dart`, `store/app/lib/core/errors/app_exception.dart`, `store/app/lib/core/network/api_client.dart`
- Test: `store/app/test/features/repositories/remote_repositories_test.dart`, `store/app/test/features/inventory/data/product_repository_test.dart`, `store/app/test/core/database/billing_schema_migration_test.dart`

**Interfaces and invariants:**
- Produces `enum SellingOptionKind { measured, fixed }`. `SellingOption` and `SellingOptionDraft` gain `kind`, `isActive` and `barcode`. `Product.activeSellingOptions` returns active options in sort order. `BillLine.sellingOptionKind`.
- Produces `sealed class BarcodeResolution` with `StoreAssignmentResolution(Product product, String? sellingOptionId)`, `CatalogSuggestionResolution(CatalogSuggestion suggestion)` and `UnknownBarcodeResolution`. `CatalogSuggestion` carries exactly the contract's fields.
- Produces `ProductRepository.resolveBarcode(String code) -> Future<BarcodeResolution>`, `deleteProduct(Product product, {String? idempotencyKey})` sending `If-Match` and `Idempotency-Key`, and `adjustStock` accepting either `PackStockReceipt(sellingOptionId, packCount, totalCostPaise)` or `CustomStockReceipt(inputQuantityString, inputUnit, totalCostPaise)`. Receipt requests never calculate/send their own stock delta.
- New exceptions mapped from error codes: `InvalidFixedQuantityException`, `SellingOptionInactiveException`, `InvalidStockReceiptException`. `duplicate_barcode` exposes the conflicting product and option IDs.
- An unknown `kind` string from the server throws a parse error. It is never silently mapped.
- Drift `SellingOptions` gains `kind` and `isActive` with a schema migration, so the Drift repositories used by tests compile and round-trip.

- [ ] Step 1: Run `flutter test --concurrency=1 --no-pub` and `flutter analyze` and record the baseline.
- [ ] Step 2: Write failing tests for JSON mapping of the new fields, the three resolution branches, the delete headers, the receipt payload and the Drift migration.
- [ ] Step 3: Implement the mappings.
- [ ] Step 4: Run the focused tests, the whole suite and `flutter analyze`, then commit.

**Acceptance criteria:** No screen changes. Every existing test still passes.

**Verification:** `flutter analyze` → no issues; `flutter test --concurrency=1 --no-pub` → all pass.

### Task 9: One sale-decision resolver

**Purpose:** A single rule decides whether a selection adds directly or opens the sheet.

**Prerequisites:** T8.

**Files:**
- Create: `store/app/lib/features/billing/domain/sale_decision.dart`, `store/app/test/features/billing/domain/sale_decision_test.dart`
- Modify: `store/app/lib/features/billing/application/billing_controller.dart`, `store/app/lib/features/billing/application/billing_workspace_controller.dart`

**Interfaces and invariants:**
- Produces `SaleDecision decideSale(Product product, {String? scannedOptionId})` returning `DirectAdd(SellingOption option, int baseQuantity)`, `NeedsSheet(SellingOption preselected)` or `NoActiveOption()`.
- Rules, from the spec's resolution matrix: a scanned active fixed option adds one pack directly. Otherwise, one active option that is fixed and contains one base unit adds directly. Anything else opens the sheet with the first active option preselected. No active option returns `NoActiveOption`.
- Both `requiresQuantity` functions are deleted and their callers use `decideSale`.

- [ ] Step 1: Write a failing test for each row of the resolution matrix, plus a scanned option ID that is inactive or unknown.
- [ ] Step 2: Implement, replace both call sites, run the billing tests and commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/billing` → all pass.

---

## Phase C — Product setup

Layout reference for this phase: `docs/inventory/assets/product-entry-and-stock-workflow-v1.png`.

### Task 10: Split the form and build the stock-basis step

**Purpose:** The first screen asks only what the product is and how its stock is counted.

**Prerequisites:** T8.

**Files:**
- Create: `store/app/lib/features/inventory/presentation/product_form/product_form_state.dart`, `.../product_form/stock_basis_step.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart`
- Test: `store/app/test/features/inventory/presentation/product_form_page_test.dart`

**Interfaces and invariants:**
- Produces `ProductFormState`, an immutable value holding every field of both steps, so values survive step changes and failed saves.
- Step 1 shows name, barcode (prefilled from a scan), optional category and photo, and "How is stock counted?" with **By item**, **By weight**, **By volume**.
- After a choice, one line: "Stock will be stored in grams. You can sell it loose or in fixed packs." (wording per unit).
- For an existing product with ledger entries the choice is read-only, with a lock icon and "Locked because this product already has stock history."
- Example text never mentions tobacco or loose oil.
- No cost, price or stock field on this step.

- [ ] Step 1: Write failing widget tests: the three choices and their semantic labels; the consequence line per choice; the locked state; a barcode passed in from a scan is shown; values survive Continue then Back; no overflow at 360 × 640 with 200% text.
- [ ] Step 2: Extract state, build the step, wire Continue.
- [ ] Step 3: Run the product-form tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/inventory/presentation/product_form_page_test.dart` → all pass.

### Task 11: "How do you sell it?" step

**Purpose:** The default way to sell, the price and its basis, stock and cost are entered without storage terms.

**Prerequisites:** T10.

**Files:**
- Create: `store/app/lib/features/inventory/presentation/product_form/ways_to_sell_step.dart`, `.../product_form/quantity_unit_field.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart`, `store/app/lib/features/inventory/application/inventory_controller.dart`
- Test: `store/app/test/features/inventory/presentation/product_form_page_test.dart`, `store/app/test/features/inventory/application/inventory_controller_test.dart`

**Interfaces and invariants:**
- Item products: default is one item, a fixed option containing 1, with "Selling price per item".
- Weight and volume products: choose **Loose quantity** (measured) or **Fixed pack only**. Loose asks the price basis with presets (100 g, 250 g, 500 g, 1 kg; 100 ml, 250 ml, 500 ml, 1 litre) and Custom. The price label repeats the basis: "Selling price for 1 kg".
- Presets are exclusive: a preset fills the basis and keeps the field read-only; Custom reveals amount and unit; editing a preset-derived value selects Custom.
- "Stock and cost" section: "Cost price for 1 kg (optional)" using the selected basis and sending that exact `cost_basis_base_quantity`; "Opening stock" and "Low-stock alert (optional)" each have their own `QuantityUnitField` (amount plus g/kg, ml/litre, or items) that converts straight to base units and is independent of the sale basis. On edit, current stock is read-only.
- A live summary appears only when inputs are valid: "Customers buy any weight · ₹60 per 1 kg · stock stored in grams".
- `InventoryController` sends `kind` for every option. The default option is first by sort order. `default_selling_price_paise` equals the default option's price.
- Conversion uses `parseBaseQuantity`. A value the base unit cannot hold shows an inline error.

- [ ] Step 1: Write failing tests: ₹60 per 1 kg produces a measured option with conversion 1000 and priced quantity 1000; "Fixed pack only" produces a fixed default; opening stock "25 kg" sends 25,000 while the sale basis is 100 g; low-stock "500 g" sends 500; the preset and Custom exclusivity rules; an item product sends one fixed option of 1; a failed save keeps every value and the same idempotency key.
- [ ] Step 2: Implement the step and the controller mapping.
- [ ] Step 3: Run inventory tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/inventory` → all pass.

### Task 12: Other ways to sell

**Purpose:** Packs are added on request, can carry their own barcode, and are retired instead of lost.

**Prerequisites:** T11.

**Files:**
- Create: `store/app/lib/features/inventory/presentation/product_form/fixed_pack_sheet.dart`, `.../product_form/other_ways_section.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form/ways_to_sell_step.dart`
- Test: `store/app/test/features/inventory/presentation/product_form_page_test.dart`

**Interfaces and invariants:**
- The section is collapsed, with the action "Add another way to sell". No empty card.
- The sheet asks pack name, contained amount and unit, selling price and optional barcode with a scan button. It always shows the consequence: "1 sack removes 25 kg from stock."
- Item packs require a whole contained amount of at least 2.
- Saved packs render as compact rows with price, "Contains 25 kg", and an overflow menu holding Edit and Remove with 48 dp targets.
- Removing a saved pack sends the product without it; the server deactivates or deletes. An inactive option returned by the server is shown as "No longer sold" and cannot be re-enabled here.
- `duplicate_barcode` shows the conflicting product inline beside the barcode field and keeps all input.
- Option IDs are preserved independently of list position.

- [ ] Step 1: Write failing tests: no card by default; add, edit and remove; the consequence line updates as the amount changes; a duplicate barcode names the holder; an inactive option renders as retired; removing the first pack leaves the others' IDs unchanged; the sheet scrolls above the keyboard at 200% text.
- [ ] Step 2: Implement.
- [ ] Step 3: Run inventory tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/inventory` → all pass.

---

## Phase D — Stock receipt

### Task 13: Receive stock

**Purpose:** Stock is entered the way it arrived, with the conversion shown before saving.

**Prerequisites:** T6, T8, T12.

**Files:**
- Create: `store/app/lib/features/inventory/presentation/receive_stock_page.dart`, `.../stock_correction_sheet.dart`, `store/app/test/features/inventory/presentation/receive_stock_page_test.dart`
- Modify: `store/app/lib/features/inventory/application/inventory_controller.dart`, `store/app/lib/features/inventory/presentation/stock_entry_sheet.dart` (removed once callers move), `store/app/lib/features/inventory/presentation/inventory_page.dart`, `store/app/lib/features/inventory/presentation/product_form_page.dart`, `store/app/lib/features/inventory/presentation/stock_ledger_sheet.dart`

**Interfaces and invariants:**
- Produces `InventoryController.receivePackStock({productId, sellingOptionId, packCount, totalCostPaise, idempotencyKey})`, `receiveCustomStock({productId, inputQuantityString, inputUnit, totalCostPaise, idempotencyKey})`, and `correctStock({productId, signedBaseQuantity, reason, idempotencyKey})`. Only the correction method sends a base-unit delta.
- "Received as" lists each active fixed pack plus **Custom amount**. A pack uses an integer stepper. Custom uses a decimal field with a compatible unit.
- "Total purchase cost (optional)" is for this receipt.
- The confirmation line is exact: "Adding 50 kg to stock · total paid ₹2,100 · estimated cost ₹42/kg". The estimate is integer arithmetic and is omitted when it does not divide to whole paise.
- The primary button states the result: "Add 50 kg to stock".
- Corrections are a separate action that requires a reason.
- After a new product is saved, offer **Add stock now** and **Done**. Abandoning stock entry leaves the product saved.
- The ledger sheet shows receipt rows as "2 × 25 kg sack · ₹2,100".
- An uncertain network result keeps the same idempotency key and the entered values.

- [ ] Step 1: Write failing tests: two sacks send pack count 2 without a delta; custom 7.5 kg sends the exact string and unit without a delta; the backend-computed response drives the ledger row; the confirmation line; a correction without a reason is blocked; a retry reuses the key; the post-save prompt appears for a new product only.
- [ ] Step 2: Implement, move callers off the old sheet and delete it.
- [ ] Step 3: Run inventory tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/inventory` → all pass.

---

## Phase E — Billing

Layout reference for this phase: `docs/inventory/assets/product-to-billing-workflow-v1.png`.

### Task 14: Quantity and option sheet

**Purpose:** One sheet that sells any weight or whole packs, with an exact price before adding.

**Prerequisites:** T9.

**Files:**
- Create: `store/app/lib/features/billing/presentation/quantity/measured_quantity_input.dart`, `.../quantity/fixed_pack_stepper.dart`, `store/app/lib/features/billing/domain/quantity_preview.dart`, `store/app/test/features/billing/domain/quantity_preview_test.dart`, `store/app/test/features/billing/presentation/quantity_sheet_test.dart`
- Modify: `store/app/lib/features/billing/presentation/quantity_sheet.dart`, `store/app/lib/features/billing/presentation/billing_page.dart`

**Interfaces and invariants:**
- Produces `QuantityPreview previewLine(SellingOption option, int baseQuantity)` returning `totalPaise` from `priceForBaseQuantity` and `stockUseBaseQuantity`. No `double` anywhere in the sheet.
- The sheet pins the target bill number, product name and "Available: 50 kg", then each active option as a selectable card with its price, the default preselected.
- Measured: quick quantities plus Custom. A preset sets the quantity and keeps the field read-only. Custom reveals the field. Shows "2.5 kg × ₹60/kg = ₹150" and "Uses 2.5 kg · 47.5 kg available afterward".
- Fixed: integer stepper only, minimum 1, no text entry. Shows "1 sack × ₹1,350" and "Uses 25 kg from stock".
- A request above available stock stays visible with "Only 8 kg available"; the button is disabled with that reason. The amount is never silently reduced.
- The button reads "Add ₹150 to Bill #24".
- The option dropdown and the `double` stepper are removed.
- System Back closes the keyboard before the sheet.

- [ ] Step 1: Write failing preview tests: 2,500 g at ₹60 per 1,000 g is 15,000 paise; 2,355 g is 14,130 paise; a half-paise case rounds up; a legacy option with conversion 1000 and priced quantity 500 previews the server's total (Review Focus 5).
- [ ] Step 2: Write failing widget tests: preset and Custom exclusivity; a pack offers no decimal entry; `0.0005 kg` shows "Quantity is smaller than the base unit" and `2.355 kg` is accepted and priced exactly (Review Focus 4); the over-stock state; the button label; no overflow at 360 × 640 with 200% text and the keyboard open.
- [ ] Step 3: Implement.
- [ ] Step 4: Run billing tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/billing` → all pass.

### Task 15: Scan resolution

**Purpose:** A pack barcode adds one pack, a product barcode asks only when it must, and a catalogue suggestion is never billed.

**Prerequisites:** T5, T8, T9, T14.

**Files:**
- Modify: `store/app/lib/features/billing/application/billing_workspace_controller.dart`, `store/app/lib/features/billing/application/billing_workspace_state.dart`, `store/app/lib/features/billing/presentation/billing_page.dart`, `store/app/lib/features/billing/presentation/workspace/unknown_barcode_sheet.dart`, `store/app/lib/features/billing/presentation/workspace/billing_scanner_panel.dart`, `store/app/lib/features/inventory/presentation/inventory_page.dart`
- Test: `store/app/test/features/billing/application/billing_workspace_controller_test.dart`, `store/app/test/features/billing/presentation/scanning_workspace_test.dart`

**Interfaces and invariants:**
- `acceptDetection` calls `ProductRepository.resolveBarcode` and then `decideSale(product, scannedOptionId: ...)`.
- Produces `ScanResolutionSuggestion(CatalogSuggestion suggestion, ScanSession session)` beside the existing resolution types.
- A pack assignment adds one pack with the existing idempotency-key reuse, and confirms with "25 kg sack added · ₹1,350" and "Removes 25 kg from stock".
- Success haptic and row highlight happen only after the server confirms the mutation.
- A suggestion pauses the scanner and opens the unknown-barcode sheet showing the suggested name, source and confidence. With `catalog.write`, Create opens the product form prefilled and marked as suggested. Without it, the existing ask-owner path is shown. No bill mutation is sent.
- Inventory scanning with a suggestion offers the prefilled product form.
- The stale-session, bill-switch and store-switch guards stay exactly as they are.

- [ ] Step 1: Write failing tests: a pack scan adds one pack in one mutation; a generic scan of a measured product opens the sheet; a single-item product adds directly; a suggestion sends no add-line call; a suggestion without `catalog.write` shows ask-owner; a scan that supplies a retired, missing or non-fixed pack option is rejected without an add or generic fallback (Review Focus 2); a repeat scan needs the code to leave the frame; a network-uncertain add reuses its key.
- [ ] Step 2: Implement.
- [ ] Step 3: Run billing tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/billing` → all pass.

### Task 16: Cart presentation and shortage recovery

**Purpose:** Every line says what the customer buys and what leaves stock, and a shortage is fixable in place.

**Prerequisites:** T14, T15.

**Files:**
- Modify: `store/app/lib/features/billing/presentation/workspace/bill_cart.dart`, `store/app/lib/features/billing/presentation/billing_page.dart`, `store/app/lib/features/billing/application/checkout_controller.dart`, `store/app/lib/features/billing/presentation/checkout/checkout_sheet.dart`
- Test: `store/app/test/features/billing/presentation/billing_page_test.dart`, `store/app/test/features/billing/presentation/checkout_flow_test.dart`

**Interfaces and invariants:**
- Measured line: "Basmati Rice · Loose", "2.5 kg at ₹60/kg", and a quantity chip that reopens the T14 sheet. No −/+ stepper.
- Fixed line: "Basmati Rice · 25 kg sack", "1 sack · uses 25 kg from stock", and an integer −/+ stepper that moves by one pack.
- Rendering uses the line's own snapshot (`sellingOptionKind`, label, conversion), never the live product.
- Changing a line to another option is one deliberate atomic PATCH of the existing line. Phase E Task 16A extends the backend contract; Flutter must never compose remove-then-add.
- On `insufficient_stock` at checkout the draft is kept and the sheet closes back to the cart. Because `details.product_id` and `details.required` are product-level aggregates, every matching line is highlighted, one aggregate shortage message is shown, and the first matching quantity control receives focus. Other drafts are untouched.

- [ ] Step 1: Write failing tests: both line presentations; the stepper moves a pack line by one pack; a measured line has no stepper; a shortage marks the correct line and keeps the draft; lines render correctly after the product's option is renamed.
- [ ] Step 2: Implement.
- [ ] Step 3: Run billing tests and `flutter analyze`, then commit.

**Verification:** `flutter test --concurrency=1 --no-pub test/features/billing` → all pass.

---

## Phase F — Verification and handoff

### Task 17: Device verification and progress record

**Purpose:** Evidence that the acceptance criteria hold on real hardware, and documents a fresh agent can trust.

**Prerequisites:** T1–T16.

**Files:**
- Modify: `docs/mobile-smoke-test.md`, `docs/PROJECT_PROGRESS.md`, `docs/README.md`, `docs/inventory/specs/2026-10-12-product-entry-stock-and-billing-workflow.md` (status line)

- [ ] Step 1: Run `cd backend && ./scripts/run_tests.sh` and `cd app && flutter analyze && flutter test --concurrency=1 --no-pub`. Record the counts.
- [ ] Step 2: On the physical Android phone against the development backend, perform and record each check:
  - Configure rice once; sell 2.5 kg and one 25 kg sack on one bill; total ₹1,500; stock falls by 27.5 kg after checkout.
  - Scan a sack barcode: one pack is added with no sheet.
  - Scan a loose-product barcode: the sheet opens.
  - Receive 2 sacks for ₹2,100: stock rises by 50 kg and the ledger shows the receipt.
  - Two open drafts on the same product: neither changes stock until checkout; the second checkout reports the shortage and keeps its draft.
  - Try to change the base unit of a stocked product: locked.
  - Try to delete a stocked product: refused.
  - Scan a code that exists only in the shared catalogue (one row inserted by hand): prefilled form, nothing billed.
  - Repeat the product form, stock receipt and quantity sheet at the smallest display size with font scale at maximum and the keyboard open.
  - Turn the network off mid-save, then on: retry completes once.
- [ ] Step 3: Read every screen for copy that names tobacco or loose oil, or implies the phone measures weight. Fix any found.
- [ ] Step 4: Update the progress record with commit identifiers, test counts and remaining gaps. Mark this plan complete in `docs/README.md`.

**Acceptance criteria:** Every acceptance criterion in the workflow spec and the barcode contract is ticked with evidence, or listed as an open gap with a reason.

## Launch Gates Outside This Plan

- A qualified compliance review of loose edible-oil and tobacco sales for each launch state.
- Field testing of the vocabulary ("item", "loose quantity", "other ways to sell") with shopkeepers.
- A licensed source and an ingestion implementation before the shared catalogue holds any real rows.
