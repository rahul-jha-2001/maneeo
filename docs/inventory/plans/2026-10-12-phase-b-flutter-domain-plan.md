# Phase B — Flutter Domain Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Every lettered task has its own test gate and commit.

**Status:** Corrected after review. Coding still requires explicit authorization.  
**Parent plan:** [`2026-10-12-loose-and-packaged-selling-implementation-plan.md`](2026-10-12-loose-and-packaged-selling-implementation-plan.md)  
**Specs:** [`../specs/2026-10-12-product-entry-stock-and-billing-workflow.md`](../specs/2026-10-12-product-entry-stock-and-billing-workflow.md), [`../specs/2026-10-12-barcode-resolution-contract.md`](../specs/2026-10-12-barcode-resolution-contract.md)  
**Prerequisite:** [Phase A](2026-10-12-phase-a-backend-contract-plan.md) merged, verified and running on the development backend.  
**Goal:** Map the final Phase A contracts into Flutter domain, remote repositories and the Drift cache without changing screens, then add one safe sale-decision resolver for later billing work.  
**Architecture:** The backend remains authoritative for barcode resolution, receipt conversion, option lifecycle and stock mutation. Flutter represents active and retired options separately, sends exact receipt inputs rather than calculated deltas, and stores response snapshots only as an online-first cache.  
**Tech stack:** Dart, Flutter, Riverpod, Drift, `ApiClient`, Flutter test.  
**Working directory:** `unknown/`.

## Global Constraints

- The app is online-first. Drift is a cache and test adapter, never an offline stock-mutation authority.
- Quantities and money use integers or exact decimal strings. Do not introduce `double` into pricing, receipt conversion or persisted quantities.
- `Product.sellingOptions` contains active options only. `Product.retiredSellingOptions` contains historical inactive options only.
- Standard product updates send active options only and never reactivate a retired option.
- Receipt requests contain either an exact pack count or an exact decimal input. They never contain a client-calculated `delta_base_quantity`.
- A supplied scanned option ID that cannot be matched to an active fixed option never falls back to a generic product sale.
- Missing or unknown backend enum/discriminator values throw `FormatException`; they are never silently defaulted.
- Do not hand the entire phase to one agent. Execute and review one lettered task at a time.

## Review Focus

1. A retired pack returned beside active options must stay retired locally and be absent from product PATCH bodies — Task 8B.
2. A pack receipt sends `pack_count` without `delta_base_quantity`; a custom receipt preserves the exact decimal string — Task 8D.
3. A stale or invalid scanned option ID adds nothing — Task 9.
4. A nullable cost basis round-trips and can be explicitly cleared — Tasks 8A and 8B.
5. A version-3 Drift database upgrades without losing bill or ledger history — Task 8E.

## Graph Impact Map

Re-run symbol searches before editing because line numbers may move.

| Symbol | Current impact | Phase B owner |
|---|---|---|
| `ProductRepository` | 2 production implementations and 12 test implementations, 14 total | 8C and 8D update every implementation when methods change |
| `SellingOption` / `Product` | Used throughout inventory, billing and tests | 8A updates constructors and fixtures explicitly; no semantic defaults |
| `BillLine` | Constructed in both billing repositories and many tests | 8F adds required snapshots and updates all constructors |
| Product JSON mapping | `remote_product_repository.dart` | 8B maps cost basis and active/retired options |
| Stock adjustment API | `ProductRepository.adjustStock` and both implementations | 8D keeps correction separate and adds receipt-oriented `receiveStock` |
| Drift schema | `app_database.dart`, schema version 3 | 8E performs the complete version-4 cache migration |
| `requiresQuantity` | Duplicated in two controllers | 9 replaces both with one pure resolver |

The 12 test `ProductRepository` implementations are in:

- `test/widget_test.dart`
- `test/features/auth/presentation/rbac_navigation_test.dart` (two implementations)
- `test/features/billing/application/billing_workspace_controller_test.dart`
- `test/features/billing/presentation/billing_lifecycle_test.dart`
- `test/features/billing/presentation/billing_permissions_test.dart`
- `test/features/billing/presentation/checkout_accessibility_test.dart`
- `test/features/billing/presentation/checkout_flow_test.dart`
- `test/features/billing/presentation/multiple_bills_test.dart`
- `test/features/billing/presentation/scanning_workspace_test.dart`
- `test/features/inventory/application/inventory_controller_test.dart`
- `test/features/inventory/presentation/inventory_page_test.dart`

