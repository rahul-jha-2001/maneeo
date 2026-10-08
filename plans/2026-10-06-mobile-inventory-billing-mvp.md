# Mobile Inventory and Billing MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a persistent Flutter mobile app in which a shopkeeper can enter inventory, scan or search products into multiple draft bills, sell whole or loose quantities, and complete a bill that deducts stock.

**Architecture:** Use feature-first Flutter modules whose controllers depend on repository contracts. Drift/SQLite supplies the initial local persistence implementation, while Riverpod wires repositories and state so a later API repository can replace or augment local storage without rewriting screens.

**Tech Stack:** Stable Flutter and Dart, Android/iOS, Material 3, Riverpod, Drift/SQLite, `mobile_scanner`, `image_picker`, `path_provider`, `uuid`, Flutter test.

**Spec:** `docs/superpowers/specs/2026-10-06-retail-inventory-billing-design.md`

## Global Constraints

- Target Android and iOS only.
- Keep backend, cloud sync, authentication, UPI, AI matching, WhatsApp, printing, and reporting out of the MVP.
- Store money as integer paise and stock in integer base units.
- Products may have no barcode; internal IDs must be stable and synchronization-safe.
- Completing a bill must validate and deduct stock atomically; drafts never reserve stock.
- Product and selling-option snapshots on bill lines must survive later catalog edits.
- Use repository contracts between UI/controller code and Drift.

## Review Focus

- A camera can emit the same barcode repeatedly; one physical scan must add at most one intended item.
- Loose quantities at zero, below zero, or not aligned to the chosen unit must be rejected without changing the bill.
- Completing two drafts that collectively exceed stock must let only the first valid transaction succeed.
- Editing a product after a bill is completed must not alter the historical bill line.
- Restarting the app must preserve products, stock transactions, and all draft bills.

---

## File Map

```text
lib/
  main.dart                              # Flutter entry point
  app.dart                               # Material app and top-level navigation
  core/
    database/app_database.dart           # Drift schema and transactional queries
    database/app_database.g.dart         # Generated Drift implementation
    errors/app_exception.dart            # Recoverable domain/repository failures
    models/money.dart                     # Exact paise arithmetic and display
    models/quantity.dart                  # Decimal input, base units, and proportional pricing
    storage/product_image_store.dart      # Durable local copies of selected product images
    providers/repository_providers.dart   # Riverpod dependency wiring
  features/
    inventory/
      domain/product.dart                 # Product and selling-option snapshots
      data/product_repository.dart        # Inventory contract and Drift implementation
      application/inventory_controller.dart
      presentation/inventory_page.dart
      presentation/product_form_page.dart
      presentation/stock_entry_sheet.dart
    scanner/
      application/scan_gate.dart          # Duplicate-event gate independent of camera SDK
      presentation/barcode_scanner_view.dart
    billing/
      domain/bill.dart                    # Draft/completed bill models
      data/billing_repository.dart        # Billing contract and Drift implementation
      application/billing_controller.dart
      presentation/billing_page.dart
      presentation/draft_bill_switcher.dart
      presentation/quantity_sheet.dart
test/
  core/models/money_test.dart
  core/models/quantity_test.dart
  features/inventory/data/product_repository_test.dart
  features/scanner/application/scan_gate_test.dart
  features/billing/data/billing_repository_test.dart
  features/inventory/presentation/inventory_page_test.dart
  features/billing/presentation/billing_page_test.dart
```

### Task 1: Scaffold the mobile project and app shell

**Files:**
- Create: `pubspec.yaml`, `analysis_options.yaml`, `android/**`, `ios/**`
- Create: `lib/main.dart`, `lib/app.dart`
- Replace: `test/widget_test.dart`

**Interfaces:**
- Produces: `UnknownApp extends ConsumerWidget`; home navigation to named Inventory and Billing empty states that later tasks replace.

- [ ] **Step 1: Verify the toolchain or install Flutter first**

Run:

```bash
flutter --version
flutter doctor -v
```

Expected: stable Flutter is available and at least one physical Android or iOS deployment path is listed. If `flutter` is missing, clone the stable SDK to `/home/rahul/some-shit/.tooling/flutter`, add its `bin` directory to the task shell's `PATH`, run `flutter precache`, and rerun `flutter doctor -v`. Keep `.tooling/` outside the app repository and do not commit it.

