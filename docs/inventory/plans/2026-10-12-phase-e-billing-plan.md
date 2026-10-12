# Phase E — Billing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:test-driven-development` for each lettered task and `superpowers:verification-before-completion` before claiming it complete. Use `superpowers:executing-plans` when implementing directly. Execute, verify and commit only one lettered task at a time.

**Status:** Corrected after review. Coding still requires explicit authorization.  
**Parent plan:** [`2026-10-12-loose-and-packaged-selling-implementation-plan.md`](2026-10-12-loose-and-packaged-selling-implementation-plan.md)  
**Specs:** [`../specs/2026-10-12-product-entry-stock-and-billing-workflow.md`](../specs/2026-10-12-product-entry-stock-and-billing-workflow.md), [`../specs/2026-10-12-barcode-resolution-contract.md`](../specs/2026-10-12-barcode-resolution-contract.md)  
**Prerequisites:** Phase A is deployed to the development backend; Phase B is merged; Phase C/D Task 10A is merged before Task 14A, Task 10B before Task 15B UI work, and Task 11B before suggestion-to-product save tests in Task 15B.  
**Goal:** Preserve the existing scanner-first, multi-bill workspace while adding exact loose/pack quantities, pack-barcode fast entry, honest stock-use summaries and recoverable checkout shortages.  
**Layout reference:** `docs/inventory/assets/product-to-billing-workflow-v1.png`. The specs and this plan win where the mockup differs.  
**Working directories:** `unknown/` except Task 16A, which runs in `backend/`.

## Global Constraints

- The backend is authoritative for barcode resolution, option activity, line totals, bill versions and checkout stock validation. Cached product data is display support only.
- Quantities and money use integer base quantities or exact decimal strings. Do not use `double`, `.round()` or `toStringAsFixed()` for quantity or money calculations.
- Reuse Phase C `formatBaseQuantity` from `lib/features/inventory/application/quantity_entry.dart`; do not create a second formatter with different rules.
- A supplied pack option ID that is missing, retired, measured or belongs to another product is `InvalidScannedOption`. It never falls back to another option or to a generic product sale.
- A catalogue suggestion never adds a bill line. It may only begin a product-creation flow for a user with `catalog.write`.
- Draft lines do not reserve stock. Any “after checkout” value is a preview against the latest fetched stock, not a promise.
- Existing bill lines render from their own snapshots. Renaming or retiring a live option must not rewrite historical/draft line meaning.
- Changing a line’s selling option is one atomic backend PATCH. Never implement it as client-side remove-then-add.
- An uncertain network result retains the same idempotency key and intended payload. A changed payload receives a new key.
- Scanner and bill-session stale guards remain in force across lookup, sheets, bill switching, store switching and app lifecycle changes.
- Keep permissions unchanged: `billing.update` for line mutations and the existing catalogue permission for product creation.
- Preserve current checkout payment flows. Phase E changes how the draft is assembled and how stock shortage returns to the cart; it does not redesign settlement.
- Minimum touch target is 48 × 48 logical pixels. Verify 360 × 640, 200% text scale and 300 logical pixels of keyboard inset.
- Do not hand the whole phase to one agent. Stop after each lettered task’s verification and commit.

## Review Focus

1. Exact preview totals match backend half-up integer pricing — Task 14A.
2. Fixed packs accept integer pack counts only; measured quantities use exact base-unit conversion — Task 14B.
3. A stale/retired scanned pack adds nothing and does not open a generic quantity path — Task 15A.
4. Suggestions and unknown codes never mutate the bill — Task 15B.
5. Option replacement is atomic and retry-safe — Tasks 16A and 16B.
6. Checkout shortage may aggregate several lines for the same product; the UI highlights that product group without pretending one line alone caused it — Task 16C.
7. Other open drafts remain untouched throughout scan, edit and shortage recovery.

## Current Impact Map

Re-run symbol searches before editing; line numbers are deliberately omitted.

