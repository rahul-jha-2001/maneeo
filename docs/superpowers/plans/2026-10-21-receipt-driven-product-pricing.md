# Receipt-Driven Product Pricing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move initial CP/SP capture from product creation to stock receipt, update the latest product cost and primary selling price atomically, retain historical receipt prices, and add optional HSN/SAC identity data.

**Architecture:** Extend the catalog and inventory ledger models with optional HSN and immutable receipt selling-price snapshots. The backend remains authoritative for quantity conversion, primary-option selection, and the atomic stock/price update; Flutter submits total receipt cost and the new primary price, then refreshes its local projection through the existing repository/sync paths.

**Tech Stack:** Flutter/Dart, Riverpod, Drift/SQLite, FastAPI/Pydantic, SQLAlchemy/PostgreSQL, Alembic, pytest, flutter_test.

**Spec:** `docs/superpowers/specs/2026-10-21-receipt-driven-product-pricing-design.md`

## Global Constraints

- Money is integer paise; never use binary floating point.
- Current cost is stored exactly as total receipt cost divided by received base quantity using the existing `cost_price_paise` and `cost_basis_base_quantity` pair.
- Only the primary active selling option, ordered by `(sort_order, id)`, receives the new selling price.
- Secondary selling-option prices remain unchanged.
- Stock, current prices, and ledger history change in one backend transaction.
- Corrections, reductions, and sales never change current receipt-driven prices.
- Batch, lot, expiry, FIFO/FEFO, and batch-specific billing remain out of scope.

## Review Focus

- A custom `2.5 kg` receipt must use 2500 base grams as its cost basis and selling-price snapshot must preserve the primary option's own priced basis.
- Duplicate idempotency-key replay must not increment stock or overwrite prices a second time.
- A missing or inactive primary option must reject the receipt with no partial stock/product update.
- Secondary option prices must remain byte-for-byte unchanged after both pack and custom receipts.
- A failed network request must keep the completed form values and idempotency key so retry is safe.

---

### Task 1: Persist HSN and receipt selling-price history

**Files:**
- Create: `store/backend/alembic/versions/<revision>_receipt_pricing_and_hsn.py`
- Modify: `store/backend/src/catalog/models.py`
- Modify: `store/backend/src/catalog/schemas.py`
- Modify: `store/backend/src/inventory/models.py`
- Modify: `store/backend/src/inventory/schemas.py`
- Test: `store/backend/tests/test_migrations.py`
- Test: `store/backend/tests/test_catalog.py`
- Test: `store/backend/tests/test_inventory.py`

**Interfaces:**
- Produces: `Product.hsn_code: str | None`; `LedgerEntryResponse.receipt_selling_price_paise`, `receipt_selling_price_basis_base_quantity`, and `receipt_primary_selling_option_id`; receipt input `selling_price_paise: int`.

- [ ] **Step 1: Write failing migration and schema tests**

Assert upgrade/downgrade coverage, optional trimmed HSN round-trip, required non-negative receipt selling price, and null price snapshots on legacy/non-receipt ledger rows.

- [ ] **Step 2: Run the focused backend tests and verify failure**

Run: `cd backend && uv run pytest tests/test_migrations.py tests/test_catalog.py tests/test_inventory.py -q`

Expected: FAIL because the columns and API fields do not exist.

- [ ] **Step 3: Add the database migration and typed model/schema fields**

Add nullable `products.hsn_code VARCHAR(16)` and nullable ledger columns `receipt_selling_price_paise INTEGER`, `receipt_selling_price_basis_base_quantity INTEGER`, and `receipt_primary_selling_option_id UUID` with non-negative/positive checks and an `ON DELETE SET NULL` option foreign key. Normalize blank HSN to null and cap it at 16 characters.

- [ ] **Step 4: Run the focused backend tests**