- [ ] **Step 2: Scaffold in the existing repository and add dependencies**

Run:

```bash
flutter create --project-name unknown --platforms android,ios .
flutter pub add flutter_riverpod drift drift_flutter mobile_scanner image_picker path_provider uuid intl
flutter pub add --dev drift_dev build_runner
```

Expected: Flutter preserves `docs/`, creates Android/iOS projects, and resolves dependencies.

- [ ] **Step 3: Write a failing shell widget test**

Replace the counter test with a test that pumps `UnknownApp` and expects the labels `Inventory` and `Billing` and two tappable destinations.

- [ ] **Step 4: Run the test and observe the intended failure**

Run: `flutter test test/widget_test.dart`

Expected: FAIL because `UnknownApp` and the home destinations do not exist.

- [ ] **Step 5: Implement the minimal shell**

Create a `ProviderScope` in `main.dart`. Implement `UnknownApp` with Material 3 and a home `Scaffold` that uses a `NavigationBar` to switch between temporary Inventory and Billing bodies. Do not add a routing dependency.

- [ ] **Step 6: Verify and commit**

Run:

```bash
dart format lib test
flutter analyze
flutter test test/widget_test.dart
git add pubspec.yaml pubspec.lock analysis_options.yaml android ios lib test
git commit -m "feat: scaffold Flutter mobile app"
```

Expected: analysis and tests pass.

### Task 2: Add exact money and quantity domain primitives

**Files:**
- Create: `lib/core/models/money.dart`
- Create: `lib/core/models/quantity.dart`
- Test: `test/core/models/money_test.dart`
- Test: `test/core/models/quantity_test.dart`

**Interfaces:**
- Produces: `Money.fromPaise(int)`, `Money.operator +`, `Money.multiply(int)`, `Money.format()`.
- Produces: `BaseUnit { piece, gram, millilitre }`, `SaleUnit`, `parseBaseQuantity({required String input, required int baseUnitsPerInputUnit})`, and `priceForBaseQuantity({required int baseQuantity, required int pricePaise, required int pricedBaseQuantity})`.

- [ ] **Step 1: Write failing primitive tests**

Cover ₹ formatting from paise, addition, multiplication, conversion of `5` kilograms to 5,000 grams, conversion of `0.5` kilograms to 500 grams without binary floating point, conversion of one 20-piece packet to 20 pieces, proportional pricing with half-up paise rounding, and rejection of blank/zero/negative input, excess decimal precision, and non-positive conversion factors.

- [ ] **Step 2: Verify the tests fail**

Run: `flutter test test/core/models`

Expected: FAIL because the domain types do not exist.

- [ ] **Step 3: Implement immutable value types**

`Money` must expose only its integer `paise`, return new values for arithmetic, and format with `NumberFormat.currency(locale: 'en_IN', symbol: '₹')`. Parse quantity strings by splitting whole and fractional digits and scaling with integers; never parse business quantities through `double`. Calculate proportional price with integer arithmetic and documented half-up paise rounding. Throw `ArgumentError` before arithmetic when inputs are invalid or cannot be represented in base units.

- [ ] **Step 4: Verify and commit**

Run:

```bash
dart format lib/core/models test/core/models
flutter analyze
flutter test test/core/models
git add lib/core/models test/core/models
git commit -m "feat: add exact money and quantity models"
```

Expected: all primitive tests pass.

### Task 3: Create the local schema and inventory repository

**Files:**
- Create: `lib/core/database/app_database.dart`
- Generate: `lib/core/database/app_database.g.dart`
- Create: `lib/core/errors/app_exception.dart`
- Create: `lib/features/inventory/domain/product.dart`
- Create: `lib/features/inventory/data/product_repository.dart`
- Test: `test/features/inventory/data/product_repository_test.dart`

**Interfaces:**
- Produces: `Product`, `SellingOption`, and `StockTransaction` immutable domain records.
- Produces: `abstract interface class ProductRepository` with `watchProducts({String query = ''})`, `findByBarcode(String)`, `getById(String)`, `createProduct(ProductDraft)`, `updateProduct(Product)`, and `adjustStock(StockAdjustment)`.
- Produces: `DriftProductRepository(AppDatabase)`.

