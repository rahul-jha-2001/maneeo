# Phases C and D — Product Setup and Stock Receipt Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Every lettered task has its own test gate and commit.

**Status:** Corrected after contract and UX review. Coding still requires explicit authorization.  
**Parent plan:** [`2026-10-12-loose-and-packaged-selling-implementation-plan.md`](2026-10-12-loose-and-packaged-selling-implementation-plan.md)  
**Specs:** [`../specs/2026-10-12-product-entry-stock-and-billing-workflow.md`](../specs/2026-10-12-product-entry-stock-and-billing-workflow.md), [`../specs/2026-10-12-barcode-resolution-contract.md`](../specs/2026-10-12-barcode-resolution-contract.md)  
**Prerequisite:** [Phase B](2026-10-12-phase-b-flutter-domain-plan.md) Tasks 8A–8F and 9 complete, reviewed and green.  
**Goal:** Let a shopkeeper define how a product is counted and sold, add optional fixed packs with barcodes, save the product with zero stock, and then receive stock by pack or exact custom quantity.  
**Architecture:** Product definition and stock receipt remain separate mutations. The form owns identity, stock basis, sale options, provisional cost estimate and low-stock threshold; `ReceiveStockPage` sends the raw `PackStockReceipt` or `CustomStockReceipt`, and the backend alone computes the stock delta.  
**Tech stack:** Flutter, Dart, Riverpod, Material 3, Drift cache through Phase B repositories, Flutter test.  
**Layout reference:** `docs/inventory/assets/product-entry-and-stock-workflow-v1.png`. It defines hierarchy and interaction intent; the specification and Material behavior win where they differ.  
**Working directory:** `unknown/`.

## Global Constraints

- This is an Android **Operate** surface used repeatedly on compact, affordable phones. Speed, clarity and recoverability outrank decoration.
- Product creation always sends `openingStockBaseQuantity: 0`. Initial stock is recorded through the receipt flow after the product exists.
- Keep the provisional cost estimate in the product form, but persist the exact `costBasisBaseQuantity`. Blank cost maps to zero paise and a null basis.
- Existing products show stock basis as read-only. The current API cannot prove that both ledger and bill-line history are absent, so the client must not claim a base unit is safe to change.
- Pack and measured quantities use exact integer conversion via `parseBaseQuantity`; no `double`, `.round()` or `toStringAsFixed()` may determine persisted quantities or money.
- Receipt requests send raw `packCount` or `inputQuantity` plus `inputUnit`; they never send `deltaBaseQuantity`.
- Receipt purchase cost is historical receipt data and does not overwrite the product-level provisional cost estimate.
- The backend is authoritative for option lifecycle, duplicate barcodes, receipt conversion, stock totals and permissions.
- Loose edible-oil behavior remains disabled by default pending launch-state compliance review. Tobacco examples and single-cigarette onboarding are excluded.
- Minimum touch target is 48 × 48 logical pixels. All screens must work at 360 × 640, 200% text scale and with a 300-pixel keyboard inset.
- Use Material theme roles and typography; do not introduce raw colors, fixed text sizes or custom platform controls.
- Do not hand all of Phase C/D to one agent. Execute and review one lettered task at a time.

## Review Focus

1. A saved product must not acquire stock until a separate receipt succeeds — pinned in Tasks 11A and 13C.
2. Changing a sale-price basis must never silently reinterpret the cost estimate — pinned in Tasks 11A and 11B.
3. Retired options must remain visible as history but absent from update payloads — pinned in Task 12B.
4. A network-uncertain receipt retry must reuse its key, while edited input must create a new key — pinned in Task 13B.
5. A pack scan must preselect only that exact active pack; a stale pack must not fall back to another option — pinned in Task 13C.

## Graph Impact Map

Re-run symbol searches before editing; the current line numbers come from the pre-Phase-C tree.

| Surface or symbol | Current use | Owner |
|---|---|---|
| `ProductFormPage` | Inventory add/edit, inventory unknown scan, billing unknown scan and assign flow | 10B preserves constructor behavior and saved-product result |
| `product_form_page.dart` | About 1,489 lines with state, conversion, option sheet, save and delete mixed together | 10A–12B split it into focused files; final page stays under 400 lines |
| `productOpeningStockKey` | Used by old form tests | Removed in 11A; stock tests move to `ReceiveStockPage` |
| `productCostPriceKey` | Existing tests and form | Retained on the provisional cost estimate field |
| `_primaryConversion`, `_stockUnitMultiplier` | Couple sale basis and stock entry | Removed in 11A |
| `InventoryController.adjustStock` | Only old `StockEntrySheet` calls it | 13A introduces `receiveStock` and `correctStock`; old method removed from controller |
| `StockEntrySheet` | Inventory row and known-product scan | Replaced by full `ReceiveStockPage` in 13B/13C |
| Inventory barcode lookup | Uses legacy `findByBarcode` | 13C switches to Phase B `resolveBarcode` |
| Stock ledger presentation | Displays only base-unit delta and reason | 13D renders immutable receipt snapshots |