Run: `cd backend && uv run pytest tests/test_migrations.py tests/test_catalog.py tests/test_inventory.py -q`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/backend/alembic store/backend/src/catalog store/backend/src/inventory store/backend/tests/test_migrations.py store/backend/tests/test_catalog.py store/backend/tests/test_inventory.py
git commit -m "feat: add receipt pricing history fields"
```

### Task 2: Make stock receipt the atomic pricing authority

**Files:**
- Modify: `store/backend/src/inventory/service.py`
- Modify: `store/backend/src/catalog/service.py`
- Test: `store/backend/tests/test_inventory.py`
- Test: `store/backend/tests/test_idempotency_concurrency.py`

**Interfaces:**
- Consumes: Task 1 receipt schema/model fields.
- Produces: receipt transaction semantics that update `Product.cost_price_paise`, `Product.cost_basis_base_quantity`, `Product.default_selling_price_paise`, and the primary `SellingOption.price_paise` atomically.

- [ ] **Step 1: Write failing receipt behavior tests**

Cover pack and custom receipts, exact `₹500 / 10 pieces` and `₹1000 / 2500 grams` cost bases, primary ordering by `(sort_order, id)`, preserved primary `priced_base_quantity`, unchanged secondary options, rejection with no active option, correction non-interference, and idempotent replay.

- [ ] **Step 2: Run the focused behavior tests and verify failure**

Run: `cd backend && uv run pytest tests/test_inventory.py tests/test_idempotency_concurrency.py -q`

Expected: FAIL because receipts currently update stock only.

- [ ] **Step 3: Implement atomic receipt pricing in `InventoryService.adjust_stock(...)`**

Lock the product and its active options, select the first by `(sort_order, id)`, calculate `delta_base_quantity`, assign the receipt total and delta as the product cost pair, update product/default and primary-option selling prices, snapshot the price/basis/option on the ledger row, and increment affected versions once.

- [ ] **Step 4: Run the focused behavior tests**

Run: `cd backend && uv run pytest tests/test_inventory.py tests/test_idempotency_concurrency.py -q`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/backend/src/inventory/service.py store/backend/src/catalog/service.py store/backend/tests/test_inventory.py store/backend/tests/test_idempotency_concurrency.py
git commit -m "feat: update current prices on stock receipt"
```

### Task 3: Carry HSN and receipt snapshots through Flutter storage and sync

**Files:**
- Modify: `store/app/lib/core/database/app_database.dart`
- Regenerate: `store/app/lib/core/database/app_database.g.dart`
- Modify: `store/app/lib/features/inventory/domain/product.dart`
- Modify: `store/app/lib/features/inventory/data/product_repository.dart`
- Modify: `store/app/lib/features/inventory/data/remote_product_repository.dart`
- Modify: `store/app/lib/features/sync/data/sync_cache.dart`
- Modify: `store/app/lib/features/sync/domain/sync_models.dart`
- Test: `store/app/test/core/database/sync_schema_migration_test.dart`
- Test: `store/app/test/features/inventory/data/remote_product_repository_test.dart`
- Test: `store/app/test/features/sync/data/remote_sync_repository_test.dart`

**Interfaces:**
- Consumes: Task 1 JSON field names.
- Produces: Dart `Product.hsnCode`; `StockReceipt.sellingPricePaise`; and `StockTransaction` receipt selling-price snapshot fields, persisted by Drift schema version 10.

- [ ] **Step 1: Write failing mapping and v9-to-v10 migration tests**

Assert HSN survives catalog sync/cache reload, receipt requests always serialize `selling_price_paise`, and ledger responses persist all three new snapshot fields while old rows remain readable as null.

- [ ] **Step 2: Run focused Flutter tests and verify failure**

Run: `.tooling/flutter/bin/flutter test store/app/test/core/database/sync_schema_migration_test.dart store/app/test/features/inventory/data/remote_product_repository_test.dart store/app/test/features/sync/data/remote_sync_repository_test.dart`

Expected: FAIL because the domain and Drift fields do not exist.

- [ ] **Step 3: Add domain, repository, sync, and Drift fields**

Increment `schemaVersion` to 10, add nullable columns in `onUpgrade`, map wire snake_case consistently, and regenerate Drift output using the repository's existing build-runner command.