- [ ] **Step 1: Write failing repository tests against an in-memory database**

Test creation with and without a barcode, case-insensitive name search, unique non-empty barcodes, barcode lookup, selling-option persistence, positive stock addition, signed correction, stock history, and persistence after repository reconstruction. Assert that blank names, negative prices, duplicate barcodes, and stock below zero fail with typed `ValidationException` or `InsufficientStockException`.

- [ ] **Step 2: Run the repository test and verify failure**

Run: `flutter test test/features/inventory/data/product_repository_test.dart`

Expected: FAIL because the schema and repository are absent.

- [ ] **Step 3: Define Drift tables and domain mappings**

Create tables for `products`, `selling_options`, and `stock_transactions`. Store timestamps as UTC, booleans explicitly, monetary values as integer paise, and quantities/conversion factors as integers. Add a unique nullable barcode index and foreign keys with deliberate cascade behavior for selling options while retaining transaction history.

- [ ] **Step 4: Generate Drift code and implement repository transactions**

Run: `dart run build_runner build --delete-conflicting-outputs`

Implement product writes and their selling-option replacements inside transactions. Create the initial stock transaction in the same transaction as a product with opening stock. Never directly change current stock without also appending a stock transaction.

- [ ] **Step 5: Verify and commit**

Run:

```bash
dart format lib test/features/inventory/data
flutter analyze
flutter test test/features/inventory/data/product_repository_test.dart
git add lib/core lib/features/inventory/domain lib/features/inventory/data test/features/inventory/data
git commit -m "feat: persist products and stock transactions"
```

Expected: inventory repository tests pass.

### Task 4: Build inventory browsing and product entry

**Files:**
- Create: `lib/core/providers/repository_providers.dart`
- Create: `lib/features/inventory/application/inventory_controller.dart`
- Create: `lib/features/inventory/presentation/inventory_page.dart`
- Create: `lib/features/inventory/presentation/product_form_page.dart`
- Create: `lib/features/inventory/presentation/stock_entry_sheet.dart`
- Create: `lib/core/storage/product_image_store.dart`
- Modify: `lib/app.dart`
- Test: `test/features/inventory/presentation/inventory_page_test.dart`

**Interfaces:**
- Consumes: `ProductRepository`, `ProductDraft`, `StockAdjustment`, `BaseUnit`, `SellingOption`.
- Produces: inventory search state, product creation/editing actions, and stock-entry UI.

- [ ] **Step 1: Write failing inventory widget tests**

With a fake repository, test empty state, search filtering, whole-item creation, loose rice configuration in grams/kilograms, a no-barcode product with a selected photo, an existing-product stock addition, blank-name validation, negative price rejection, and retained form values after repository failure. Test the image store separately with a temporary directory to prove that a selected temporary image is copied to a stable app-owned path.

- [ ] **Step 2: Verify the tests fail**

Run: `flutter test test/features/inventory/presentation/inventory_page_test.dart`

Expected: FAIL because inventory presentation code is absent.

- [ ] **Step 3: Implement providers and controller**

Expose the database and `ProductRepository` through Riverpod. Keep form parsing and mutations in the controller, return typed failures to the UI, and invalidate only affected product streams.

- [ ] **Step 4: Implement inventory UI**

Build a searchable product list with thumbnail, stock, formatted price, and low-stock indication. Build a form that selects base unit, defines one or more selling options with integer conversion factors and prices, picks or captures an optional product photo, and records opening stock. Copy selected images into an app-owned product-image directory through `ProductImageStore` before saving the durable path. Build an add/correct-stock sheet that requires a reason for negative corrections.

- [ ] **Step 5: Verify and commit**

Run:

```bash
dart format lib test/features/inventory/presentation
flutter analyze
flutter test test/features/inventory/presentation/inventory_page_test.dart
git add lib test/features/inventory/presentation
git commit -m "feat: add inventory entry and browsing"
```

Expected: inventory widget tests pass.

### Task 5: Add reusable scanning with duplicate protection

**Files:**
- Create: `lib/features/scanner/application/scan_gate.dart`
- Create: `lib/features/scanner/presentation/barcode_scanner_view.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`
- Modify: `ios/Runner/Info.plist`
- Test: `test/features/scanner/application/scan_gate_test.dart`