## Shared Verification Helper

Create once in Task 10A at `test/support/compact_device.dart`:

```dart
Future<void> pumpCompactDevice(
  WidgetTester tester,
  Widget app, {
  double textScale = 2,
  double keyboardInset = 0,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(360, 640),
        textScaler: TextScaler.linear(textScale),
        viewInsets: EdgeInsets.only(bottom: keyboardInset),
      ),
      child: app,
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}
```

## Standard Commands

```bash
flutter test --concurrency=1 --no-pub <focused-test-path>
flutter test --concurrency=1 --no-pub test/features/inventory
flutter analyze
dart format --output=none --set-exit-if-changed lib test
```

---

## Task 10A: Exact form state and quantity-entry primitives

**Files:**
- Create: `lib/features/inventory/application/quantity_entry.dart`
- Create: `lib/features/inventory/presentation/product_form/product_form_state.dart`
- Create: `test/features/inventory/application/quantity_entry_test.dart`
- Create: `test/features/inventory/presentation/product_form/product_form_state_test.dart`
- Create: `test/support/compact_device.dart`

**Consumes:** Phase B `Product`, active/retired `SellingOption`, `CatalogSuggestion`, `SellingOptionKind` and cost-basis fields.  
**Produces:** Exact typed input state shared by product setup and stock receipt.

```dart
enum QuantityUnit { item, gram, kilogram, millilitre, litre }

extension QuantityUnitRules on QuantityUnit {
  BaseUnit get baseUnit => switch (this) {
    QuantityUnit.item => BaseUnit.piece,
    QuantityUnit.gram || QuantityUnit.kilogram => BaseUnit.gram,
    QuantityUnit.millilitre || QuantityUnit.litre => BaseUnit.millilitre,
  };

  int get baseUnitsPerInputUnit => switch (this) {
    QuantityUnit.kilogram || QuantityUnit.litre => 1000,
    QuantityUnit.item || QuantityUnit.gram || QuantityUnit.millilitre => 1,
  };

  ReceiptInputUnit get receiptInputUnit => switch (this) {
    QuantityUnit.item => ReceiptInputUnit.piece,
    QuantityUnit.gram => ReceiptInputUnit.gram,
    QuantityUnit.kilogram => ReceiptInputUnit.kilogram,
    QuantityUnit.millilitre => ReceiptInputUnit.millilitre,
    QuantityUnit.litre => ReceiptInputUnit.litre,
  };
}

final class QuantityEntry {
  const QuantityEntry({required this.amount, required this.unit});
  final String amount;
  final QuantityUnit unit;
}

int? quantityEntryToBaseQuantity(
  QuantityEntry entry, {
  required BaseUnit expectedBaseUnit,
  bool emptyIsNull = true,
});
String formatBaseQuantity(BaseUnit baseUnit, int baseQuantity);
```

`quantityEntryToBaseQuantity` delegates to existing `parseBaseQuantity`. It returns null only for permitted empty input and throws `ValidationException` for zero, negative, malformed, cross-family or nonrepresentable input. `formatBaseQuantity` uses quotient/remainder arithmetic; 2,500 grams renders `2.5 kg`, 500 grams renders `500 g`, and no `double` is used.

State contracts:

```dart
enum DefaultSaleMode { item, looseQuantity, fixedPackOnly }

final class PackEntry {
  const PackEntry({
    required this.id,
    required this.name,
    required this.contains,
    required this.price,
    required this.barcode,
    required this.isActive,
  });

  final String? id;
  final String name;
  final QuantityEntry contains;
  final String price;
  final String? barcode;
  final bool isActive;
}

final class ProductFormState {
  const ProductFormState({
    required this.name,
    required this.barcode,
    required this.category,
    required this.selectedImagePath,
    required this.catalogEntryId,
    required this.baseUnit,
    required this.saleMode,
    required this.defaultOptionId,
    required this.priceBasis,
    required this.defaultPack,
    required this.sellingPrice,
    required this.costPrice,
    required this.costBasisBaseQuantity,
    required this.lowStockAlert,
    required this.activePacks,
    required this.retiredPacks,
  });

  final String name;
  final String barcode;
  final String category;
  final String? selectedImagePath;
  final String? catalogEntryId;
  final BaseUnit baseUnit;
  final DefaultSaleMode saleMode;
  final String? defaultOptionId;
  final QuantityEntry priceBasis;
  final PackEntry? defaultPack;
  final String sellingPrice;
  final String costPrice;
  final int? costBasisBaseQuantity;
  final QuantityEntry? lowStockAlert;
  final List<PackEntry> activePacks;
  final List<PackEntry> retiredPacks;

  bool get needsCostBasisConfirmation =>
      costPrice.trim().isNotEmpty && costBasisBaseQuantity == null;
}
```