| Symbol | Current behavior | Phase E owner |
|---|---|---|
| `showQuantitySheet` / `QuantitySelection` | Returns text and asks callers to parse again | 14B returns one validated base quantity |
| `quantity_sheet.dart` | Uses `double` for controls and preview | 14A/14B remove financial and quantity doubles |
| `BillingWorkspaceController.acceptDetection` | Calls `findByBarcode` and assumes one base unit | 15A consumes `resolveBarcode` and `decideSale` |
| `ScanResolution` | Has success, quantity, not-found, rejected and discarded | 15A adds suggestion and explicit invalid-pack rejection paths |
| `UnknownBarcodeSheet` | Handles local not-found only | 15B presents non-authoritative catalogue suggestions |
| `BillCart` | Uses one control model for all lines | 16B uses line snapshots to select measured or fixed controls |
| `PATCH /bills/{bill_id}/lines/{line_id}` | Updates quantity only | 16A optionally replaces the option in the same transaction |
| `InsufficientStockException` | Stores untyped `details` | 16C maps required typed product/available/required quantities |

## Standard Commands

Run from the task’s working directory.

```bash
# Flutter
flutter test --concurrency=1 --no-pub <path>
flutter analyze
dart format --output=none --set-exit-if-changed lib test

# Backend
./scripts/run_tests.sh tests/test_billing.py tests/test_checkout.py
```

Use `test/support/compact_device.dart` from Phase C for compact/large-text tests.

---

## Task 14A: Exact quantity preview and presentation primitives

**Working directory:** `unknown/`

**Files:**
- Create: `lib/features/billing/domain/quantity_preview.dart`
- Create: `test/features/billing/domain/quantity_preview_test.dart`
- Reuse: `lib/features/inventory/application/quantity_entry.dart`

**Consumes:** Phase B `SellingOptionKind`, `priceForBaseQuantity`; Phase C `formatBaseQuantity`.  
**Produces:** Pure, integer-only preview and label functions used by the sheet and cart.

```dart
final class QuantityPreview {
  const QuantityPreview({
    required this.baseQuantity,
    required this.totalPaise,
    required this.stockBaseQuantity,
    required this.exceedsStock,
  });

  final int baseQuantity;
  final int totalPaise;
  final int stockBaseQuantity;
  final bool exceedsStock;

  int get projectedBaseQuantity =>
      exceedsStock ? 0 : stockBaseQuantity - baseQuantity;
}

QuantityPreview previewLine({
  required SellingOption option,
  required int baseQuantity,
  required int stockBaseQuantity,
});

String formatOptionPrice(SellingOption option, BaseUnit baseUnit);
List<int> quickBaseQuantities(BaseUnit baseUnit);
```

Rules:

- `previewLine` rejects non-positive `baseQuantity`, inactive options and a fixed quantity that is not divisible by `baseUnitsPerInputUnit`.
- `totalPaise` delegates to the existing `priceForBaseQuantity`; there is no second pricing formula.
- `projectedBaseQuantity` is display-only and floors at zero. The UI labels it “Projected after checkout”, never “reserved” or “guaranteed”.
- `formatOptionPrice` examples: measured ₹60 per 1,000 g → `₹60/kg`; measured ₹8 per 100 g → `₹8 per 100 g`; fixed pack → `₹1,350 per sack`.
- `quickBaseQuantities`: gram `[500, 1000, 2000]`, millilitre `[250, 500, 1000]`, piece `[]`.
- Quantity display always calls Phase C `formatBaseQuantity`; this task does not duplicate it.

- [x] **Step 1: Write failing tests** for 2,500 g at 6,000 paise/1,000 g → 15,000; 2,355 g → 14,130; 500 g at 999 paise/1,000 g → 500; legacy conversion 1,000 with 3,000 paise/500 g and 2,500 g → 15,000; two 25 kg sacks → 270,000; over-stock projection floors at zero; invalid fixed multiple throws; formatting and quick quantities match the rules above.
- [x] **Step 2:** Run `flutter test --concurrency=1 --no-pub test/features/billing/domain/quantity_preview_test.dart`. Expected: fail because the file/API does not exist.
- [x] **Step 3:** Implement only the pure functions.
- [x] **Step 4:** Run the focused test, `flutter analyze`, formatting check and `rg -n "double|toStringAsFixed|\.round\(" lib/features/billing/domain/quantity_preview.dart`. The grep must return no calculation code.
- [x] **Step 5:** Commit `feat(billing): add exact quantity preview primitives`.

**Acceptance:** Preview values match the backend’s integer half-up rule for every fixture.

---

## Task 14B: Measured and fixed quantity sheet