**Interfaces:**
- Produces: `ScanGate.accept(String value, DateTime detectedAt) -> bool`, `ScanGate.reset()`.
- Produces: `BarcodeScannerView({required ValueChanged<String> onDetected, bool compact = false})`.

- [ ] **Step 1: Write failing scan-gate tests**

Test first acceptance, repeated same-value rejection inside the debounce window, acceptance after the window, different-value acceptance, blank-value rejection, and explicit reset.

- [ ] **Step 2: Verify failure**

Run: `flutter test test/features/scanner/application/scan_gate_test.dart`

Expected: FAIL because `ScanGate` does not exist.

- [ ] **Step 3: Implement the SDK-independent gate and scanner widget**

Keep timing logic in `ScanGate` so it is deterministic in tests. Configure `MobileScanner` for supported retail one-dimensional formats plus QR. Pause or gate callbacks while a result is being handled. Render clear permission-denied, permission-request, and settings guidance states.

- [ ] **Step 4: Add platform camera descriptions**

Declare camera access in Android manifest and add a plain-language `NSCameraUsageDescription` on iOS explaining that the camera scans product barcodes for inventory and billing.

- [ ] **Step 5: Verify and commit**

Run:

```bash
dart format lib/features/scanner test/features/scanner
flutter analyze
flutter test test/features/scanner
git add lib/features/scanner test/features/scanner android/app/src/main/AndroidManifest.xml ios/Runner/Info.plist
git commit -m "feat: add reusable barcode scanner"
```

Expected: scan-gate tests pass and both platforms declare camera access.

### Task 6: Connect scanning to inventory intake

**Files:**
- Modify: `lib/features/inventory/presentation/inventory_page.dart`
- Modify: `lib/features/inventory/presentation/product_form_page.dart`
- Test: `test/features/inventory/presentation/inventory_page_test.dart`

**Interfaces:**
- Consumes: `BarcodeScannerView`, `ProductRepository.findByBarcode`.
- Produces: existing-barcode add-stock flow and unknown-barcode prefilled-product flow.

- [ ] **Step 1: Add failing scan-routing widget tests**

Inject barcode events without a real camera. Assert an existing barcode opens stock entry, an unknown barcode opens product creation with the barcode filled, and a repeated detection does not open a second sheet.

- [ ] **Step 2: Run and observe failure**

Run: `flutter test test/features/inventory/presentation/inventory_page_test.dart`

Expected: FAIL on the new scanning expectations.

- [ ] **Step 3: Implement scan routing and recovery**

Add a scan action to Inventory. Resolve the barcode through the repository, close or pause the scanner before navigation, and resume only after the add/create flow returns. Preserve typed error messages and a retry action.

- [ ] **Step 4: Verify and commit**

Run:

```bash
dart format lib/features/inventory test/features/inventory/presentation
flutter analyze
flutter test test/features/inventory/presentation/inventory_page_test.dart
git add lib/features/inventory test/features/inventory/presentation
git commit -m "feat: scan products into inventory"
```

Expected: all inventory tests pass.

### Task 7: Persist bills and complete sales atomically

**Files:**
- Modify: `lib/core/database/app_database.dart`
- Generate: `lib/core/database/app_database.g.dart`
- Create: `lib/features/billing/domain/bill.dart`
- Create: `lib/features/billing/data/billing_repository.dart`
- Test: `test/features/billing/data/billing_repository_test.dart`

**Interfaces:**
- Produces: `Bill`, `BillLine`, `BillStatus { draft, completed, cancelled }`.
- Produces: `abstract interface class BillingRepository` with `watchDrafts()`, `createDraft()`, `addLine(AddBillLine)`, `removeLine(String)`, `completeBill(String)`, and `cancelDraft(String)`.
- Produces: `DriftBillingRepository(AppDatabase)`.

- [ ] **Step 1: Write failing billing repository tests**

Test creation of multiple drafts, whole-item and loose lines, merging compatible repeated lines, independent drafts, exact totals, persistence after repository reconstruction, completed-line snapshots, insufficient-stock rejection, atomic deduction, second-draft race behavior, cancellation without deduction, and rejection of edits to completed bills.

- [ ] **Step 2: Verify failure**

Run: `flutter test test/features/billing/data/billing_repository_test.dart`

Expected: FAIL because bill persistence is absent.

- [ ] **Step 3: Add bill tables and repository implementation**

