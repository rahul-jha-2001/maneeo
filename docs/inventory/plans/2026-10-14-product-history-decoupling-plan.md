# Product History Decoupling Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Preserve historical sale revenue and cost, let operators edit normal product configuration freely, permanently delete only genuinely unused mistakes, and explain why the stock base unit remains protected once stock history exists.

**Architecture:** Checkout freezes the Product's current cost basis into nullable `BillLine` cost snapshots, while customer/cashier bill responses remain free of private margin data. Completed bills remain self-contained and never drive the live product form. Physical deletion is a narrow cleanup operation guarded by stock, ledger and bill-history checks; every historically used product continues to use reversible deactivation. Base-unit conversion is explicitly deferred to a separate versioned inventory-basis design because it changes stock accounting rather than ordinary product metadata.

**Tech Stack:** FastAPI, SQLAlchemy async, PostgreSQL, Alembic, Flutter, Riverpod, pytest, Flutter widget tests

**Spec:** `docs/architecture/product-barcode-billing-boundaries.md`

**Status:** Implemented and verified on 2026-10-14.

## Global Constraints

- Do not rewrite completed `BillLine` snapshots when Product or SellingOption changes.
- Snapshot cost during checkout, not when a draft line is added.
- Unknown cost must remain `null`; never reinterpret it as zero cost.
- Do not expose cost or gross margin through the ordinary `BillResponse` available with `billing.read`.
- Do not remove `ON DELETE RESTRICT` from bill-line or inventory-ledger foreign keys.
- Do not unlock `Product.base_unit` when any inventory ledger entry exists.
- Draft bills using the product must prevent base-unit changes until their lines are removed or the drafts are cancelled.
- Price, name, category, image, barcode correction and selling-option lifecycle remain editable independently of historical completed bills.
- Keep deactivation/restoration as the normal removal workflow for historically used products.
- Do not implement general piece/gram/millilitre conversion or `InventoryBasis` versioning in this plan.

## Review Focus

- Missing product cost basis must produce nullable bill cost fields and no gross-profit value, not zero cost.
- A cashier with `billing.read` but without `store.manage` must never receive cost or margin fields.
- Checkout failure after cost calculation must roll back cost snapshots together with stock and settlement.
- A product with zero current stock but previous ledger or bill history must not be physically deleted.
- A product appearing only on an open draft must not be deleted or have its base unit changed.

---

## File map

| File | Responsibility |
|---|---|
| `store/backend/src/catalog/service.py` | Product edit guards, unused-product eligibility and atomic deletion |
| `store/backend/src/catalog/router.py` | Store-scoped permanent-delete endpoint |
| `store/backend/src/shared/errors.py` | Typed `product_not_deletable` response |
| `store/backend/src/billing/models.py` | Nullable immutable BillLine cost snapshots |
| `store/backend/src/billing/schemas.py` | Owner-only bill-cost response contract |
| `store/backend/src/billing/checkout_service.py` | Freeze cost basis and line cost inside atomic checkout |
| `store/backend/src/billing/router.py` | Owner-only bill-cost endpoint |
| `store/backend/alembic/versions/b91f2c6d4e70_bill_line_cost_snapshots.py` | Add nullable cost snapshot columns |
| `store/backend/tests/test_catalog.py` | Product edit and unused-delete contract tests |
| `store/backend/tests/test_billing.py` | Historical bill snapshot independence test |
| `store/backend/tests/test_checkout.py` | Cost capture, privacy and historical stability tests |
| `store/backend/tests/test_checkout_concurrency.py` | Cost rollback test |
| `store/backend/tests/test_migrations.py` | Cost snapshot migration metadata test |
| `store/app/lib/features/inventory/data/product_repository.dart` | Flutter permanent-delete repository contract |
| `store/app/lib/features/inventory/data/remote_product_repository.dart` | HTTP implementation and version/idempotency headers |
| `store/app/lib/core/errors/app_exception.dart` | Typed non-deletable error mapping |
| `store/app/lib/core/network/api_client.dart` | Map structured backend deletion failures |
| `store/app/lib/features/inventory/application/inventory_controller.dart` | Remove a successfully deleted product from live inventory state |
| `store/app/lib/features/inventory/presentation/product_form/product_delete_dialog.dart` | Clear deactivate-versus-permanent-delete choices |
| `store/app/lib/features/inventory/presentation/product_form_page.dart` | Coordinate both removal paths and preserve the form on rejection |
| `store/app/test/features/inventory/presentation/product_lifecycle_flow_test.dart` | Removal UX behavior |
| `store/app/test/features/inventory/data/remote_product_repository_test.dart` | DELETE request and typed-error mapping contract |