- [ ] **Step 4: Run focused Flutter tests**

Run: `.tooling/flutter/bin/flutter test store/app/test/core/database/sync_schema_migration_test.dart store/app/test/features/inventory/data/remote_product_repository_test.dart store/app/test/features/sync/data/remote_sync_repository_test.dart`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/core/database store/app/lib/features/inventory store/app/lib/features/sync store/app/test/core/database/sync_schema_migration_test.dart store/app/test/features/inventory/data/remote_product_repository_test.dart store/app/test/features/sync/data/remote_sync_repository_test.dart
git commit -m "feat: sync receipt price history and HSN"
```

### Task 4: Remove pricing requirements from product creation and add optional HSN

**Files:**
- Modify: `store/app/lib/features/inventory/application/inventory_controller.dart`
- Modify: `store/app/lib/features/inventory/application/product_form_mapper.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form/product_form_state.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form/product_identity_step.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form/ways_to_sell_step.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart`
- Modify: localization ARB/generated files under `store/app/lib/core/l10n/`
- Test: `store/app/test/features/inventory/application/product_form_mapper_test.dart`
- Test: `store/app/test/features/inventory/application/inventory_controller_test.dart`
- Test: `store/app/test/features/inventory/presentation/product_form_page_test.dart`

**Interfaces:**
- Consumes: Task 3 `Product.hsnCode`.
- Produces: create requests with `cost_price_paise=0`, null cost basis, `default_selling_price_paise=0`, zero initial option prices, and optional normalized HSN.

- [ ] **Step 1: Write failing create/edit form tests**

Assert creation succeeds without CP/SP, emits zero price placeholders and zero stock, shows optional HSN, and does not render creation price fields; assert editing an existing product retains explicit price controls and values.

- [ ] **Step 2: Run focused form tests and verify failure**

Run: `.tooling/flutter/bin/flutter test store/app/test/features/inventory/application/product_form_mapper_test.dart store/app/test/features/inventory/application/inventory_controller_test.dart store/app/test/features/inventory/presentation/product_form_page_test.dart`

Expected: FAIL under current required price behavior.

- [ ] **Step 3: Implement creation-mode identity and zero-price mapping**

Add `hsnCode` to form state/input and mutation identity, place the optional field in the identity step, hide cost/selling inputs only for new products, and generate valid zero-valued option drafts without parsing empty strings.

- [ ] **Step 4: Run focused form tests**

Run: `.tooling/flutter/bin/flutter test store/app/test/features/inventory/application/product_form_mapper_test.dart store/app/test/features/inventory/application/inventory_controller_test.dart store/app/test/features/inventory/presentation/product_form_page_test.dart`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/inventory store/app/lib/core/l10n store/app/test/features/inventory/application store/app/test/features/inventory/presentation/product_form_page_test.dart
git commit -m "feat: move initial pricing out of product setup"
```

### Task 5: Require CP and primary SP in the receive-stock experience

**Files:**
- Modify: `store/app/lib/features/inventory/presentation/receive_stock_page.dart`
- Modify: `store/app/lib/features/inventory/application/receipt_preview.dart`
- Modify: localization ARB/generated files under `store/app/lib/core/l10n/`
- Test: `store/app/test/features/inventory/application/receipt_preview_test.dart`
- Test: `store/app/test/features/inventory/presentation/receive_stock_page_test.dart`

**Interfaces:**
- Consumes: Task 3 `StockReceipt(... sellingPricePaise)`.
- Produces: required total-cost and primary-price form values included in both pack/custom receipt signatures and retry-safe submissions.

- [ ] **Step 1: Write failing receipt UI tests**

Assert empty/invalid cost or SP blocks submission, `10 pieces + ₹500` previews ₹50/item, weighted custom entry uses converted base units, primary option label/basis is visible, both receipt variants send SP, and network failure preserves values plus idempotency key.

- [ ] **Step 2: Run focused receipt tests and verify failure**

Run: `.tooling/flutter/bin/flutter test store/app/test/features/inventory/application/receipt_preview_test.dart store/app/test/features/inventory/presentation/receive_stock_page_test.dart`