Create `bills` and `bill_lines` tables. Store product name, selling-option label, conversion factor, unit price, and computed base quantity on each line as immutable snapshots. Complete a bill in one Drift transaction: reload stock, validate every line, append sale stock transactions, decrement products, then mark the bill completed. Roll back the entire transaction on any invalid line.

- [ ] **Step 4: Generate, verify, and commit**

Run:

```bash
dart run build_runner build --delete-conflicting-outputs
dart format lib test/features/billing/data
flutter analyze
flutter test test/features/billing/data/billing_repository_test.dart
git add lib/core/database lib/features/billing test/features/billing/data
git commit -m "feat: persist draft bills and atomic sales"
```

Expected: all billing repository tests pass, including competing-draft stock validation.

### Task 8: Build the billing screen and multi-bill workflow

**Files:**
- Modify: `lib/core/providers/repository_providers.dart`
- Create: `lib/features/billing/application/billing_controller.dart`
- Create: `lib/features/billing/presentation/billing_page.dart`
- Create: `lib/features/billing/presentation/draft_bill_switcher.dart`
- Create: `lib/features/billing/presentation/quantity_sheet.dart`
- Modify: `lib/app.dart`
- Test: `test/features/billing/presentation/billing_page_test.dart`

**Interfaces:**
- Consumes: `BillingRepository`, `ProductRepository`, `BarcodeScannerView`, and quantity conversion primitives.
- Produces: complete billing UI with active-draft selection.

- [ ] **Step 1: Write failing billing widget tests**

With fake repositories and injected scans, test no-draft onboarding, draft creation/switching, whole-product scan, loose-quantity prompt, invalid quantity errors, barcode-not-found recovery, name search for no-barcode products, duplicate scan suppression, removal, exact running total, insufficient-stock completion feedback, successful completion, and unchanged neighboring drafts.

- [ ] **Step 2: Verify failure**

Run: `flutter test test/features/billing/presentation/billing_page_test.dart`

Expected: FAIL because billing presentation code is absent.

- [ ] **Step 3: Implement controller behavior**

Track the selected draft ID separately from repository streams. Resolve scans to products, add a single-option whole product directly, and request a selling-option/quantity selection for multi-option or loose products. Do not perform arithmetic in widgets.

- [ ] **Step 4: Implement the billing UI**

Place a compact scanner region at the top, draft switcher near the title, and bill lines plus total beneath it. Provide search, remove-line, complete, and cancel actions. Keep scanner callbacks paused while dialogs/sheets are open. On successful completion, show confirmation and select or create the next draft.

- [ ] **Step 5: Verify and commit**

Run:

```bash
dart format lib test/features/billing/presentation
flutter analyze
flutter test test/features/billing/presentation/billing_page_test.dart
git add lib test/features/billing/presentation
git commit -m "feat: add barcode billing and draft switching"
```

Expected: billing widget tests pass.

### Task 9: Run full verification and test on the physical phone

**Files:**
- Modify only files required by defects found during verification.
- Create: `docs/testing/mobile-smoke-test.md`

**Interfaces:**
- Consumes: the complete MVP.
- Produces: a reproducible device smoke-test record.

- [ ] **Step 1: Run automated quality gates**

Run:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
git diff --check
```

Expected: every command exits zero.

- [ ] **Step 2: Deploy to the connected phone**

Run:

```bash
flutter devices
flutter run
```

Expected: choose the connected phone when prompted; the phone launches the debug build and requests camera permission once.

- [ ] **Step 3: Execute the physical smoke test**

Record device/OS and results for: permission grant/denial recovery, packaged-product scanning, repeated-scan suppression, manual no-barcode entry, loose rice sale, packet/piece sale, two simultaneous drafts, completed stock deduction, app restart persistence, and insufficient-stock rejection.

- [ ] **Step 4: Fix only observed MVP defects and rerun affected tests**

For each defect, first add a failing automated regression test when the behavior is reproducible outside the camera hardware. Apply the minimal fix, rerun the focused test, then rerun the full quality gates.

- [ ] **Step 5: Commit verification evidence**

Run:

```bash
git add docs/testing lib test
git commit -m "test: verify inventory and billing MVP on device"
```

Expected: the smoke-test document records every required scenario and the working tree is clean.