## Standard Commands

```bash
flutter test --concurrency=1 --no-pub <path>
flutter analyze
dart format --output=none --set-exit-if-changed lib test
dart run build_runner build --delete-conflicting-outputs
```

---

## Task 8A: Product and selling-option domain contracts

**Files:**
- Modify: `lib/features/inventory/domain/product.dart`
- Modify: direct `SellingOption`, `SellingOptionDraft`, `ProductDraft` and `Product` constructors under `lib/` and `test/`
- Create: `test/features/inventory/domain/product_test.dart`

**Consumes:** Phase A `ProductResponse`, `SellingOptionResponse`, `selling_options` and `retired_selling_options`.  
**Produces:** Required typed option kinds, explicit cost basis, separate active/retired collections, stable sorting and clearable nullable fields.

```dart
enum SellingOptionKind {
  measured,
  fixed;

  static SellingOptionKind fromWire(String value) => switch (value) {
    'measured' => SellingOptionKind.measured,
    'fixed' => SellingOptionKind.fixed,
    _ => throw FormatException('Unknown selling option kind: $value'),
  };
}

final class SellingOptionDraft {
  const SellingOptionDraft({
    this.id,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.kind,
    this.barcode,
  });

  final String? id;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final SellingOptionKind kind;
  final String? barcode;
}

final class SellingOption {
  const SellingOption({
    required this.id,
    required this.productId,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.sortOrder,
    required this.kind,
    required this.isActive,
    this.barcode,
    this.version = 1,
  });

  final String id;
  final String productId;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final int sortOrder;
  final SellingOptionKind kind;
  final bool isActive;
  final String? barcode;
  final int version;
}
```

`ProductDraft` gains nullable `costBasisBaseQuantity` and `catalogEntryId`. `Product` gains nullable `costBasisBaseQuantity` and `retiredSellingOptions`; `sellingOptions` remains the active compatibility collection:

```dart
List<SellingOption> get activeSellingOptions =>
    ([...sellingOptions]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

List<SellingOption> get allSellingOptions => [
  ...activeSellingOptions,
  ...([...retiredSellingOptions]
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder))),
];
```

Do not add `kind = fixed`, `isActive = true`, or a base-unit fallback to production constructors. Update each call site deliberately. Test fixture helpers may provide explicit convenience values.

`Product.copyWith` must distinguish “not supplied” from “clear this nullable field”. Add the following sentinel, named parameter and constructor argument to the existing implementation:

```dart
const _notProvided = Object();
// copyWith named parameter:
Object? costBasisBaseQuantity = _notProvided,
// Product constructor argument inside copyWith:
costBasisBaseQuantity: identical(costBasisBaseQuantity, _notProvided)
    ? this.costBasisBaseQuantity
    : costBasisBaseQuantity as int?,
```

- [ ] **Step 1: Baseline.** Run `flutter analyze` and `flutter test --concurrency=1 --no-pub`. Record exact results. Stop if either fails; do not absorb unrelated repairs.
- [ ] **Step 2: Write failing domain tests.** Assert `fromWire` accepts both values and rejects `"other"`; active options sort by `sortOrder`; retired options are excluded; `copyWith(costBasisBaseQuantity: null)` clears a basis.
- [ ] **Step 3: Run** `flutter test --concurrency=1 --no-pub test/features/inventory/domain/product_test.dart`. Expected: compile failure for missing contracts.
- [ ] **Step 4: Implement the contracts** and mechanically update every direct constructor with an explicit kind and lifecycle value. Use `fixed` only for actual items/packs and `measured` for loose weight/volume fixtures.
- [ ] **Step 5: Verify** the domain test, `flutter analyze`, and the full suite.
- [ ] **Step 6: Commit** `feat(inventory): model option lifecycle and cost basis`.

**Acceptance:** No screen changes; no production constructor silently invents kind or lifecycle.

---

## Task 8B: Remote product mapping and lifecycle-safe writes

**Files:**
- Modify: `lib/features/inventory/data/remote_product_repository.dart`
- Create: `test/features/inventory/data/remote_product_repository_test.dart`

**Consumes:** Task 8A and the final Phase A product JSON.  
**Produces:** Strict product parsing and lifecycle-safe create/update bodies.

Mapping rules:

- Parse `cost_basis_base_quantity` as nullable `int`.
- Parse `selling_options` as active options; require `kind` and `is_active == true`.
- Parse `retired_selling_options` separately; require `kind` and `is_active == false`.
- Parse `base_unit` strictly; unknown values throw `FormatException`.
- Convert response timestamps to UTC.
- Create bodies send `cost_basis_base_quantity`, `catalog_entry_id`, `kind` and `barcode`.
- Update bodies send `cost_basis_base_quantity`, `kind` and `barcode`, but serialize only `product.activeSellingOptions`.
- Never serialize `retiredSellingOptions`.
- Send an option ID only when it is a valid UUID; new draft IDs stay null.

```dart
SellingOption _mapSellingOptionFromJson(
  Map<String, dynamic> json,
  String productId, {
  required bool expectedActive,
}) {
  final active = json['is_active'];
  if (active is! bool || active != expectedActive) {
    throw FormatException('Unexpected selling option lifecycle: $active');
  }
  return SellingOption(
    id: json['id'] as String,
    productId: productId,
    label: json['label'] as String,
    baseUnitsPerInputUnit: json['base_units_per_input_unit'] as int,
    pricePaise: json['price_paise'] as int,
    pricedBaseQuantity: json['priced_base_quantity'] as int,
    sortOrder: json['sort_order'] as int,
    kind: SellingOptionKind.fromWire(json['kind'] as String),
    isActive: active,
    barcode: json['barcode'] as String?,
    version: json['version'] as int? ?? 1,
  );
}
```

- [ ] **Step 1: Write failing recorded-request tests** for cost-basis round trip, explicit null basis, active/retired separation, option barcode, unknown/missing kind, missing lifecycle, unknown base unit and UTC timestamps.
- [ ] **Step 2: Add request tests** proving create sends catalogue provenance and cost basis, update sends active options only, and no retired ID occurs in the PATCH body.
- [ ] **Step 3: Run** the focused file. Expected: new assertions fail.
- [ ] **Step 4: Implement** strict mapping and request bodies.
- [ ] **Step 5: Verify** the focused file, repository tests and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(inventory): map product cost and option lifecycle contracts`.

**Acceptance:** A GET/PATCH round trip cannot reactivate a retired option.

---

## Task 8C: Barcode resolution, guarded deletion and typed errors

**Files:**
- Create: `lib/features/inventory/domain/barcode_resolution.dart`
- Modify: `lib/features/inventory/data/product_repository.dart`
- Modify: `lib/features/inventory/data/remote_product_repository.dart`
- Modify: `lib/features/inventory/application/inventory_controller.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart` (delete call only)
- Modify: `lib/core/errors/app_exception.dart`
- Modify: `lib/core/network/api_client.dart`
- Modify: all 12 test `ProductRepository` implementations listed above
- Test: `test/features/inventory/data/remote_product_repository_test.dart`
- Test: `test/core/network/api_client_test.dart`

**Consumes:** Phase A barcode-resolution and deletion contracts.  
**Produces:** `resolveBarcode` everywhere and versioned/idempotent deletion.

```dart
enum CatalogConfidence { high, medium, low }

final class CatalogSuggestion {
  const CatalogSuggestion({
    required this.catalogEntryId,
    required this.code,
    required this.suggestedName,
    this.brand,
    this.suggestedCategory,
    this.netContentValue,
    this.netContentUnit,
    required this.source,
    required this.confidence,
    this.lastVerifiedAt,
  });

  final String catalogEntryId;
  final String code;
  final String suggestedName;
  final String? brand;
  final String? suggestedCategory;
  final int? netContentValue;
  final BaseUnit? netContentUnit;
  final String source;
  final CatalogConfidence confidence;
  final DateTime? lastVerifiedAt;
}