**Working directory:** `unknown/`

**Files:**
- Create: `lib/features/billing/presentation/quantity/measured_quantity_input.dart`
- Create: `lib/features/billing/presentation/quantity/fixed_pack_stepper.dart`
- Create: `test/features/billing/presentation/quantity_sheet_test.dart`
- Modify: `lib/features/billing/presentation/quantity_sheet.dart`
- Modify: `lib/features/billing/presentation/billing_page.dart`
- Modify: affected tests under `test/features/billing/presentation/`

**Consumes:** Task 14A, Phase B `NeedsSheet`, Phase C exact formatter and compact-device helper.  
**Produces:** One validated `QuantitySelection`; callers never parse the same input again.

```dart
final class QuantitySelection {
  const QuantitySelection({
    required this.sellingOption,
    required this.baseQuantity,
  });

  final SellingOption sellingOption;
  final int baseQuantity;
}

enum QuantitySheetIntent { add, edit }

Future<QuantitySelection?> showQuantitySheet({
  required BuildContext context,
  required Product product,
  int? billNumber,
  SellingOption? preselected,
  int? initialBaseQuantity,
  bool allowOptionChange = true,
  QuantitySheetIntent intent = QuantitySheetIntent.add,
  ValueChanged<BuildContext>? onRouteBuilt,
});
```

Sheet behavior:

- Header pins `ADDING TO BILL #24`, product name and current stock. Only `product.activeSellingOptions`, sorted by `sortOrder`, are selectable.
- Default selection is `preselected` when it is still active; otherwise the first active option. No active option closes with no result and shows the caller a typed unavailable message.
- Measured option: quick chips plus Custom. A quick chip is the only current input until Custom is selected. Custom uses `parseBaseQuantity` with the option conversion and preserves its exact string.
- Fixed option: integer pack stepper, minimum one, no decimal field. `baseQuantity = packCount * baseUnitsPerInputUnit`.
- Switching option resets input deliberately: measured begins unselected unless `initialBaseQuantity` belongs to that preselected measured option; fixed begins at one pack unless the initial quantity is a valid multiple of the preselected fixed option.
- `allowOptionChange: false` shows only the preselected option. Task 16B uses this during same-option quantity editing until the atomic replacement API is available.
- Calculation and total come from Task 14A. Above-stock input stays visible, shows `Only <available> available`, and disables Add; it is never clamped.
- Stock helper says `Uses 2.5 kg from current stock · projected after checkout: 47.5 kg` or `Uses 25 kg from current stock`.
- In add mode the primary action reads `Add ₹150 to Bill #24`; in edit mode it reads `Update line · ₹150`. Task 16B uses edit mode.
- The sheet is scrollable, applies `viewInsets.bottom`, and keeps actions in the scroll content. Back dismisses the keyboard before dismissing the sheet.
- Maintain stable test keys `quantityInputKey`, `quantityDecrementKey`, `quantityIncrementKey`, `addQuantityKey` on their new equivalents.

- [x] **Step 1: Write failing widget tests** for measured quick/Custom exclusivity; exact 2.355 kg price; nonrepresentable 0.0005 kg error; fixed integer stepper with no `TextField`; inactive options absent; option switch reset; above-stock disabled state without clamping; result contains base quantity 2,500; selected semantics and announced total.
- [x] **Step 2: Add integration failures** at both `billing_page.dart` call sites: `NeedsSheet.preselected` reaches the sheet and `selection.baseQuantity` is sent unchanged. Assert no caller-side parse remains.
- [x] **Step 3: Add compact-device coverage** using `pumpCompactLargeText`: 360 × 640, 200% text, 300 keyboard inset, wrapping chips, scroll-reachable Add button and no overflow.
- [x] **Step 4:** Run the quantity and billing-page tests. Expected: fail.
- [x] **Step 5:** Implement the controls, sheet and both call-site migrations. Delete the `validate` callback, old dropdown and `double` preview logic.
- [x] **Step 6:** Run `flutter test --concurrency=1 --no-pub test/features/billing`, `flutter analyze`, formatting check, and `rg -n "double\.tryParse|toStringAsFixed|\.round\(" lib/features/billing/presentation/quantity_sheet.dart lib/features/billing/presentation/quantity`. The grep must find no quantity/money calculation.
- [x] **Step 7:** Commit `feat(billing): build exact loose and pack quantity sheet`.