`ProductFormState` contains identity fields, `catalogEntryId`, `baseUnit`, `saleMode`, default option ID, exact price basis, optional fixed default pack, selling price, optional cost estimate, nullable exact cost basis, low-stock threshold, active packs, retired packs and selected image path. It contains no opening-stock field. Its derived `needsCostBasisConfirmation` is true when cost text is nonblank and `costBasisBaseQuantity` is null.

Factory rules:

- `blank`: piece/item default, empty cost and threshold, no pack cards.
- `blank(suggestion:)`: prefill name/category/barcode/provenance; `netContentUnit` is only an editable initial stock-basis hint.
- `fromProduct`: first active option in sort order is the default; remaining active fixed options become active packs; `retiredSellingOptions` become retired packs; reconstruct cost basis from `costBasisBaseQuantity` without assuming it equals the selling basis.

- [ ] **Step 1: Baseline.** Run `flutter analyze` and the full Flutter suite. Stop and report any failure.
- [ ] **Step 2: Write failing exact-quantity tests:** `2.5 kg → 2500`, `0.0005 kg` rejected, `1.5 item` rejected, litre on gram rejected, `2500 g → "2.5 kg"`, `500 ml → "500 ml"`.
- [ ] **Step 3: Write failing state tests:** blank state has no packs/opening stock; catalogue suggestion is editable state; measured/fixed defaults reconstruct correctly; active and retired packs remain separate; legacy nonzero cost with null basis is marked unconfirmed rather than inferred.
- [ ] **Step 4: Run** both focused files. Expected: compile failure.
- [ ] **Step 5: Implement** the primitives and state factories.
- [ ] **Step 6: Verify** focused tests and `flutter analyze`.
- [ ] **Step 7: Commit** `feat(inventory): add exact product form state`.

**Acceptance:** Form state contains no sale-derived opening-stock conversion and no lifecycle defaults that can revive retired packs.

---

## Task 10B: Product identity and stock-basis step

**Files:**
- Create: `lib/features/inventory/presentation/product_form/product_identity_step.dart`
- Create: `lib/features/inventory/presentation/barcode_capture_page.dart`
- Create: `test/features/inventory/presentation/product_form/product_identity_step_test.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart`
- Modify: `lib/features/inventory/presentation/inventory_page.dart` (use shared capture page)
- Test: `test/features/inventory/presentation/product_form_page_test.dart`

**Consumes:** Task 10A state and existing scanner builder.  
**Produces:** Step 1 of the approved flow and a reusable product/pack barcode capture surface.

`ProductFormPage` keeps these inputs and adds suggestion support:

```dart
const ProductFormPage({
  this.product,
  this.initialBarcode,
  this.suggestion,
  super.key,
});

final Product? product;
final String? initialBarcode;
final CatalogSuggestion? suggestion;
```

Identity step order:

1. Product name (`productNameKey`).
2. Optional barcode with 48 × 48 scan action (`productBarcodeKey`).
3. Optional category.
4. Optional photo (`pickProductPhotoKey`).
5. “How is stock counted?” (`productBaseUnitKey`) with **By item**, **By weight**, **By volume**.
6. Consequence text: items count individually; weight stores grams; volume stores millilitres.
7. **Continue**.

Behavior:

- New products may change stock basis. If active unsaved pack state exists, changing it requires confirmation and clears incompatible sale/cost/pack state only after confirmation.
- Existing products display a read-only basis row and **Why?** explanation. Do not query only the ledger and imply that an empty ledger makes the change safe; draft or completed bill history can also lock the unit.
- Suggestion banner says “Suggested from {source} · {confidence} confidence. Check every field before saving.” Suggested content stays editable.
- Continue requires a nonblank name and selected basis.
- Android system Back from step 2 returns to step 1 without losing input. Back from step 1 exits normally.
- The shared capture page ignores detections after the first and returns the trimmed code.

- [ ] **Step 1: Write failing identity tests** for all three choices and semantics, consequence text, scanner fill, suggestion banner, empty-name validation, read-only existing basis and the exact Why text.
- [ ] **Step 2: Add compact-device tests** at 200% text and with keyboard inset; tiles stack vertically, action remains reachable, and no overflow occurs.
- [ ] **Step 3: Add page-shell tests** proving Continue/Back retains every step-1 value and cancelled basis-change confirmation preserves prior state.
- [ ] **Step 4: Run** presentation tests. Expected: compile failure.
- [ ] **Step 5: Implement** the identity step, shared capture page and two-step shell. Do not rebuild the selling screen in this task; adapt the existing body behind step 2.
- [ ] **Step 6: Verify** inventory and billing presentation tests plus `flutter analyze`.
- [ ] **Step 7: Commit** `feat(inventory): add product identity and stock basis step`.