sealed class BarcodeResolution { const BarcodeResolution(); }
final class StoreAssignmentResolution extends BarcodeResolution {
  const StoreAssignmentResolution(this.product, {this.sellingOptionId});
  final Product product;
  final String? sellingOptionId;
}
final class CatalogSuggestionResolution extends BarcodeResolution {
  const CatalogSuggestionResolution(this.suggestion);
  final CatalogSuggestion suggestion;
}
final class UnknownBarcodeResolution extends BarcodeResolution {
  const UnknownBarcodeResolution();
}
```

Repository changes:

```dart
Future<BarcodeResolution> resolveBarcode(String code);
Future<void> deleteProduct(Product product, {required String idempotencyKey});
```

Remote rules:

- Trim the code. Empty input returns `UnknownBarcodeResolution` without HTTP.
- Call `GET /api/v1/barcodes/resolve` with `queryParams: {'code': trimmed}`; switch strictly on `resolution`.
- A catalogue suggestion never constructs or returns a store `Product`.
- Unknown resolution, confidence or net-content unit throws `FormatException`.
- DELETE `/api/v1/products/{id}` sends `If-Match: product.version` and the supplied idempotency key.
- `InventoryController.deleteProduct` and the form pass the full `Product` and retain one key across an uncertain network result.
- `DriftProductRepository.resolveBarcode` may wrap generic cached `findByBarcode`, but is explicitly non-authoritative cache/test behavior.

Add `InvalidFixedQuantityException`, `SellingOptionInactiveException`, `InvalidStockReceiptException`, `DuplicateBarcodeException`, `ProductInUseException` and `BaseUnitLockedException` for the corresponding backend codes. Validate the known history reasons:

```dart
enum ProductHistoryReason { billHistory, stockHistory }
```

- [ ] **Step 1: Write failing resolution tests** for all branches, blank/no request, strict discriminators and all suggestion metadata.
- [ ] **Step 2: Write failing deletion/error tests** proving both headers and every documented error detail. Assert history reason parsing.
- [ ] **Step 3: Run** both focused files. Expected: compile failures.
- [ ] **Step 4: Implement** the domain, mapping, interface and caller changes. Update both production implementations and all 12 fakes.
- [ ] **Step 5: Verify** focused files, inventory and billing tests, and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(inventory): resolve barcodes and guard product deletion`.

**Acceptance:** Suggestions cannot be billed as store products; deletion always carries concurrency and replay protection.

---

## Task 8D: Exact stock-receipt commands and ledger snapshots

**Files:**
- Modify: `lib/features/inventory/domain/product.dart`
- Modify: `lib/features/inventory/data/product_repository.dart`
- Modify: `lib/features/inventory/data/remote_product_repository.dart`
- Modify: all 12 test `ProductRepository` implementations
- Test: `test/features/inventory/data/remote_product_repository_test.dart`

**Consumes:** Phase A receipt input and ledger response contracts.  
**Produces:** Receipt mutation separate from correction and complete immutable snapshots.

```dart
enum ReceiptInputUnit { piece, gram, kilogram, millilitre, litre }
enum StockReceiptKind { pack, custom }

sealed class StockReceipt {
  const StockReceipt({this.totalCostPaise});
  final int? totalCostPaise;
}

final class PackStockReceipt extends StockReceipt {
  const PackStockReceipt({
    required this.sellingOptionId,
    required this.packCount,
    super.totalCostPaise,
  });
  final String sellingOptionId;
  final int packCount;
}

final class CustomStockReceipt extends StockReceipt {
  const CustomStockReceipt({
    required this.inputQuantity,
    required this.inputUnit,
    super.totalCostPaise,
  });
  final String inputQuantity;
  final ReceiptInputUnit inputUnit;
}
```

Keep `adjustStock(StockAdjustment)` for corrections and legacy additions. Add:

```dart
Future<Product> receiveStock({
  required String productId,
  required StockReceipt receipt,
  required String idempotencyKey,
});
```

Remote receipt bodies include `type: addition` and one discriminated `receipt`; they omit `delta_base_quantity`:

```json
{"type":"addition","receipt":{"kind":"pack","selling_option_id":"11111111-1111-4111-8111-111111111111","pack_count":2,"total_cost_paise":210000}}
```

```json
{"type":"addition","receipt":{"kind":"custom","input_quantity":"7.5","input_unit":"kilogram","total_cost_paise":210000}}
```

`StockTransaction` gains nullable `receiptKind`, `receiptSellingOptionId`, `receiptInputQuantity`, `receiptInputUnit`, `receiptUnitLabel`, `receiptUnitBaseQuantity` and `receiptTotalCostPaise`.

Rules:

- Unknown transaction type, receipt kind or input unit throws `FormatException`.
- `receipt_input_quantity` remains a string and never becomes `double`.
- Timestamps become UTC.
- Response `delta_base_quantity` is the authoritative normalized amount.
- `receiveStock` fetches the latest product after mutation.
- `DriftProductRepository.receiveStock` throws `UnsupportedError('Stock receipts require backend validation')`; offline receipt mutation is unsupported.