**Acceptance:** A pack cannot be fractional, one exact base quantity leaves the sheet, and the visible total equals the server result.

---

## Task 15A: Safe barcode-to-sale resolution

**Working directory:** `unknown/`

**Files:**
- Modify: `lib/features/billing/application/billing_workspace_controller.dart`
- Modify: `lib/features/billing/application/billing_workspace_state.dart`
- Modify: `lib/features/billing/presentation/billing_page.dart`
- Test: `test/features/billing/application/billing_workspace_controller_test.dart`
- Test: `test/features/billing/presentation/scanning_workspace_test.dart`

**Consumes:** Phase B `resolveBarcode` and `decideSale`; Task 14B.  
**Produces:** Safe scan resolution without inference from stale pack identifiers.

```dart
final class ScanResolutionSuggestion extends ScanResolution {
  const ScanResolutionSuggestion(this.suggestion, this.session);
  final CatalogSuggestion suggestion;
  final ScanSession session;
}

final class ScanResolutionNeedsQuantity extends ScanResolution {
  const ScanResolutionNeedsQuantity(this.product, this.preselected, this.session);
  final Product product;
  final SellingOption preselected;
  final ScanSession session;
}

final class ScanResolutionSuccess extends ScanResolution {
  const ScanResolutionSuccess({
    required this.product,
    required this.option,
    required this.baseQuantity,
    required this.bill,
  });
  final Product product;
  final SellingOption option;
  final int baseQuantity;
  final Bill bill;
}
```

Resolution algorithm inside `acceptDetection`:

1. Capture the existing `ScanSession`, active bill/version, store operation and generation before awaiting.
2. Call `ProductRepository.resolveBarcode(rawBarcode)`.
3. Re-run the existing store, bill and generation stale checks after lookup and after mutation.
4. `UnknownBarcodeResolution` → `ScanResolutionNotFound`; no mutation.
5. `CatalogSuggestionResolution` → `ScanResolutionSuggestion`; no mutation.
6. `StoreAssignmentResolution` → `decideSale(product, scannedOptionId: sellingOptionId)`:
   - `DirectAdd` → add its exact option/base quantity;
   - `NeedsSheet` → return its exact preselected option;
   - `NoActiveOption` → reject with `This product has no active selling option`;
   - `InvalidScannedOption` → reject with `That pack barcode is no longer valid. Review the product before selling.` and add nothing.
7. The direct-add idempotency payload identity includes bill ID, product ID, option ID and base quantity. Network-uncertain retry reuses the key; terminal validation or version conflict releases it.
8. Success feedback occurs only after the server returns the updated bill. A bill/store switch during the request discards the visual result and never writes it into the new workspace.

- [x] **Step 1: Write failing controller tests** for fixed pack → exactly one add with its pack quantity; generic measured → quantity resolution; generic one-item fixed → direct add one; suggestion → no add; unknown → no add; no active option → reject; stale/missing/measured scanned option ID → `InvalidScannedOption`, no add and no quantity sheet; network-uncertain retry reuses key; bill switch during lookup/add discards the result.
- [x] **Step 2: Write failing page tests** proving `NeedsSheet.preselected` reaches Task 14B and success haptic/audio/highlight occurs only after a confirmed result.
- [x] **Step 3:** Run the focused controller and scanning tests. Expected: fail.
- [x] **Step 4:** Implement the state, controller and page branches. Preserve existing camera pause reasons and duplicate-detection acknowledgement behavior.
- [x] **Step 5:** Run all billing tests, analysis and formatting. Confirm `rg -n "findByBarcode" lib/features/billing` returns nothing.
- [x] **Step 6:** Commit `feat(billing): resolve product and pack scans safely`.

**Acceptance:** One valid pack scan adds one pack; an invalid pack assignment never guesses another sale path.

---

## Task 15B: Suggestion and scan-confirmation UI

**Working directory:** `unknown/`

**Files:**
- Modify: `lib/features/billing/presentation/workspace/unknown_barcode_sheet.dart`
- Modify: `lib/features/billing/presentation/workspace/billing_scanner_panel.dart`
- Modify: `lib/features/billing/presentation/billing_page.dart`
- Test: `test/features/billing/presentation/scanning_workspace_test.dart`
- Test: `test/features/billing/presentation/billing_permissions_test.dart`