**Acceptance:** Step 1 contains no price, cost or stock quantity field, and existing products cannot be led into a backend base-unit conflict from the normal form.

---

## Task 11A: Product-form mapper, cost basis and controller contract

**Files:**
- Create: `lib/features/inventory/application/product_form_mapper.dart`
- Create: `test/features/inventory/application/product_form_mapper_test.dart`
- Modify: `lib/features/inventory/application/inventory_controller.dart`
- Test: `test/features/inventory/application/inventory_controller_test.dart`

**Consumes:** Task 10A state and Phase B domain/repository contracts.  
**Produces:** One pure, exact conversion from UI state to product mutation input.

Update controller inputs:

```dart
final class SellingOptionInput {
  const SellingOptionInput({
    required this.id,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.price,
    required this.pricedBaseQuantity,
    required this.kind,
    required this.barcode,
  });

  final String? id;
  final String label;
  final int baseUnitsPerInputUnit;
  final String price;
  final int pricedBaseQuantity;
  final SellingOptionKind kind;
  final String? barcode;
}
```

`ProductFormInput` contains name, barcode, category, optional cost text, nullable `costBasisBaseQuantity`, selling price, base unit, nullable low-stock base quantity, active selling options, selected image path and catalogue entry ID. It contains no opening stock.

```dart
final class ProductFormInput {
  const ProductFormInput({
    required this.name,
    required this.barcode,
    required this.category,
    required this.costPrice,
    required this.costBasisBaseQuantity,
    required this.defaultSellingPrice,
    required this.baseUnit,
    required this.lowStockThresholdBaseQuantity,
    required this.sellingOptions,
    required this.selectedImagePath,
    required this.catalogEntryId,
  });

  final String name;
  final String barcode;
  final String category;
  final String costPrice;
  final int? costBasisBaseQuantity;
  final String defaultSellingPrice;
  final BaseUnit baseUnit;
  final int? lowStockThresholdBaseQuantity;
  final List<SellingOptionInput> sellingOptions;
  final String? selectedImagePath;
  final String? catalogEntryId;
}
```

Mapper rules:

| Mode | Primary option |
|---|---|
| Item | fixed, label `item`, conversion 1, priced quantity 1 |
| Loose | measured, conversion 1, priced quantity from exact selected basis |
| Fixed-pack only | fixed, conversion and priced quantity equal the exact contained base quantity |

- Primary option is first and retains its stable ID.
- Other active fixed packs follow in state order and retain IDs.
- Retired packs are not sent.
- Blank cost becomes `costPricePaise = 0` and `costBasisBaseQuantity = null`.
- A nonblank cost requires a confirmed positive basis. New form state initially follows the primary sale basis. If the user changes sale mode or basis after entering cost, clear the cost and announce “Cost estimate cleared because its quantity basis changed.”
- Editing legacy cost with a null basis requires the user to confirm a basis before save.
- New-product creation always constructs `ProductDraft(openingStockBaseQuantity: 0)`.
- `productMutationIdentity` includes catalogue ID, cost basis, kind, barcode, option IDs and sort order so any material edit rotates the idempotency key.