## Task 1: Prove completed bills are snapshots and narrow the base-unit explanation

**Files:**
- Modify: `store/backend/src/catalog/service.py:351-375`
- Modify: `store/backend/tests/test_catalog.py`
- Modify: `store/backend/tests/test_billing.py`

**Interfaces:**
- Consumes: `ProductUpdateRequest.base_unit`, `Bill.status`, `BillLine.product_id`, and existing BillLine snapshot fields.
- Produces: `base_unit_locked` with `details.reason = stock_history | open_draft`; no completed-bill-only reason.

- [x] **Step 1: Write failing backend tests**

Add `test_completed_bill_snapshot_survives_live_product_edits`. Use the
existing store/product/bill helpers to create a product named `Original rice`
with a `6000` paise selling option, add the option to a bill, complete checkout,
then update the live product name and option price. The final assertions are:

```python
historical = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
line = historical.json()["lines"][0]
assert line["product_name"] == "Original rice"
assert line["unit_price_paise"] == 6000
```

Add `test_open_draft_blocks_base_unit_change_without_stock_history`. Create a
zero-stock product without a ledger entry, add it to a draft bill, and attempt
to change its base unit. Assert HTTP 422 and:

```python
assert response.json()["error"]["details"]["reason"] == "open_draft"
```

Keep the existing ledger-history test and assert its reason is exactly
`stock_history`.

- [x] **Step 2: Run the tests and verify the new open-draft expectation fails**

Run:

```bash
cd backend
uv run pytest tests/test_catalog.py tests/test_billing.py -q
```

Expected: the open-draft test fails because the current code reports the broad
`bill_history` reason.

- [x] **Step 3: Query only open drafts for the secondary guard**

Change the BillLine lookup to join Bill and filter `Bill.status == "draft"`:

```python
open_draft_line = await db.scalar(
    select(BillLine.id)
    .join(Bill, Bill.id == BillLine.bill_id)
    .where(
        BillLine.product_id == product.id,
        BillLine.store_id == tenant.store_id,
        Bill.status == "draft",
    )
)
if open_draft_line:
    raise BaseUnitLockedException(
        "Remove this product from open bills before changing how stock is counted",
        details={"reason": "open_draft"},
    )
```

Do not change the earlier ledger check. In normal operation, completed checkout
has a sale ledger entry and is therefore protected by `stock_history`, not by a
live dependency on the completed bill.

- [x] **Step 4: Run focused tests**

Run:

```bash
cd backend
uv run pytest tests/test_catalog.py tests/test_billing.py -q
```

Expected: PASS.

- [x] **Step 5: Commit Task 1**

```bash
git add store/backend/src/catalog/service.py store/backend/tests/test_catalog.py store/backend/tests/test_billing.py
git commit -m "refactor(catalog): separate draft and stock basis guards"
```

## Task 2: Snapshot product cost when checkout completes

**Files:**
- Create: `store/backend/alembic/versions/b91f2c6d4e70_bill_line_cost_snapshots.py`
- Modify: `store/backend/src/billing/models.py`
- Modify: `store/backend/src/billing/schemas.py`
- Modify: `store/backend/src/billing/checkout_service.py`
- Modify: `store/backend/src/billing/router.py`
- Modify: `store/backend/tests/test_checkout.py`
- Modify: `store/backend/tests/test_checkout_concurrency.py`
- Modify: `store/backend/tests/test_migrations.py`

**Interfaces:**
- Consumes: `Product.cost_price_paise`, `Product.cost_basis_base_quantity`, `BillLine.base_quantity`, existing integer half-up `price_for_base_quantity`, and `store.manage`.
- Produces: nullable persisted `BillLine.cost_price_paise`, `cost_basis_base_quantity`, and `line_cost_total_paise`; owner-only `GET /api/v1/bills/{bill_id}/cost`.

- [x] **Step 1: Write failing migration, checkout and privacy tests**

Add these separately named tests:

- `test_checkout_snapshots_known_product_cost_on_every_bill_line`
- `test_checkout_keeps_cost_null_when_product_cost_basis_is_unknown`
- `test_product_cost_change_after_checkout_does_not_rewrite_bill_cost`
- `test_bill_cost_endpoint_requires_store_manage`
- `test_standard_bill_response_never_contains_cost_fields`
- `test_checkout_failure_rolls_back_line_cost_snapshots`
- `test_bill_line_cost_snapshot_metadata_is_registered`

Use this literal known-cost case:

```text
Product cost: 100000 paise per 25000 grams
Bill line: 5000 grams
Expected line cost: 20000 paise
```

For an unknown cost basis (`cost_basis_base_quantity = null`), assert all three
line cost fields and the bill's total cost and gross profit are `null`.

- [x] **Step 2: Run the focused tests and verify they fail**

```bash
cd backend
uv run pytest \
  tests/test_checkout.py \
  tests/test_checkout_concurrency.py \
  tests/test_migrations.py -q
```

Expected: FAIL because BillLine has no cost snapshot columns or owner-only cost
endpoint.

- [x] **Step 3: Add nullable BillLine cost columns**

Generate the migration and add these model fields:

```python
cost_price_paise: Mapped[int | None] = mapped_column(Integer, nullable=True)
cost_basis_base_quantity: Mapped[int | None] = mapped_column(Integer, nullable=True)
line_cost_total_paise: Mapped[int | None] = mapped_column(Integer, nullable=True)
```

Add database constraints requiring every stored value to be non-negative, the
basis to be positive when present, and the three values to be either all null
or all present. Existing bill lines remain null because their historical cost
cannot be reconstructed reliably. Set migration revision
`b91f2c6d4e70` and `down_revision = "a3f5c7d9e1b2"`.

- [x] **Step 4: Freeze cost inside the checkout transaction**

After products are locked and before stock is deducted, set every line's cost
snapshot from its locked Product:

```python
if product.cost_basis_base_quantity is None:
    line.cost_price_paise = None
    line.cost_basis_base_quantity = None
    line.line_cost_total_paise = None
else:
    line.cost_price_paise = product.cost_price_paise
    line.cost_basis_base_quantity = product.cost_basis_base_quantity
    line.line_cost_total_paise = price_for_base_quantity(
        base_quantity=line.base_quantity,
        price_paise=product.cost_price_paise,
        priced_base_quantity=product.cost_basis_base_quantity,
    )
```

Use the same integer half-up calculation as sale-price totals. Do not copy cost
when the draft line is created, because cost can change before checkout.

- [x] **Step 5: Add an owner-only cost projection**

Do not add cost fields to `BillLineResponse` or `BillResponse`. Add:

```python
class BillLineCostResponse(BaseModel):
    bill_line_id: uuid.UUID
    cost_price_paise: int | None
    cost_basis_base_quantity: int | None
    line_cost_total_paise: int | None


class BillCostResponse(BaseModel):
    bill_id: uuid.UUID
    total_revenue_paise: int
    total_cost_paise: int | None
    gross_profit_paise: int | None
    lines: list[BillLineCostResponse]
```

Expose `GET /api/v1/bills/{bill_id}/cost` with
`require_permission("store.manage")`. If any line cost is unknown, both
`total_cost_paise` and `gross_profit_paise` must be null rather than a partial
or misleading total.

- [x] **Step 6: Run backend verification**

```bash
cd backend
uv run pytest \
  tests/test_checkout.py \
  tests/test_checkout_concurrency.py \
  tests/test_migrations.py -q
./scripts/run_tests.sh
```

Expected: migration, checkout, rollback, privacy and all backend gates pass.

- [x] **Step 7: Commit Task 2**

```bash
git add \
  store/backend/alembic/versions/b91f2c6d4e70_bill_line_cost_snapshots.py \
  store/backend/src/billing/models.py \
  store/backend/src/billing/schemas.py \
  store/backend/src/billing/checkout_service.py \
  store/backend/src/billing/router.py \
  store/backend/tests/test_checkout.py \
  store/backend/tests/test_checkout_concurrency.py \
  store/backend/tests/test_migrations.py
git commit -m "feat(billing): snapshot product cost at checkout"
```

## Task 3: Permanently delete only an unused product