**Consumes:** Task 15A; Phase C/D `ProductFormPage(initialBarcode:, suggestion:)`.  
**Produces:** Honest suggestion handling and concise confirmed-add feedback.

```dart
const UnknownBarcodeSheet({
  required this.barcode,
  required this.hasCatalogWrite,
  this.suggestion,
  // existing callbacks unchanged
});

final CatalogSuggestion? suggestion;
```

Behavior:

- Suggestion title is `Not in this shop yet`; show suggested name, source, confidence and optional verified date. Clearly label it as a suggestion, not store data.
- Never display suggested price, stock or pack claims.
- With `catalog.write`, `Add <name>` opens `ProductFormPage(initialBarcode: barcode, suggestion: suggestion)`. Saving returns the created product to the normal `decideSale` flow for the captured bill session.
- Without `catalog.write`, show the suggested name plus the existing ask-owner action; do not show Create or Assign.
- Confirmed pack feedback shows `<option label> added · <line total>` and `Uses <base quantity> from stock`. Single-item feedback may omit the stock note.
- Feedback uses text, icon and semantics, not color alone. It is cleared when the active bill changes.

- [x] **Step 1: Write failing widget tests** for suggestion copy/provenance, catalogue-write gating, prefilled creation, no mutation before save, normal sale decision after save, confirmed pack feedback and clearing on bill switch.
- [x] **Step 2:** Add 200% text coverage for the suggestion sheet and confirmation region.
- [x] **Step 3:** Run scanning and permission tests. Expected: fail.
- [x] **Step 4:** Implement the sheet, page wiring and feedback display.
- [x] **Step 5:** Run all billing tests, analysis and formatting.
- [x] **Step 6:** Commit `feat(billing): present catalogue suggestions and pack scan feedback`.

**Acceptance:** A suggestion cannot become a bill line until an authorized user creates a store product and explicitly completes its sale flow.

---

## Task 16A: Atomic bill-line option replacement contract

**Working directory:** `backend/`

**Why this task exists:** The previous plan used remove-then-add. A network failure between those calls can lose the original line or leave both lines. The existing line PATCH already owns versioning and idempotency, so extend it instead of composing two mutations in Flutter.

**Files:**
- Modify: `src/billing/schemas.py`
- Modify: `src/billing/service.py`
- Modify: `README.md`
- Test: `tests/test_billing.py`
- Test: `tests/test_idempotency_concurrency.py`

**Request contract:**

```python
class UpdateBillLineRequest(BaseModel):
    base_quantity: int = Field(ge=0)
    selling_option_id: uuid.UUID | None = None
```

`PATCH /api/v1/bills/{bill_id}/lines/{line_id}` rules:

- Omitted `selling_option_id` preserves current quantity-only behavior.
- `base_quantity == 0` deletes the line; reject a simultaneous `selling_option_id` as `422 invalid_bill_line_update` rather than ignoring it.
- A supplied option must be active, belong to the same store and belong to the line’s existing `product_id`. Cross-product replacement returns `422 invalid_selling_option`.
- Validate fixed-pack divisibility against the target option.
- In the existing bill row lock and idempotent transaction, update option ID, label, kind, conversion, unit price, priced quantity, base quantity and recalculated line total. Product name/base-unit snapshots remain unchanged because replacement is same-product only.
- If another line already uses the target option, merge the requested replacement quantity into that target line and delete the source line inside the same transaction. Do not leave duplicate semantic lines.
- Recalculate bill total, increment bill version once, complete the idempotency record and commit once.
- Network-uncertain retry with the same key and identical body returns the same response. Reusing the key with another option or quantity returns the existing idempotency conflict.
- A target option retired before lock/validation returns `409 selling_option_inactive`; no part of the line changes.