- [ ] **Step 1: Write failing mapper tests:** item; loose ₹60/1 kg; loose ₹8/100 g; fixed 500 g pack; active pack IDs/order; retired omission; low-stock exact conversion; blank cost; entered cost with basis; legacy cost without confirmed basis rejected with field `costBasis`.
- [ ] **Step 2: Write controller tests** proving create sends zero opening stock, cost basis and provenance; update sends active options only; kind/barcode reach the repository; unchanged retry identity is stable and a basis change changes it.
- [ ] **Step 3: Run** application tests. Expected: failure on missing fields.
- [ ] **Step 4: Implement** the mapper and controller changes. Delete `_primaryConversion`, `_primaryPricedQuantity`, `_stockUnitMultiplier`, `_stockFriendlyUnit` and any `double` conversion from the form/controller path.
- [ ] **Step 5: Verify** application tests, full inventory tests and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(inventory): map product sales and explicit cost basis`.

**Acceptance:** Saving a product cannot create stock, and every nonblank cost estimate has an explicit persisted basis.

---

## Task 11B: “How do you sell it?” screen

**Files:**
- Create: `lib/features/inventory/presentation/product_form/quantity_unit_field.dart`
- Create: `lib/features/inventory/presentation/product_form/ways_to_sell_step.dart`
- Create: `test/features/inventory/presentation/product_form/quantity_unit_field_test.dart`
- Create: `test/features/inventory/presentation/product_form/ways_to_sell_step_test.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart`
- Test: `test/features/inventory/presentation/product_form_page_test.dart`

**Consumes:** Task 11A mapper and Task 10A state.  
**Produces:** The primary sale-mode and provisional cost UI without fixed-pack management.

`QuantityUnitField` offers only compatible units: item; g/kg; or ml/litre. It preserves exact text, exposes a semantic label and shows field errors underneath.

Screen behavior:

- Header: “{product name} · stock by item/weight/volume”.
- Item products show “Selling price per item” (`productSellingPriceKey`) without a mode choice.
- Weight/volume products show **Loose quantity** and **Fixed pack only** cards.
- For a new volume product, **Loose quantity** is disabled in this MVP and Fixed pack only is selected, with “Loose volume sales are not enabled yet.” Do not infer policy from the category name. A pre-existing measured volume option remains visible so the user is not locked out of editing unrelated fields, but the form cannot create a new one.
- Loose mode offers 100, 250, 500 and 1,000-base-unit presets plus **Custom**. Presets are mutually exclusive; Custom exposes `QuantityUnitField`.
- Fixed-only mode asks pack name, exact contained quantity and selling price.
- “Estimated purchase cost (optional)” retains `productCostPriceKey`; its label always names its basis, such as “for 1 kg” or “for this 25 kg sack”.
- Low-stock alert remains on the product form as an optional exact quantity. Opening stock is absent and `productOpeningStockKey` is retired.
- Summary appears only when valid: what the customer buys, the price basis, and what stock unit is used.
- Save action retains `saveProductKey`, uses stable-width progress content and exposes “Saving product” semantics.
- Field validation stays inline. Request-level failures preserve the complete state.

- [ ] **Step 1: Write failing field tests** for compatible units, exact text preservation, cross-family prevention and 48 × 48 controls.
- [ ] **Step 2: Write failing screen tests** for item, loose and fixed-only modes; preset/Custom behavior; cost-basis label; cost clearing after basis change; no opening-stock field; summary gating.
- [ ] **Step 3: Add compact tests** at 200% text with 300-pixel keyboard inset; content scrolls, fields do not overflow and Save remains reachable.
- [ ] **Step 4: Run** presentation tests. Expected: compile failure.
- [ ] **Step 5: Implement** the field and step, replacing the old body while keeping the two-step shell.
- [ ] **Step 6: Verify** inventory and billing presentation tests plus `flutter analyze`.
- [ ] **Step 7: Commit** `feat(inventory): add explicit ways-to-sell product step`.

**Acceptance:** The UI never exposes technical “base units” terminology, and cost, price and stock threshold each state their quantity basis.

---

## Task 12A: Fixed-pack editor

**Files:**
- Create: `lib/features/inventory/presentation/product_form/fixed_pack_sheet.dart`
- Create: `test/features/inventory/presentation/product_form/fixed_pack_sheet_test.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart` (provide shared barcode capture callback)

**Consumes:** `PackEntry`, `QuantityUnitField`, shared barcode capture page.  
**Produces:** A reusable add/edit sheet for active fixed packs.

```dart
Future<PackEntry?> showFixedPackSheet({
  required BuildContext context,
  required BaseUnit baseUnit,
  required List<PackEntry> activePacks,
  PackEntry? existing,
  Future<String?> Function()? scanBarcode,
});
```

The sheet contains pack name, compatible contained quantity, selling price and optional barcode. It shows “1 {pack} removes {quantity} from stock” when valid. Item packs require a whole quantity of at least two; weight/volume packs require a positive representable quantity. Duplicate active names and duplicate barcodes within the unsaved form are rejected before network submission.

The sheet uses Material modal behavior, IME insets, system Back, a visible drag handle, Cancel and Add/Save actions. It never dismisses on validation failure.

- [ ] **Step 1: Write failing validation tests** for required name/price, exact quantity, item count 1 rejection, duplicate name, duplicate local barcode and consequence copy.
- [ ] **Step 2: Write scanner and edit tests** proving barcode capture fills the field and editing preserves the pack ID.
- [ ] **Step 3: Add compact tests** at 200% text and 300-pixel keyboard inset; actions remain reachable and Back dismisses keyboard before sheet.
- [ ] **Step 4: Run** the focused test. Expected: compile failure.
- [ ] **Step 5: Implement** the sheet.
- [ ] **Step 6: Verify** focused tests and `flutter analyze`.
- [ ] **Step 7: Commit** `feat(inventory): add fixed-pack editor`.

**Acceptance:** A pack is described in shop language while producing an exact fixed-option payload.

---

## Task 12B: Other ways to sell, lifecycle and product save

**Files:**
- Create: `lib/features/inventory/presentation/product_form/other_ways_section.dart`
- Create: `test/features/inventory/presentation/product_form/other_ways_section_test.dart`
- Modify: `lib/features/inventory/presentation/product_form/ways_to_sell_step.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart`
- Modify: `test/features/inventory/presentation/product_form_page_test.dart`
- Modify: `test/features/inventory/presentation/inventory_page_test.dart`

**Consumes:** Tasks 11A, 11B and 12A.  
**Produces:** Complete product setup, option retirement UI and safe save behavior.

Behavior:

- Empty active list shows only **Add another way to sell**; no decorative empty card.
- Active rows show name, price, contained stock quantity, barcode when present, and a 48 × 48 menu.
- Removing an unsaved pack deletes it immediately. Removing a saved active pack asks “Stop selling {name}? Past bills keep it.” and moves it to local inactive state; Undo is available until save.
- Server-returned retired packs appear in a collapsed **Previously sold** section with “No longer sold”; they have no edit/reactivate action.
- Stable IDs travel with entries; list positions are never identities.
- `DuplicateBarcodeException` highlights the matching pack or product barcode using conflicting IDs. It retains all input and navigates to the responsible step.
- `BaseUnitLockedException` leaves all input intact, refreshes the product, returns to step 1 and explains the locked stock basis.
- `VersionConflictException` preserves local input, reloads server data for comparison and asks the user to retry deliberately; do not silently overwrite.
- Definite validation, duplicate-barcode and permission failures keep input but clear the pending idempotency key. Unchanged network-uncertain retries retain the key; any input edit clears it.
- Existing-product delete remains in the overflow menu and uses the Phase B guarded delete contract. `ProductInUseException` explains whether stock or bill history prevents deletion without discarding form state.
- Success announces “Product saved” and returns the saved `Product` to its caller. Task 13C adds the new-product stock prompt.

- [ ] **Step 1: Write failing section tests** for empty state; add/edit/remove; Undo; retired display; no retired actions; stable IDs after removing the first of three.
- [ ] **Step 2: Write failing integration tests** for duplicate product/pack barcode placement, base-unit lock recovery, version conflict, uncertain retry key retention, successful guarded deletion and stock/bill-history deletion refusal.
- [ ] **Step 3: Update old tests** to remove `productOpeningStockKey` usage and expect zero stock after product creation.
- [ ] **Step 4: Run** all inventory presentation tests. Expected: failures until integration is complete.
- [ ] **Step 5: Implement** the section, mapper wiring and save/error flow. Delete `_AdditionalOptionItem` and the old selling-option sheet.
- [ ] **Step 6: Verify** full inventory and billing tests, `flutter analyze`, and `wc -l lib/features/inventory/presentation/product_form_page.dart` at 400 or fewer lines.
- [ ] **Step 7: Commit** `feat(inventory): complete product setup and pack lifecycle`.

**Acceptance:** Saving updates active options without reactivating history, and a newly created product still has zero stock.

---

## Task 13A: Receipt preview and inventory controller commands

**Files:**
- Create: `lib/features/inventory/application/receipt_preview.dart`
- Create: `test/features/inventory/application/receipt_preview_test.dart`
- Modify: `lib/features/inventory/application/inventory_controller.dart`
- Test: `test/features/inventory/application/inventory_controller_test.dart`

**Consumes:** Phase B `PackStockReceipt`, `CustomStockReceipt`, `ReceiptInputUnit` and repository `receiveStock`.  
**Produces:** Exact local preview plus backend-authoritative receipt/correction commands.

```dart
final class ReceiptPreview {
  const ReceiptPreview({
    required this.baseQuantity,
    required this.quantityText,
    required this.totalCostText,
    required this.costEstimateText,
  });