- [ ] **Step 1: Write failing payload tests** for pack and custom receipts. Assert exact body equality and `body.containsKey('delta_base_quantity') == false`.
- [ ] **Step 2: Write failing ledger tests** for both receipt kinds, nullable fields, exact decimal preservation, UTC and unknown-value rejection.
- [ ] **Step 3: Run** the focused repository file. Expected: compile failure.
- [ ] **Step 4: Implement** domain, interface and remote mapping. Update Drift and all 12 fakes; fakes expose callbacks rather than calculate deltas silently.
- [ ] **Step 5: Verify** focused tests, inventory tests and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(inventory): map exact stock receipt commands`.

**Acceptance:** Flutter never submits a computed receipt delta or loses the original input representation.

---

## Task 8E: Complete Drift version-4 cache migration

**Files:**
- Modify: `lib/core/database/app_database.dart`
- Regenerate: `lib/core/database/app_database.g.dart`
- Modify: `lib/features/inventory/data/product_repository.dart`
- Test: `test/core/database/billing_schema_migration_test.dart`
- Test: `test/features/inventory/data/product_repository_test.dart`

**Consumes:** Tasks 8A and 8D.  
**Produces:** Cache schema capable of round-tripping Phase A snapshots.

Add:

```text
Products: costBasisBaseQuantity INTEGER NULL
SellingOptions: kind TEXT NOT NULL DEFAULT 'fixed', isActive INTEGER NOT NULL DEFAULT 1, barcode TEXT NULL
StockTransactions: receiptKind TEXT NULL, receiptSellingOptionId TEXT NULL,
  receiptInputQuantity TEXT NULL, receiptInputUnit TEXT NULL, receiptUnitLabel TEXT NULL,
  receiptUnitBaseQuantity INTEGER NULL, receiptTotalCostPaise INTEGER NULL
BillLines: sellingOptionKind TEXT NOT NULL DEFAULT 'fixed', productBaseUnit TEXT NOT NULL DEFAULT 'piece'
```

Set `schemaVersion => 4`; add every column within one `if (from < 4)` migration. `fixed` and `piece` are compatibility values for pre-Phase-B cached rows only and are overwritten by remote refresh.

Local mapping rules:

- retain option IDs, versions, lifecycle and barcodes;
- split rows into active and retired lists and sort each by `sortOrder`;
- round-trip cost basis and every receipt snapshot;
- replace destructive `_replaceSellingOptions` with ID-preserving cache synchronization;
- upsert the complete active-plus-retired server snapshot, deleting only absent local rows;
- never convert a retired row to active during ordinary local product edit;
- reject unknown stored enums with `FormatException`.

- [ ] **Step 1: Write a failing migration test.** Create version-3 product, option, ledger, bill and line rows; upgrade; assert defaults and nullable fields are readable.
- [ ] **Step 2: Write failing round-trip tests.** Persist active measured and retired fixed options, cost basis/barcodes, and both receipt snapshots; reconstruct and compare every field.
- [ ] **Step 3: Run** both focused files. Expected: missing-column or mapping failures.
- [ ] **Step 4: Implement**, then run `dart run build_runner build --delete-conflicting-outputs`.
- [ ] **Step 5: Verify** focused files, format, analyze and full tests.
- [ ] **Step 6: Commit** `feat(cache): persist option lifecycle and receipt snapshots`.

**Acceptance:** Version-3 data upgrades safely; cache round trips lose no lifecycle or history fields.

---

## Task 8F: Bill-line sale and stock snapshots

**Files:**
- Modify: `lib/features/billing/domain/bill.dart`
- Modify: `lib/features/billing/data/remote_billing_repository.dart`
- Modify: `lib/features/billing/data/billing_repository.dart`
- Modify: every direct `BillLine` constructor under `lib/` and `test/`
- Test: `test/features/billing/data/remote_billing_repository_test.dart`
- Test: `test/features/billing/data/billing_repository_test.dart`

**Consumes:** Phase A `selling_option_kind` and `product_base_unit`.  
**Produces:** Historical lines that explain sale mode and stock unit without the current product.

Add required fields with no production defaults:

```dart
final SellingOptionKind sellingOptionKind;
final BaseUnit productBaseUnit;
```

Remote mapping strictly parses both fields. Missing or unknown values throw `FormatException`. Drift `addLine` writes `input.sellingOption.kind` and `input.product.baseUnit`; `_loadBill` reads them.

- [ ] **Step 1: Write failing remote tests** for both fields plus missing and unknown values.
- [ ] **Step 2: Write a failing Drift round-trip test** for a measured gram line and a fixed 25,000-gram sack line.
- [ ] **Step 3: Run** both focused files. Expected: compile failure.
- [ ] **Step 4: Implement** and update every constructor explicitly; do not add `fixed` or `piece` defaults.
- [ ] **Step 5: Verify** billing tests, full tests and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(billing): retain sale and stock snapshots on lines`.