- [x] **Step 1: Write failing API tests** for successful loose→sack replacement; replacement into an option already present merges atomically; same-option quantity update unchanged; cross-product rejection; retired target rejection; invalid fixed multiple; delete-with-option rejection; stale `If-Match`; and response snapshots/total/version.
- [x] **Step 2: Write failing idempotency tests** for identical retry and changed-payload conflict. Assert injected validation failure leaves the original line and total unchanged.
- [x] **Step 3:** Run `./scripts/run_tests.sh tests/test_billing.py tests/test_idempotency_concurrency.py`. Expected: fail.
- [x] **Step 4:** Implement the schema and service changes inside the existing transaction.
- [x] **Step 5:** Re-run the focused tests, then full `./scripts/run_tests.sh`.
- [x] **Step 6:** Document the optional field and errors in `backend/README.md`.
- [x] **Step 7:** Commit `feat(billing): replace bill line option atomically`.

**Acceptance:** Every failed replacement leaves the original line unchanged; every successful replacement produces exactly one line with the intended option.

---

## Task 16B: Snapshot-driven cart and line editing

**Working directory:** `unknown/`

**Files:**
- Create: `lib/features/billing/domain/line_presentation.dart`
- Create: `test/features/billing/domain/line_presentation_test.dart`
- Modify: `lib/features/billing/data/remote_billing_repository.dart`
- Modify: `lib/features/billing/data/billing_repository.dart`
- Modify: all billing repository fakes under `test/`
- Modify: `lib/features/billing/presentation/workspace/bill_cart.dart`
- Modify: `lib/features/billing/presentation/billing_page.dart`
- Test: `test/features/billing/data/billing_repository_test.dart`
- Test: `test/features/billing/presentation/billing_page_test.dart`

**Consumes:** Task 14B, Task 16A, Phase B required `BillLine.sellingOptionKind` and `productBaseUnit` snapshots.  
**Produces:** Correct per-kind cart controls and one retry-safe line update.

```dart
final class LinePresentation {
  const LinePresentation({
    required this.title,
    required this.detail,
    required this.quantityLabel,
    required this.usesStepper,
  });
  final String title;
  final String detail;
  final String quantityLabel;
  final bool usesStepper;
}

LinePresentation presentLine(BillLine line);
```

Repository extension:

```dart
Future<Bill> updateLineQuantity({
  required String billId,
  required String lineId,
  required int baseQuantity,
  String? sellingOptionId,
  required int billVersion,
  required String idempotencyKey,
});
```

Behavior:

- `presentLine` reads only bill-line snapshots. Examples: `2.5 kg at ₹60/kg`; `1 sack · uses 25 kg from stock`; `2 × ₹10`.
- Measured line: no +/- buttons; tapping its quantity opens Task 14B with current option and base quantity.
- Fixed pack: +/- changes exactly one pack. Fixed one-item retains integer count controls.
- Same-option edit sends one PATCH without `selling_option_id`. Option change sends one PATCH with the target ID and target base quantity. Never remove then add.
- Retired current option may be displayed from its snapshot. Editing fetches the live product and requires an active target option; it never silently reinterprets the old number.
- `SellingOptionInactiveException` or version conflict refreshes the bill/product and preserves the draft. Network uncertainty retains the same payload key.
- Existing cart keys remain stable for regression tests and accessibility focus.

- [x] **Step 1: Write failing pure tests** for measured gram, measured millilitre, one/two sacks, fixed single items and renamed live option not affecting snapshot output.
- [x] **Step 2: Write failing repository tests** for PATCH without and with `selling_option_id`, response mapping and idempotency key retention on uncertainty.
- [x] **Step 3: Write failing widget/controller tests** for measured no-stepper, fixed one-pack step, same-option edit, atomic option replacement, inactive target recovery, other draft unchanged and 200% text layout.
- [x] **Step 4:** Run focused tests. Expected: fail.
- [x] **Step 5:** Implement presentation, repository mapping and cart/page wiring.
- [x] **Step 6:** Run all billing tests, analysis and formatting. Confirm `rg -n "remove.*add|deleteLine.*addLine" lib/features/billing` finds no option-replacement sequence.
- [x] **Step 7:** Commit `feat(billing): render and edit bill lines by sale kind`.

**Acceptance:** A line’s meaning comes from its snapshot, and option change is one atomic mutation.

---

## Task 16C: Product-level checkout shortage recovery

**Working directory:** `unknown/`