  final int baseQuantity;
  final String quantityText;
  final String? totalCostText;
  final String? costEstimateText;
}

ReceiptPreview previewPackReceipt({
  required Product product,
  required SellingOption option,
  required int packCount,
  required int? totalCostPaise,
});

ReceiptPreview previewCustomReceipt({
  required Product product,
  required String inputQuantity,
  required ReceiptInputUnit inputUnit,
  required int? totalCostPaise,
});
```

Preview arithmetic is exact and informational. Per-unit cost text appears only when the paise calculation divides exactly at the selected display unit; otherwise show total paid without an invented rounded unit cost.

Controller methods:

```dart
Future<Product> receiveStock({
  required String productId,
  required StockReceipt receipt,
  required String idempotencyKey,
});

Future<Product> correctStock({
  required String productId,
  required int signedBaseQuantity,
  required String reason,
  required String idempotencyKey,
});
```

`receiveStock` forwards the raw receipt unchanged; it never accepts a base quantity. `correctStock` rejects zero and blank reason, then calls the legacy repository adjustment with type `correction`.

- [ ] **Step 1: Write failing preview tests:** two 25 kg sacks → 50 kg; custom `7.5` kg → 7.5 kg; 120 items; exact ₹42/kg; nondivisible cost omits per-unit estimate; incompatible unit rejected.
- [ ] **Step 2: Write controller tests** proving pack/custom payload objects are forwarded unchanged, no delta is accepted, correction requires reason, success invalidates products and ledger, and the caller-provided key is forwarded.
- [ ] **Step 3: Run** application tests. Expected: compile failure.
- [ ] **Step 4: Implement** preview and controller commands; remove the UI-facing `adjustStock` method.
- [ ] **Step 5: Verify** application tests and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(inventory): add exact stock receipt commands`.