Expected: FAIL because SP is absent and total cost is optional.

- [ ] **Step 3: Implement the receive-stock fields, validation, preview, and request shaping**

Relabel cost as total purchase cost for the receipt, add required primary selling price with its option basis, include both values in the submission signature, and preserve the existing mounted/error/idempotency behavior.

- [ ] **Step 4: Run focused receipt tests**

Run: `.tooling/flutter/bin/flutter test store/app/test/features/inventory/application/receipt_preview_test.dart store/app/test/features/inventory/presentation/receive_stock_page_test.dart`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/inventory store/app/lib/core/l10n store/app/test/features/inventory/application/receipt_preview_test.dart store/app/test/features/inventory/presentation/receive_stock_page_test.dart
git commit -m "feat: capture prices when receiving stock"
```

### Task 6: Display immutable receipt pricing in stock history

**Files:**
- Modify: `store/app/lib/features/inventory/presentation/stock_ledger_sheet.dart`
- Modify: localization ARB/generated files under `store/app/lib/core/l10n/`
- Test: `store/app/test/features/inventory/presentation/stock_ledger_sheet_test.dart`

**Interfaces:**
- Consumes: Task 3 `StockTransaction` snapshot fields.
- Produces: ledger rows displaying historical total CP and the snapshotted primary SP/basis independently of current product prices.

- [ ] **Step 1: Write failing ledger presentation tests**

Assert receipt rows show their own CP/SP snapshots, legacy rows omit absent values cleanly, and correction/sale rows never borrow current product prices.

- [ ] **Step 2: Run the ledger test and verify failure**

Run: `.tooling/flutter/bin/flutter test store/app/test/features/inventory/presentation/stock_ledger_sheet_test.dart`

Expected: FAIL because selling-price snapshots are not rendered.

- [ ] **Step 3: Render receipt price history accessibly**

Add localized labels and semantic text for total purchase cost and primary selling price with its stored basis.

- [ ] **Step 4: Run the ledger test**

Run: `.tooling/flutter/bin/flutter test store/app/test/features/inventory/presentation/stock_ledger_sheet_test.dart`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/inventory/presentation/stock_ledger_sheet.dart store/app/lib/core/l10n store/app/test/features/inventory/presentation/stock_ledger_sheet_test.dart
git commit -m "feat: show receipt price history"
```

### Task 7: Contract, regression, and graph verification

**Files:**
- Modify: `store/backend/tests/test_openapi_contract.py`
- Modify: relevant fixture expectations discovered by full-suite verification
- Modify: `docs/inventory/TODO.md` only if the existing tracked item is now completed

**Interfaces:**
- Consumes: all prior tasks.
- Produces: verified backend/mobile contract and refreshed knowledge graph.

- [ ] **Step 1: Add final API contract assertions**

Assert the OpenAPI receipt union requires `selling_price_paise` and ledger/product responses expose all new nullable fields.

- [ ] **Step 2: Run formatters and static analysis**

Run: `cd backend && uv run ruff check src tests && uv run ruff format --check src tests`

Run: `cd app && ../.tooling/flutter/bin/dart format --set-exit-if-changed lib test && ../.tooling/flutter/bin/flutter analyze`

Expected: all commands exit 0 with no issues.

- [ ] **Step 3: Run full backend and Flutter suites**

Run: `cd backend && uv run pytest -q`

Run: `cd app && ../.tooling/flutter/bin/flutter test`

Expected: all tests pass; any environment-only skip remains explicitly reported.

- [ ] **Step 4: Refresh Graphify and inspect the diff**

Run: `graphify update .`

Run: `git diff --check && git status --short`

Expected: graph update succeeds, no whitespace errors, and only scoped files plus pre-existing unrelated dirty entries are present.

- [ ] **Step 5: Commit verification artifacts**

```bash
git add store/backend/tests/test_openapi_contract.py docs/inventory/TODO.md graphify-out
git commit -m "test: verify receipt-driven product pricing"
```