**Files:**
- Modify: `lib/core/errors/app_exception.dart`
- Modify: `lib/core/network/api_client.dart`
- Modify: `lib/features/billing/data/billing_repository.dart` (Drift/test adapter)
- Modify: `lib/features/billing/application/checkout_state.dart`
- Modify: `lib/features/billing/application/checkout_controller.dart`
- Modify: `lib/features/billing/application/billing_workspace_state.dart`
- Modify: `lib/features/billing/application/billing_workspace_controller.dart`
- Modify: `lib/features/billing/presentation/checkout/checkout_sheet.dart`
- Modify: `lib/features/billing/presentation/workspace/bill_cart.dart`
- Modify: `lib/features/billing/presentation/billing_page.dart`
- Test: `test/core/network/api_client_test.dart`
- Test: `test/features/billing/application/checkout_controller_test.dart`
- Test: `test/features/billing/presentation/checkout_flow_test.dart`

**Consumes:** Backend `insufficient_stock.details = {product_id, available, required}`.  
**Produces:** Typed shortage context that returns the cashier to the intact draft.

```dart
final class StockShortage {
  const StockShortage({
    required this.productId,
    required this.availableBaseQuantity,
    required this.requiredBaseQuantity,
  });
  final String productId;
  final int availableBaseQuantity;
  final int requiredBaseQuantity;
}

final class InsufficientStockException extends AppException {
  const InsufficientStockException(
    super.message, {
    required this.shortage,
    super.code = 'insufficient_stock',
    super.details,
  });
  final StockShortage shortage;
}
```

Recovery rules:

- Validate all three detail fields while mapping the API error. Missing/malformed details become a safe generic conflict plus a logged diagnostic; do not invent zero quantities.
- The Drift/test checkout implementation throws the same typed exception from its known product row and aggregate required quantity.
- On shortage, checkout enters a terminal `stockShortage` result carrying the captured bill ID and `StockShortage`. It does not clear or mutate the draft and does not discard the retained checkout idempotency key until the payload changes.
- The checkout sheet closes to the billing workspace. The workspace applies the shortage only if that bill is still active and present; otherwise it stores no marker in the newly active bill.
- Backend shortage is aggregated per product. If several lines share `productId`, highlight all of them, place one message before the first matching line — `These items need 30 kg; only 25 kg is available` — and focus the first editable matching quantity control. Do not claim one line alone caused it.
- Editing/removing any matching line or refreshing the bill clears the marker, because required quantity may have changed. Switching active bill also clears it.
- Other drafts, neighboring lines and payment inputs remain unchanged.

- [x] **Step 1: Write failing API/adapter tests** for typed mapping and malformed-details fallback; Drift produces product ID, available and aggregate required values.
- [x] **Step 2: Write failing controller tests** proving shortage retains the draft and bill ID, other terminal failures keep their prior behavior, and a payload-changing retry receives a new key.
- [x] **Step 3: Write failing flow tests** for sheet close, one matching line, two lines of the same product, another open draft unchanged, focus placement, marker clearing on edit/remove/refresh/switch and 200% text semantics.
- [x] **Step 4:** Run focused tests. Expected: fail.
- [x] **Step 5:** Implement typed error mapping, checkout result and workspace/cart recovery.
- [x] **Step 6:** Run `flutter test --concurrency=1 --no-pub`, `flutter analyze` and formatting check.
- [x] **Step 7:** Commit `feat(billing): recover draft after aggregate stock shortage`.

**Acceptance:** A shortage returns to the exact draft, identifies every contributing line for the product, and never mutates another open bill.

---

## Phase Exit Gate

- [x] Backend full verification is green after Task 16A.
- [x] `flutter test --concurrency=1 --no-pub` is green.
- [x] `flutter analyze` is clean.
- [x] `dart format --output=none --set-exit-if-changed lib test` is clean.
- [x] `rg -n "findByBarcode" lib/features/billing` returns no legacy billing lookup.
- [x] `rg -n "double\.tryParse|toStringAsFixed|\.round\(" lib/features/billing/presentation/quantity_sheet.dart lib/features/billing/presentation/quantity lib/features/billing/domain/quantity_preview.dart` finds no quantity/money calculation.
- [ ] Device verification covers pack scan, generic measured scan, manual selection, atomic option change, two open bills competing for stock, checkout shortage recovery, uncertain retry, 360 × 640, 200% text and keyboard open.
- [x] Run `graphify update .` from the repository root after code changes.
- [ ] Only after all gates pass, proceed to Task 17 in the parent plan.