**Acceptance:** Local preview may explain the outcome but cannot become the stock delta sent to the server.

---

## Task 13B: Receive-stock page

**Files:**
- Create: `lib/features/inventory/presentation/receive_stock_page.dart`
- Create: `test/features/inventory/presentation/receive_stock_page_test.dart`
- Modify: `lib/features/inventory/presentation/inventory_page.dart` (row action only)

**Consumes:** Task 13A commands and active fixed options from Phase B.  
**Produces:** Full-page pack/custom receipt flow.

The page accepts `Product product` and optional `String? preselectedSellingOptionId`. It shows:

- product name and formatted current stock;
- **Received as** cards for active fixed packs in sort order plus **Custom amount**;
- integer stepper for a pack, minimum one;
- exact quantity and compatible unit selector for Custom;
- optional total purchase cost;
- confirmation panel and primary button stating the computed preview quantity;
- progress, inline validation and recoverable failure state.

Selection rules:

- Exact valid preselected active fixed option wins.
- Otherwise the first active fixed pack is selected.
- With no active fixed packs, Custom is selected and no empty pack container is shown.
- Measured or retired options are never offered as receipt packs.

Submission rules:

- Pack sends `PackStockReceipt(sellingOptionId: selected.id, packCount: count, totalCostPaise: parsedCost)`.
- Custom sends `CustomStockReceipt(inputQuantity: quantity.trim(), inputUnit: selectedUnit, totalCostPaise: parsedCost)`; trimming whitespace is the only normalization.
- `ValidationException`, `InvalidStockReceiptException` and `SellingOptionInactiveException` are definite failures: show inline, refresh product when relevant, clear the key, retain inputs.
- `NetworkUnavailableException` and `ServerUnavailableException` retain the same key and inputs for retry.
- Any input change after failure clears the key.
- Success announces the backend-returned stock amount and pops with the updated `Product`.

- [ ] **Step 1: Write failing widget tests** for pack selection/stepper, custom exact input, optional cost, preview/button copy, no packs, inactive exclusion and explicit preselection.
- [ ] **Step 2: Write mutation tests** proving two sacks send only a `PackStockReceipt`; custom 7.5 kg sends the exact string; uncertain retry reuses a key; input edit rotates it; definite validation clears it.
- [ ] **Step 3: Add compact-device tests** at 200% text and 300-pixel keyboard inset; the primary action remains reachable and controls do not overflow.
- [ ] **Step 4: Run** the focused widget file. Expected: compile failure.
- [ ] **Step 5: Implement** the page and change inventory row **Add stock** to push it. Keep the existing `add-stock-{id}` key.
- [ ] **Step 6: Verify** inventory tests and `flutter analyze`.
- [ ] **Step 7: Commit** `feat(inventory): receive stock by pack or custom quantity`.

**Acceptance:** Nobody types `25000` to receive 25 kg, and the request still contains no client stock delta.

---

## Task 13C: Barcode resolution and post-save stock transition

**Files:**
- Modify: `lib/features/inventory/presentation/inventory_page.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart`
- Test: `test/features/inventory/presentation/inventory_page_test.dart`
- Test: `test/features/inventory/presentation/product_form_page_test.dart`

**Consumes:** Phase B `resolveBarcode`, Task 13B page and completed product form.  
**Produces:** Correct scan routing and an explicit product-definition-to-stock transition.

Inventory scan routing:

- `StoreAssignmentResolution` with null option ID → open `ReceiveStockPage(product)`.
- `StoreAssignmentResolution` with an active fixed option ID → open with that ID preselected.
- Missing, measured or retired option ID → show “This pack is no longer available”, refresh/re-resolve once, and add no stock.
- `CatalogSuggestionResolution` → open `ProductFormPage(initialBarcode: code, suggestion: suggestion)`.
- `UnknownBarcodeResolution` → open `ProductFormPage(initialBarcode: code)`.
- Permission/network errors retain the scanned code and offer Retry.

After successful **new** product creation, show a Material bottom sheet:

- Title: “Product saved”.
- Body: “{name} has zero stock until you record what arrived.”
- Primary: **Add stock now** → push `ReceiveStockPage`; return its updated product to the original caller.
- Secondary: **Done** → return the zero-stock saved product.

Editing an existing product skips this prompt and returns immediately.

- [ ] **Step 1: Write failing scan-routing tests** for generic assignment, pack assignment, stale option, suggestion, unknown, network Retry and no mutation on stale IDs.
- [ ] **Step 2: Write failing post-save tests** for new-product Add stock/Done, zero-stock copy, edited-product bypass and state preservation when receipt page is cancelled.
- [ ] **Step 3: Run** both presentation files. Expected: failures on old routing.
- [ ] **Step 4: Implement** routing and success sheet. Remove inventory use of legacy `findByBarcode`.
- [ ] **Step 5: Verify** full inventory and billing tests and `flutter analyze`.
- [ ] **Step 6: Commit** `feat(inventory): connect product save and barcode stock flows`.