**Files:**
- Modify: `store/backend/src/shared/errors.py`
- Modify: `store/backend/src/catalog/service.py`
- Modify: `store/backend/src/catalog/router.py`
- Modify: `store/backend/tests/test_catalog.py`

**Interfaces:**
- Consumes: `If-Match`, `Idempotency-Key`, `catalog.write`, Product stock and history relationships.
- Produces: `DELETE /api/v1/products/{product_id}` returning HTTP 204; `409 product_not_deletable` with explicit blocking reasons.

- [x] **Step 1: Replace the old “DELETE always returns 405” test with eligibility tests**

Cover all five cases in separately named tests:

- `test_unused_zero_stock_product_can_be_permanently_deleted`
- `test_nonzero_stock_product_cannot_be_permanently_deleted`
- `test_product_with_ledger_cannot_be_permanently_deleted`
- `test_product_on_draft_or_completed_bill_cannot_be_permanently_deleted`
- `test_delete_retry_with_same_idempotency_key_returns_204`

For rejection, require this response shape:

```json
{
  "error": {
    "code": "product_not_deletable",
    "details": {"reasons": ["nonzero_stock", "ledger_history", "bill_history"]}
  }
}
```

Only include reasons that actually apply, in the fixed order shown above.
After every rejected deletion, fetch the product again and assert that its
version, selling-option IDs and barcode are unchanged.

- [x] **Step 2: Run the focused test and verify it fails because DELETE is still 405**

```bash
cd backend
uv run pytest tests/test_catalog.py -q
```

- [x] **Step 3: Implement the typed error and atomic service method**

Add `ProductNotDeletableException` with code `product_not_deletable`. Implement
`CatalogService.permanently_delete_unused_product(db: AsyncSession, tenant:
TenantContext, product_id: uuid.UUID, expected_version: int, idempotency_key:
uuid.UUID) -> None`.

The method must:

1. Claim idempotency for `DELETE /api/v1/products/{product_id}`.
2. Lock the store-scoped Product row.
3. Enforce the expected version.
4. Collect `nonzero_stock`, `ledger_history`, and `bill_history` blockers.
5. Raise one typed 409 without mutating anything when blockers exist.
6. Delete only when the blocker list is empty.
7. Allow Product-owned options and barcode assignments to cascade only in this
   unused case.
8. Store the 204 idempotency result and commit atomically.

- [x] **Step 4: Add the route**

```python
@catalog_router.delete("/{product_id}", status_code=status.HTTP_204_NO_CONTENT)
async def permanently_delete_unused_product(
    product_id: uuid.UUID,
    expected_version: int = Depends(require_if_match),
    idempotency_key: uuid.UUID = Depends(require_idempotency_key),
    tenant: TenantContext = Depends(require_permission("catalog.write")),
    db: AsyncSession = Depends(get_db_session),
) -> Response:
    await CatalogService.permanently_delete_unused_product(
        db, tenant, product_id, expected_version, idempotency_key
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)
```

- [x] **Step 5: Run backend verification**

```bash
cd backend
uv run pytest tests/test_catalog.py -q
./scripts/run_tests.sh
```

Expected: all backend gates pass.

- [x] **Step 6: Commit Task 3**

```bash
git add store/backend/src/shared/errors.py store/backend/src/catalog/service.py store/backend/src/catalog/router.py store/backend/tests/test_catalog.py
git commit -m "feat(catalog): allow permanent deletion of unused products"
```

## Task 4: Expose the safe removal choices in Flutter

**Files:**
- Modify: `store/app/lib/features/inventory/data/product_repository.dart`
- Modify: `store/app/lib/features/inventory/data/remote_product_repository.dart`
- Modify: `store/app/lib/core/errors/app_exception.dart`
- Modify: `store/app/lib/core/network/api_client.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form/product_delete_dialog.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart`
- Modify: `store/app/test/features/inventory/presentation/product_lifecycle_flow_test.dart`
- Modify: `store/app/test/features/inventory/data/remote_product_repository_test.dart`

**Interfaces:**
- Consumes: Task 3 DELETE endpoint and `product_not_deletable` details.
- Produces: `ProductRepository.permanentlyDeleteUnusedProduct(Product product, {required String idempotencyKey})` and an explicit two-level removal UX.

- [x] **Step 1: Write failing repository and widget tests**

Repository test:

```dart
await repository.permanentlyDeleteUnusedProduct(
  product,
  idempotencyKey: 'delete-key',
);
expect(request.method, 'DELETE');
expect(request.path, '/api/v1/products/${product.id}');
expect(request.headers['If-Match'], '"${product.version}"');
expect(request.headers['Idempotency-Key'], 'delete-key');
```

Widget tests must prove:

- the normal primary action is **Make inactive**, not permanent deletion;
- **Delete permanently** is visually secondary and requires a second explicit
  confirmation containing “Only products that have never been stocked or
  billed can be permanently deleted”;
- `product_not_deletable` leaves the product visible and offers **Make inactive**;
- the rejection dialog explains each blocker returned by the backend instead of
  collapsing stock, ledger and bill blockers into a generic history message;
- success returns to Inventory and removes the product from local state.

- [x] **Step 2: Run the focused tests and verify they fail**

```bash
cd app
../.tooling/flutter/bin/flutter test \
  test/features/inventory/data/remote_product_repository_test.dart \
  test/features/inventory/presentation/product_lifecycle_flow_test.dart
```

- [x] **Step 3: Add the repository contract and typed error mapping**

Use this signature in the interface, remote implementation and test doubles:

```dart
Future<void> permanentlyDeleteUnusedProduct(
  Product product, {
  required String idempotencyKey,
});
```

Map backend code `product_not_deletable` to a typed exception carrying
`List<String> reasons`. Do not match human-readable message strings.

- [x] **Step 4: Implement the two-level removal dialog**

The first dialog offers:

```text
Cancel
Delete permanently
Make inactive
```

`Make inactive` remains the emphasized safe action. Permanent deletion opens a
second confirmation and calls the new repository method. If rejected, preserve
the form and offer deactivation without automatically performing it.

- [x] **Step 5: Run Flutter verification**

```bash
cd app
../.tooling/flutter/bin/flutter test \
  test/features/inventory/data/remote_product_repository_test.dart \
  test/features/inventory/presentation/product_lifecycle_flow_test.dart
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test
```

Expected: focused tests, analyzer and the full Flutter suite pass.

- [x] **Step 6: Refresh Graphify and commit Task 4**

```bash
cd ..
graphify update .
git add \
  store/app/lib/features/inventory/data/product_repository.dart \
  store/app/lib/features/inventory/data/remote_product_repository.dart \
  store/app/lib/core/errors/app_exception.dart \
  store/app/lib/core/network/api_client.dart \
  store/app/lib/features/inventory/application/inventory_controller.dart \
  store/app/lib/features/inventory/presentation/product_form/product_delete_dialog.dart \
  store/app/lib/features/inventory/presentation/product_form_page.dart \
  store/app/test/features/auth/presentation/rbac_navigation_test.dart \
  store/app/test/features/inventory/application/inventory_controller_test.dart \
  store/app/test/features/inventory/presentation/inventory_page_test.dart \
  store/app/test/features/inventory/presentation/product_lifecycle_flow_test.dart \
  store/app/test/features/inventory/data/remote_product_repository_test.dart \
  store/app/test/widget_test.dart \
  docs/inventory/plans/2026-10-14-product-history-decoupling-plan.md
git diff --cached --check
git commit -m "feat(inventory): distinguish deactivation from unused-product deletion"
```

## Exit criteria

- Checkout freezes known product cost basis and exact line cost on every bill line.
- Unknown historical cost stays null and cannot produce a misleading profit value.
- Ordinary cashier/customer bill responses contain no cost or margin fields.
- An owner can retrieve cost and gross profit through the `store.manage` endpoint.
- Later Product cost edits never rewrite completed BillLine cost snapshots.
- Completed bills remain readable entirely from their stored line snapshots.
- Completed bill history does not independently lock ordinary product edits.
- Inventory ledger history continues to lock the base stock unit.
- Open drafts explicitly block base-unit changes.
- Only zero-stock products with no ledger or bill history can be permanently deleted.
- Historically used products remain removable from daily work through deactivation.
- Backend and Flutter full verification gates pass.

## Deferred follow-up

Changing `piece`, `gram` or `millilitre` after ledger history remains outside
this plan. If real user feedback proves that workflow necessary, write a
separate design for versioned `InventoryBasis` records, explicit conversion or
opening-balance transfer, ledger basis snapshots and draft-bill migration. Do
not hide that accounting migration inside the ordinary Edit Product form.