**Acceptance:** Historical bill presentation never needs a live product to interpret a line.

---

## Task 9: One safe sale-decision resolver

**Files:**
- Create: `lib/features/billing/domain/sale_decision.dart`
- Create: `test/features/billing/domain/sale_decision_test.dart`
- Modify: `lib/features/billing/application/billing_controller.dart`
- Modify: `lib/features/billing/application/billing_workspace_controller.dart`
- Modify: `lib/features/billing/presentation/billing_page.dart`

**Consumes:** Sorted active options from Task 8A.  
**Produces:** One pure rule for generic selections and option-specific scans.

```dart
sealed class SaleDecision { const SaleDecision(); }
final class DirectAdd extends SaleDecision {
  const DirectAdd(this.option, this.baseQuantity);
  final SellingOption option;
  final int baseQuantity;
}
final class NeedsSheet extends SaleDecision {
  const NeedsSheet(this.preselected);
  final SellingOption preselected;
}
final class NoActiveOption extends SaleDecision { const NoActiveOption(); }
final class InvalidScannedOption extends SaleDecision {
  const InvalidScannedOption(this.scannedOptionId);
  final String scannedOptionId;
}

SaleDecision decideSale(Product product, {String? scannedOptionId});
```

Rules:

1. Sort active options by `sortOrder`; none returns `NoActiveOption`.
2. When a scanned ID exists, find that exact active option. Missing, inactive or measured returns `InvalidScannedOption`; never continue to generic rules.
3. A matched active fixed scanned option returns `DirectAdd(option, option.baseUnitsPerInputUnit)`.
4. With no scanned ID, one active fixed option containing one base unit returns `DirectAdd(option, 1)`.
5. Every other generic/manual selection returns `NeedsSheet(active.first)`.

Callers switch exhaustively. Invalid/no-active results show an explanation and make no bill mutation. Phase E later wires backend re-resolution for `InvalidScannedOption`.

- [x] **Step 1: Write failing table tests** in `test/features/billing/domain/sale_decision_test.dart`.
- [x] **Step 2: Run** the focused domain test. Expected: compile failure.
- [x] **Step 3: Implement**, remove both `requiresQuantity` functions and update all three callers.
- [x] **Step 4: Add caller tests** proving invalid/stale scans make zero `addLine` calls and generic measured selection opens the sheet.
- [x] **Step 5: Verify** billing tests, analyze, and `rg -n "requiresQuantity" lib test` returning no matches.
- [x] **Step 6: Commit** `refactor(billing): centralize safe sale decisions` (`9d1a129`).

**Acceptance:** A stale pack scan can never silently become a one-item or loose sale.

## Phase Exit Gate

- [x] `dart format --output=none --set-exit-if-changed lib test` exits 0.
- [x] `flutter analyze` reports no issues.
- [x] `flutter test --concurrency=1 --no-pub` passes completely (256/256 tests passed).
- [x] `rg -n "receipt.*delta_base_quantity|delta_base_quantity.*receipt" lib test` finds only negative assertions/tests, not request construction.
- [x] `rg -n "requiresQuantity" lib test` returns no matches.
- [x] Run `graphify update .` from the monorepo root.
- [x] Record commit hashes for Tasks 8A–8F and 9 in the parent plan before Phase C:
  - Task 8A: `5521464` (`feat(inventory): model option lifecycle and cost basis`)
  - Task 8B: `81ad656` (`feat(inventory): map product cost and option lifecycle contracts`)
  - Task 8C: `d335cc3` (`feat(inventory): resolve barcodes and guard product deletion`)
  - Task 8D: `0889196` (`feat(inventory): map exact stock receipt commands`)
  - Task 8E: `83dcd34` (`feat(cache): persist option lifecycle and receipt snapshots`)
  - Task 8F: `8e1ef0d` (`feat(billing): retain sale and stock snapshots on lines`)
  - Task 9: `9d1a129` (`refactor(billing): centralize safe sale decisions`)

## Downstream Plan Warning

`2026-10-12-phase-c-d-product-setup-and-stock-plan.md` still contains the superseded client-calculated receipt model. Before Phase C/D implementation, revise it to call `receiveStock` with `PackStockReceipt` or `CustomStockReceipt` and remove every instruction that sends `deltaBaseQuantity` for a receipt.