**Acceptance:** Product creation and receipt are visibly separate, and pack scans never guess.

---

## Task 13D: Stock correction and receipt-aware ledger

**Files:**
- Create: `lib/features/inventory/presentation/stock_correction_sheet.dart`
- Create: `test/features/inventory/presentation/stock_correction_sheet_test.dart`
- Modify: `lib/features/inventory/presentation/receive_stock_page.dart`
- Modify: `lib/features/inventory/presentation/stock_ledger_sheet.dart`
- Delete: `lib/features/inventory/presentation/stock_entry_sheet.dart`
- Test: `test/features/inventory/presentation/stock_ledger_sheet_test.dart`

**Consumes:** Task 13A correction command and Phase B receipt snapshots.  
**Produces:** Separate correction UX and historically accurate ledger rows.

Correction sheet:

- Increase/Decrease segmented choice.
- Exact compatible `QuantityUnitField`.
- Required reason for both directions.
- Summary such as “Decrease stock by 2.5 kg”.
- Same uncertain-retry key rules as receipt mutation.
- Success returns the updated product and refreshes the ledger.

Ledger rendering uses snapshots, not live options and not inferred division:

- Pack receipt: `receiptInputQuantity × receiptUnitLabel`, followed by total cost when present.
- Custom receipt: original `receiptInputQuantity receiptInputUnit`, followed by total cost when present.
- Corrections: signed normalized amount plus reason.
- Sales/opening entries retain their existing type presentation.
- If an option has since been deleted, the snapshotted label still renders.
- Dates use local presentation from stored UTC; quantities use exact formatting.

- [x] **Step 1: Write failing correction tests** for increase/decrease, exact conversion, required reason, uncertain retry, changed-input key rotation and compact keyboard layout.
- [x] **Step 2: Write failing ledger tests** for pack/custom receipt snapshots, deleted-option label, optional total cost, correction reason and no receipt fields.
- [x] **Step 3: Run** the focused presentation files. Expected: compile or expectation failure.
- [x] **Step 4: Implement** the correction sheet and ledger formatting; add **Correct stock instead** to the receipt page.
- [x] **Step 5: Delete** `stock_entry_sheet.dart` and update all imports/references.
- [x] **Step 6: Verify** inventory tests, full Flutter suite and `flutter analyze`.
- [x] **Step 7: Commit** `feat(inventory): separate stock corrections and show receipt history`.

**Acceptance:** Receipts and corrections are distinct user actions, and the ledger explains what was originally entered even after product changes.

## Phase Exit Gate

- [x] `dart format --output=none --set-exit-if-changed lib test` exits 0.
- [x] `flutter analyze` reports no issues.
- [x] `flutter test --concurrency=1 --no-pub` passes completely (369/369 tests passed).
- [x] `rg -n "productOpeningStockKey|StockEntrySheet|_stockUnitMultiplier|_primaryConversion" lib test` returns no matches.
- [x] `rg -n "deltaBaseQuantity" lib/features/inventory/presentation lib/features/inventory/application` finds correction code only, never receipt code.
- [x] `rg -n "double\.tryParse|\.round\(\)|toStringAsFixed" lib/features/inventory` finds no persisted quantity or money conversion.
- [x] `wc -l lib/features/inventory/presentation/product_form_page.dart` is 400 or fewer (400 lines).
- [x] Run `graphify update .` from the monorepo root.
- [x] Record commit hashes for Tasks 10A–13D in the parent plan before Phase E:
  - Task 10A: `11792e5` (`feat(inventory): add exact product form state`)
  - Task 10B: `c2db787` (`feat(inventory): add product identity and stock basis step`)
  - Task 11A: `5dbf680` (`feat(inventory): map product sales and explicit cost basis`)
  - Task 11B: `fbacc55` (`feat(inventory): add explicit ways-to-sell product step`)
  - Task 12A: `067c72f` (`feat(inventory): add fixed-pack editor`)
  - Task 12B: `5e7f860` (`feat(inventory): complete product setup and pack lifecycle`)
  - Task 13A: `9b144e2` (`feat(inventory): add exact stock receipt commands`)
  - Task 13B: `5dd82e5` (`feat(inventory): receive stock by pack or custom quantity`)
  - Task 13C: `72a1f8e` (`feat(inventory): connect product save and barcode stock flows`)
  - Task 13D: `03be3e0` (`feat(inventory): separate stock corrections and show receipt history`)

## Out of Scope

- Billing quantity-sheet and cart changes (Phase E).
- Checkout shortage recovery (Phase F).
- Physical-device verification beyond automated compact-layout tests (final verification phase).
- Scraper, external catalogue ingestion or automatic product creation.
- Offline receipt queueing or synchronization.
- Re-enabling a server-retired selling option.
