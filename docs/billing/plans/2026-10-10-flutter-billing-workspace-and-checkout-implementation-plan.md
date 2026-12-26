# Flutter Billing Workspace and Checkout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the legacy Flutter Billing screen with the approved multi-bill scanning workspace and Cash/UPI/Credit checkout flow backed by the verified atomic checkout APIs.

**Architecture:** Keep the existing feature-first Flutter/Riverpod structure, but separate domain/API mapping, workspace orchestration, scan-session safety, checkout orchestration, and presentation. The backend remains authoritative; Drift mirrors the contract for tests and cache-shaped development behavior but never becomes an offline fallback.

**Tech Stack:** Flutter, Dart 3.13, Material 3, Riverpod 3 without generators, `http`, Drift, `mobile_scanner`, `uuid`, `intl`, `qr_flutter: ^4.1.0`, Firebase Auth.

**Spec:** `docs/billing/specs/2026-10-10-flutter-billing-workspace-and-checkout-implementation-spec.md`

## Global Constraints

- Work in the `unknown` Flutter repository from an isolated worktree created with `superpowers:using-git-worktrees`.
- Read the mobile specification, approved Billing design, both Billing research documents, and backend README before changing code.
- Do not modify authentication or store onboarding behavior.
- The backend is authoritative; do not implement offline mutation queues or silent Drift fallback.
- Money remains integer paise and quantity remains integer base units.
- Use only `POST /api/v1/bills/{bill_id}/checkout`; no mobile reference to `/complete` may remain.
- Preserve one idempotency key for one unchanged mutation payload across uncertain network retries.
- Never auto-retry a version-conflicted checkout.
- Scan success feedback occurs only after the backend confirms the bill mutation.
- Minimum touch target is 48 dp; primary checkout actions should be at least 56 dp.
- Phone-first Android behavior, safe areas, IME insets, TalkBack semantics, and font scale 1.3 are required.
- Production providers use remote repositories. Drift exists for contract tests and cache parity only.
- Do not log customer names, phone numbers, checkout bodies, or UPI references.

## Review Focus

- A bill switch during barcode lookup or add must never retarget the accepted scan; Task 4 tests both pre-submit cancellation and post-submit completion against the original bill.
- A timeout after checkout submission must reuse the same idempotency key and payload; Task 7 tests uncertain Cash, UPI, and Credit retries.
- A version conflict may change the payable total; Task 7 tests sheet closure, authoritative reload, and mandatory user review without automatic checkout retry.
- Whitespace, ten-digit Indian phone input, `+91` input, and a missing customer lookup must not corrupt Credit state; Tasks 1, 3, and 7 pin normalization and lookup behavior.
- Camera denial, keyboard-open Credit, and font scale 1.3 must leave search and primary actions reachable; Tasks 6 and 8 include widget and physical-device checks.

---

## File Map

### Domain and data

- Modify `store/app/lib/features/billing/domain/bill.dart` — expanded bill, customer, settlement, and request domain.
- Create `store/app/lib/features/billing/domain/checkout.dart` — sealed checkout requests and canonical identities.
- Create `store/app/lib/features/billing/domain/upi_payment.dart` — stable reference and encoded UPI payload.
- Create `store/app/lib/features/billing/domain/phone_number.dart` — Indian mobile input normalization.
- Modify `store/app/lib/features/billing/data/billing_repository.dart` — version-explicit draft and checkout contract plus Drift parity.
- Modify `store/app/lib/features/billing/data/remote_billing_repository.dart` — backend workspace/checkout API mapping.
- Create `store/app/lib/features/billing/data/customer_repository.dart` and `remote_customer_repository.dart` — exact customer lookup.
- Create `store/app/lib/features/billing/data/payment_profile_repository.dart` and `remote_payment_profile_repository.dart` — store UPI profile.
- Modify `store/app/lib/core/database/app_database.dart` and generated file — Drift schema version 3.
- Modify `store/app/lib/core/errors/app_exception.dart` and `store/app/lib/core/network/api_client.dart` — typed billing errors.

### Application

- Replace `store/app/lib/features/billing/application/billing_controller.dart` with focused coordination helpers or keep only quantity/domain operations.
- Create `store/app/lib/features/billing/application/billing_workspace_controller.dart` — drafts, active bill, switching, scan sessions, mutations.
- Create `store/app/lib/features/billing/application/billing_workspace_state.dart` — immutable workspace/scanner state.
- Create `store/app/lib/features/billing/application/checkout_controller.dart` and `checkout_state.dart` — checkout method, form, retry, and recovery state.
- Modify `store/app/lib/core/providers/repository_providers.dart` — repository and controller providers.

### Presentation

- Refactor `store/app/lib/features/billing/presentation/billing_page.dart` — focused surface composition only.
- Replace `store/app/lib/features/billing/presentation/draft_bill_switcher.dart` with recent chips plus all-bills access.
- Modify `store/app/lib/features/billing/presentation/quantity_sheet.dart` — bill identity, computed total, retained input.
- Create `store/app/lib/features/billing/presentation/workspace/` widgets for header, scanner panel, cart, bill chips, all bills, search, and unknown barcode recovery.
- Create `store/app/lib/features/billing/presentation/checkout/` widgets for selection, Cash, UPI, Credit, success, and UPI setup.
- Modify `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart` — controlled pause/resume and feedback callback.
- Modify `store/app/lib/app.dart` — focused Billing shell and permission-aware workspace navigation.
- Modify `store/app/pubspec.yaml` and lockfile — QR rendering dependency.

### Tests

- Modify existing Billing repository/page/scanner tests.
- Create focused domain, remote mapping, workspace-controller, checkout-controller, checkout-widget, accessibility, and database-migration tests named in the tasks below.

---

### Task 1: Define the Mobile Billing Domain and Typed Errors

**Files:**
- Modify: `store/app/lib/features/billing/domain/bill.dart`
- Create: `store/app/lib/features/billing/domain/checkout.dart`
- Create: `store/app/lib/features/billing/domain/phone_number.dart`
- Modify: `store/app/lib/core/errors/app_exception.dart`
- Test: `store/app/test/features/billing/domain/billing_domain_test.dart`

**Interfaces:**
- Consumes: Existing `Money`, `BillLine`, backend JSON field semantics from the specification.
- Produces: `BillPage`, `Customer`, `BillSettlement`, `SettlementMethod`, `SettlementStatus`, `CustomerInput`, sealed `CheckoutRequest`, and `normalizeIndianMobile`.

- [ ] **Step 1: Write domain tests that fail against the old model**

Cover:

```dart
test('normalizes ten Indian digits and +91 input to E.164', () {
  expect(normalizeIndianMobile('98765 43210'), '+919876543210');
  expect(normalizeIndianMobile('+91-98765-43210'), '+919876543210');
});

test('rejects short, long, alphabetic, and non-Indian phone input', () {
  for (final value in ['98765', '919876543210', 'abcdefghij', '+449876543210']) {
    expect(() => normalizeIndianMobile(value), throwsA(isA<ValidationException>()));
  }
});

test('checkout identity is semantic and stable', () {
  final a = CreditCheckoutRequest(
    customer: const CustomerInput(phoneNumber: '+919876543210', displayName: ' Ramesh '),
    creditDueDate: DateTime(2026, 10, 31),
    note: ' monthly account ',
  );
  final b = CreditCheckoutRequest(
    customer: const CustomerInput(phoneNumber: '9876543210', displayName: 'Ramesh'),
    creditDueDate: DateTime(2026, 10, 31),
    note: 'monthly account',
  );
  expect(a.canonicalIdentity, b.canonicalIdentity);
});
```

Also assert strict settlement method/status decoding and nullable settlement support for historical completed bills.

- [ ] **Step 2: Run the focused test and confirm failure**

Run:

```bash
flutter test test/features/billing/domain/billing_domain_test.dart
```

Expected: compilation failures for the new domain types and helper.

- [ ] **Step 3: Implement exact domain objects and normalization**

Implement immutable classes with value equality sufficient for tests, exact `toJson()` maps, trimmed strings, ISO `yyyy-MM-dd` Credit dates, and canonical JSON identities with sorted keys. Do not include an idempotency UUID inside request objects.

Add typed exceptions or code-preserving mappings for:

```dart
EmptyBillException
CashReceivedTooLowException
UpiNotConfiguredException
BillNotDraftException
CustomerPhoneConflictException
InvalidCreditDueDateException
```

Keep backend `code` and `details` on all mapped `AppException` instances.

- [ ] **Step 4: Run domain and existing money tests**

Run:

```bash
flutter test test/features/billing/domain/billing_domain_test.dart test/core/models/money_test.dart
```

Expected: all tests pass.

- [ ] **Step 5: Commit the domain contract**

```bash
git add lib/features/billing/domain lib/core/errors/app_exception.dart test/features/billing/domain
git commit -m "feat(billing): define checkout and settlement domain"
```

**Acceptance criteria:** Domain types cannot silently coerce unknown settlement values, customer input is normalized before requests, and semantically equivalent checkout inputs produce one retry identity.

---

### Task 2: Upgrade Drift Parity and Replace the Repository Contract

**Files:**
- Modify: `store/app/lib/core/database/app_database.dart`
- Regenerate: `store/app/lib/core/database/app_database.g.dart`
- Modify: `store/app/lib/features/billing/data/billing_repository.dart`
- Create: `store/app/lib/features/billing/data/customer_repository.dart`
- Create: `store/app/lib/features/billing/data/payment_profile_repository.dart`
- Modify: `store/app/test/features/billing/data/billing_repository_test.dart`
- Create: `store/app/test/core/database/billing_schema_migration_test.dart`

**Interfaces:**
- Consumes: Task 1 domain objects.
- Produces: Schema version 3 and the exact `BillingRepository` interface from the specification, including `checkout(...)` and no `completeBill(...)`.

- [ ] **Step 1: Write migration and Drift checkout tests**

Add tests proving:

- upgrading a version-2 database preserves products, lines, and draft bills;
- `displayName` and `version` receive safe defaults;
- historical completed bills deserialize with `settlement == null`;
- Cash checkout writes one settlement and deducts stock once;
- UPI writes the reference/manual confirmation;
- Credit requires and links a customer with `outstanding` status;
- an injected validation failure leaves bill, settlement, stock, and ledger unchanged; and
- the repository interface no longer exposes `completeBill`.

- [ ] **Step 2: Confirm focused tests fail**

```bash
flutter test test/core/database/billing_schema_migration_test.dart test/features/billing/data/billing_repository_test.dart
```

Expected: schema and repository contract failures.

- [ ] **Step 3: Add version-3 Drift tables and migration**

Add nullable `displayName` and `version` default `1` to `Bills`. Add `Customers`, `BillSettlements`, and `StorePaymentProfiles` with unique bill/customer constraints matching the backend shape. In `onUpgrade`, use `migrator.addColumn` for bill columns and create new tables only when `from < 3`.

Regenerate:

```bash
dart run build_runner build --delete-conflicting-outputs
```

- [ ] **Step 4: Replace Drift `completeBill` with atomic `checkout`**

Implement the exact contract from the spec. Inside one Drift transaction:

```text
require draft/version -> validate lines -> upsert optional customer ->
aggregate stock -> validate all stock -> deduct and ledger ->
insert one settlement -> complete/version bill -> return expanded bill
```

Implement draft rename, recency ordering, page wrapper, explicit bill/version inputs for line changes, `DriftCustomerRepository`, and `DriftPaymentProfileRepository` in their respective repository files.

- [ ] **Step 5: Run generation, formatting, and focused tests**

```bash
dart format lib/core/database lib/features/billing/data test/core/database test/features/billing/data
flutter test test/core/database/billing_schema_migration_test.dart test/features/billing/data/billing_repository_test.dart
```

Expected: all focused tests pass.

- [ ] **Step 6: Commit the local contract migration**

```bash
git add lib/core/database lib/features/billing/data/billing_repository.dart lib/features/billing/data/customer_repository.dart lib/features/billing/data/payment_profile_repository.dart test/core/database test/features/billing/data/billing_repository_test.dart
git commit -m "refactor(billing): migrate repository to settlement checkout"
```

**Acceptance criteria:** Existing local data upgrades without deletion, repository tests can exercise every settlement, and no repository type exposes legacy completion.

---

### Task 3: Implement Exact Remote Billing, Customer, and Payment APIs

**Files:**
- Modify: `store/app/lib/features/billing/data/remote_billing_repository.dart`
- Modify: `store/app/lib/features/billing/data/customer_repository.dart`
- Create: `store/app/lib/features/billing/data/remote_customer_repository.dart`
- Modify: `store/app/lib/features/billing/data/payment_profile_repository.dart`
- Create: `store/app/lib/features/billing/data/remote_payment_profile_repository.dart`
- Modify: `store/app/lib/core/network/api_client.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Create: `store/app/test/features/billing/data/remote_billing_repository_test.dart`
- Create: `store/app/test/features/billing/data/remote_checkout_support_test.dart`
- Modify: `store/app/test/core/network/api_client_test.dart`

**Interfaces:**
- Consumes: Task 1 models and Task 2 repository signatures.
- Produces: Backend-compatible remote implementations and typed error mapping.

- [ ] **Step 1: Write request/response mapping tests with a recording HTTP client**

Assert exact requests:

```text
GET /api/v1/bills?status=draft&sort=updated_at_desc&limit=50
PATCH /api/v1/bills/{id} + If-Match + Idempotency-Key
POST /api/v1/bills/{id}/checkout + method-specific JSON
GET /api/v1/customers/lookup?phone_number=%2B919876543210
GET /api/v1/store-payment-profile
PUT /api/v1/store-payment-profile + If-Match + Idempotency-Key
```

Assert `next_cursor` is passed through unchanged, expanded bills map customer/settlement, and no recorded request path ends with `/complete`.

- [ ] **Step 2: Write typed error tests**

Exercise backend codes `empty_bill`, `cash_received_too_low`, `upi_not_configured`, `invalid_checkout`, `bill_not_draft`, `version_conflict`, `customer_phone_conflict`, `insufficient_stock`, and `invalid_credit_due_date`. Verify `404 customer_not_found` becomes `null` only in `CustomerRepository.lookupByPhone`.

- [ ] **Step 3: Confirm remote tests fail**

```bash
flutter test test/features/billing/data/remote_billing_repository_test.dart test/features/billing/data/remote_checkout_support_test.dart test/core/network/api_client_test.dart
```

Expected: failures from legacy `/complete`, missing mappers, and missing repository providers.

- [ ] **Step 4: Implement remote repositories**

Use explicit versions from controller state rather than hidden fallback version `1`. A version conflict may evict the private version cache and prime a later read, but the mutation must rethrow without repeating.

Map completed responses only when settlement data is structurally valid. Preserve all backend timestamps as parsed UTC-aware `DateTime` values.

- [ ] **Step 5: Update `ApiClient` billing error mapping**

Preserve status, `code`, and `details`. Do not map every unknown 409 to `VersionConflictException`; unknown conflicts remain a general conflict exception so the UI does not falsely reload as a stale version.

- [ ] **Step 6: Run focused and auth/network regressions**

```bash
dart format lib/features/billing/data lib/core/network/api_client.dart lib/core/providers/repository_providers.dart test/features/billing/data test/core/network
flutter test test/features/billing/data test/core/network test/features/auth/application/session_controller_test.dart
```

Expected: all tests pass.

- [ ] **Step 7: Commit remote integration**

```bash
git add lib/features/billing/data lib/core/network/api_client.dart lib/core/providers/repository_providers.dart test/features/billing/data test/core/network/api_client_test.dart
git commit -m "feat(billing): integrate workspace and checkout APIs"
```

**Acceptance criteria:** Remote code matches the verified backend, handles expanded responses and billing errors, and contains no settlement-bypassing endpoint.

---

### Task 4: Build the Workspace Controller and Scan-Session Safety

**Files:**
- Create: `store/app/lib/features/billing/application/billing_workspace_state.dart`
- Create: `store/app/lib/features/billing/application/billing_workspace_controller.dart`
- Modify: `store/app/lib/features/billing/application/billing_controller.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Create: `store/app/test/features/billing/application/billing_workspace_controller_test.dart`

**Interfaces:**
- Consumes: Task 2 repository and existing `ProductRepository`.
- Produces: `BillingWorkspaceController`, `BillingWorkspaceState`, `ScannerStatus`, `ScanSession`, and intent methods consumed by Task 5/6 widgets.

- [ ] **Step 1: Write controller transition tests**

Use controllable completers to test:

```dart
final session = controller.acceptDetection('8901234567890');
expect(session.billId, billA.id);
await controller.switchBill(billB.id);
lookupCompleter.complete(product);
expect(repository.addCalls.single.billId, billA.id); // if submission began
expect(controller.state.activeBillId, billB.id);
```

Also test detection discarded when switching before submission, scanner pause during sheets, empty-draft reuse, server-confirmed number before scan readiness, latest-draft fallback after cancellation, pagination, and version-conflict reload.

- [ ] **Step 2: Confirm the controller tests fail**

```bash
flutter test test/features/billing/application/billing_workspace_controller_test.dart
```

Expected: missing controller/state types.

- [ ] **Step 3: Implement immutable workspace and scanner state**

Provide intents with explicit inputs:

```dart
Future<void> loadInitial();
Future<void> loadMoreDrafts();
Future<void> activateBill(String billId);
Future<void> createOrReuseEmptyDraft();
Future<ScanResolution> acceptDetection(String rawBarcode);
Future<void> addResolvedProduct(ScanSession session, Product product, ...);
Future<void> renameActiveBill(String? name);
Future<void> cancelActiveBill();
void pauseScanner(ScannerPauseReason reason);
void resumeScanner(ScannerPauseReason reason);
```

Store retry keys by canonical mutation identity. Clear keys only on success, definitive failure, or changed input; retain on `NetworkUnavailableException` and `ServerUnavailableException`.

- [ ] **Step 4: Move quantity-only helpers out of UI orchestration**

Keep `requiresQuantity`, `parseBaseQuantity`, and line step calculation as pure helpers. Remove completion orchestration from the legacy controller.

- [ ] **Step 5: Run controller, scanner gate, and repository tests**

```bash
dart format lib/features/billing/application lib/core/providers/repository_providers.dart test/features/billing/application
flutter test test/features/billing/application test/features/scanner/application/scan_gate_test.dart test/features/billing/data
```

Expected: all tests pass.

- [ ] **Step 6: Commit workspace orchestration**

```bash
git add lib/features/billing/application lib/core/providers/repository_providers.dart test/features/billing/application
git commit -m "feat(billing): add safe multi-bill workspace state"
```

**Acceptance criteria:** The active bill and scan target are separate immutable facts, switching creates a hard scanner boundary, and every mutation updates only its captured bill.

---

### Task 5: Implement Recent Bills, All Bills, Cart, and Focused Billing Shell

**Files:**
- Refactor: `store/app/lib/features/billing/presentation/billing_page.dart`
- Replace: `store/app/lib/features/billing/presentation/draft_bill_switcher.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/billing_header.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/recent_bill_bar.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/all_bills_sheet.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/bill_cart.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/billing_action_bar.dart`
- Modify: `store/app/lib/app.dart`
- Modify: `store/app/test/features/billing/presentation/billing_page_test.dart`
- Create: `store/app/test/features/billing/presentation/multiple_bills_test.dart`
- Modify: `store/app/test/features/auth/presentation/rbac_navigation_test.dart`

**Interfaces:**
- Consumes: Task 4 workspace controller/state.
- Produces: Focused Billing shell and all non-scanner/non-checkout draft interactions.

- [ ] **Step 1: Write widget tests for the approved hierarchy**

Verify:

- active name/number/item count and connection state appear before the scanner;
- only three recent bill chips render directly, followed by `All` and `+`;
- `All` displays authoritative recency, totals, names, active marker, and load-more behavior;
- `+` reuses an empty draft;
- rename trims blank to null and retains its key after a network timeout;
- cancel is overflow-only and its dialog names bill number and item count;
- the sticky action bar exposes labeled `Search item` and `Pay ₹…`;
- `Pay` is disabled for an empty bill or missing `billing.complete`; and
- the normal app bar/bottom navigation are absent while Billing mode is active, with permitted workspace access still available.

- [ ] **Step 2: Confirm widget tests fail**

```bash
flutter test test/features/billing/presentation/multiple_bills_test.dart test/features/auth/presentation/rbac_navigation_test.dart
```

Expected: legacy dropdown/shell assertions fail.

- [ ] **Step 3: Build focused Material components**

Use color roles rather than raw status colors, 48 dp targets, selected semantics, and readable names. Keep the cart as one surface rather than nested cards. Preserve existing plus/minus, direct quantity edit, and removal behavior through controller intents.

- [ ] **Step 4: Integrate focused Billing mode into the app shell**

When Billing is selected, omit the shared `AppBar` and `NavigationBar`. Expose permitted workspaces, store switching, and sign-out from the Billing header/menu. Preserve the previous non-Billing destination so Android Back can leave focused mode when available.

- [ ] **Step 5: Run widget and navigation tests**

```bash
dart format lib/features/billing/presentation lib/app.dart test/features/billing/presentation test/features/auth/presentation/rbac_navigation_test.dart
flutter test test/features/billing/presentation/multiple_bills_test.dart test/features/billing/presentation/billing_page_test.dart test/features/auth/presentation/rbac_navigation_test.dart
```

Expected: all tests pass.

- [ ] **Step 6: Commit workspace presentation**

```bash
git add lib/features/billing/presentation lib/app.dart test/features/billing/presentation test/features/auth/presentation/rbac_navigation_test.dart
git commit -m "feat(billing): build focused multi-bill workspace"
```

**Acceptance criteria:** Recent drafts are one tap away, all loaded drafts are two taps away, cancellation is separated from payment, and focused Billing mode does not trap access to other permitted workspaces.

---

### Task 6: Implement Confirmed Scanning, Unknown-Barcode Recovery, and Camera Fallback

**Files:**
- Modify: `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart`
- Modify: `store/app/lib/features/scanner/application/scan_gate.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/billing_scanner_panel.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/unknown_barcode_sheet.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/product_search_sheet.dart`
- Modify: `store/app/lib/features/billing/presentation/quantity_sheet.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart` only if returning the created product is required
- Modify: `store/app/test/features/scanner/application/scan_gate_test.dart`
- Create: `store/app/test/features/billing/presentation/scanning_workspace_test.dart`

**Interfaces:**
- Consumes: Task 4 scan states and Task 5 surface slots.
- Produces: Scanner control callbacks, unknown recovery, search fallback, and retained quantity entry.

- [ ] **Step 1: Write scanner and recovery widget tests**

Test ready → looking up → adding → added/rejected states; no success haptic before repository completion; affected line highlight; continuous-frame suppression; intentional rescan after release; quantity retention after network failure; and active bill identity in the quantity sheet.

Test unknown barcode actions with and without `catalog.write`. Assert `ProductFormPage(initialBarcode: scanned)` is used for creation and a returned product is offered to the originating bill.

Test permission denial/permanent denial with search, bill chips, cart controls, and Pay still enabled according to permission.

- [ ] **Step 2: Confirm scanner tests fail**

```bash
flutter test test/features/billing/presentation/scanning_workspace_test.dart test/features/scanner/application/scan_gate_test.dart
```

Expected: legacy detection feedback and snackbar-only unknown behavior fail.

- [ ] **Step 3: Make scanner feedback controller-driven**

Add controlled pause/resume, torch when supported, retry, and a detection-only callback. Move success `HapticFeedback.lightImpact()` and `SystemSound.play` to the `added` transition after the repository response. Do not emit success feedback from `MobileScanner.onDetect`.

- [ ] **Step 4: Build recovery and shared product-add paths**

Search and scanning must both resolve to the same controller methods. Preserve the scanned barcode through create/assign flows. Hide forbidden catalog mutations instead of showing enabled controls that later 403.

- [ ] **Step 5: Extend quantity sheet without changing quantity math**

Show bill number, stock, chosen selling option, unit price, computed line total, and `Add <amount> to Bill #<number>`. Keep selection/input in widget state after retryable failure and close only after confirmed add or explicit dismissal.

- [ ] **Step 6: Run scanner, inventory, and Billing widget regressions**

```bash
dart format lib/features/scanner lib/features/billing/presentation/workspace lib/features/billing/presentation/quantity_sheet.dart lib/features/inventory/presentation/product_form_page.dart test/features/scanner test/features/billing/presentation
flutter test test/features/scanner test/features/billing/presentation test/features/inventory/presentation/inventory_page_test.dart
```

Expected: all tests pass.

- [ ] **Step 7: Commit scanning workflow**

```bash
git add lib/features/scanner lib/features/billing/presentation lib/features/inventory/presentation/product_form_page.dart test/features/scanner test/features/billing/presentation
git commit -m "feat(billing): add confirmed scanning and recovery"
```

**Acceptance criteria:** Scanner state is visible, success is backend-confirmed, unknown products are recoverable, and camera failure never disables the rest of Billing.

---

### Task 7: Implement Checkout State, UPI Payloads, and Retry Semantics

**Files:**
- Create: `store/app/lib/features/billing/domain/upi_payment.dart`
- Create: `store/app/lib/features/billing/application/checkout_state.dart`
- Create: `store/app/lib/features/billing/application/checkout_controller.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Create: `store/app/test/features/billing/domain/upi_payment_test.dart`
- Create: `store/app/test/features/billing/application/checkout_controller_test.dart`

**Interfaces:**
- Consumes: Task 1 checkout requests and Task 3 repositories.
- Produces: `CheckoutController`, typed states, Cash suggestions, UPI payload/reference, customer lookup, and continuation intents used by Task 8.

- [ ] **Step 1: Write UPI payload and Cash suggestion tests**

Assert `Uri.parse(payload)` contains exact decoded `pa`, `pn`, `am`, `cu`, `tr`, and `tn`. Test reserved characters in payee names. Assert amount uses exactly two decimal digits without floating-point conversion.

Test Cash totals around Indian denominations, including ₹0.01, exact ₹100, ₹101, ₹999, and ₹1,001. Suggestions must include exact and useful higher amounts, be unique, sorted, and never below total.

- [ ] **Step 2: Write checkout state/retry tests**

Cover:

- open and dismiss cause no mutation;
- no preselected method;
- UPI configured/unconfigured and owner/staff setup behavior;
- 300 ms customer lookup debounce and cancellation of stale results;
- customer 404 as editable new-customer state;
- Cash below-total validation;
- Credit required customer and past date validation;
- same payload after timeout uses the same key;
- changed tender/name/reference/date/note uses a new key;
- version conflict closes and reloads without resubmission;
- insufficient stock closes checkout and preserves selected draft;
- validation errors retain fields; and
- success continuation with zero, one, and multiple remaining drafts.

- [ ] **Step 3: Confirm tests fail**

```bash
flutter test test/features/billing/domain/upi_payment_test.dart test/features/billing/application/checkout_controller_test.dart
```

Expected: missing state and UPI helpers.

- [ ] **Step 4: Implement deterministic UPI data**

Generate a six-character uppercase Crockford-style suffix with injectable UUID/random source. Bind the reference to the current checkout snapshot. Use `Uri(scheme: 'upi', host: 'pay', queryParameters: ...)` and integer paise formatting.

- [ ] **Step 5: Implement checkout controller**

Expose explicit intents:

```dart
Future<void> open(Bill bill);
void selectCash();
Future<void> selectUpi();
void selectCredit();
void updateCashReceived(String rupees);
Future<void> updateCreditPhone(String input);
void updateCreditName(String input);
void updateCreditDueDate(DateTime? value);
void updateCreditNote(String value);
Future<void> submit();
Future<void> retry();
Future<void> doneNextBill();
void close();
```

Snapshot bill/version/total on `open`. Preserve editable state under submission. Store idempotency keys by canonical snapshot+request identity. Require a newly opened checkout after authoritative bill replacement.

- [ ] **Step 6: Run controller and remote integration tests**

```bash
dart format lib/features/billing/domain/upi_payment.dart lib/features/billing/application lib/core/providers/repository_providers.dart test/features/billing/domain test/features/billing/application
flutter test test/features/billing/domain test/features/billing/application test/features/billing/data
```

Expected: all tests pass.

- [ ] **Step 7: Commit checkout orchestration**

```bash
git add lib/features/billing/domain/upi_payment.dart lib/features/billing/application lib/core/providers/repository_providers.dart test/features/billing/domain test/features/billing/application
git commit -m "feat(billing): orchestrate safe settlement checkout"
```

**Acceptance criteria:** Checkout state survives retryable failures, uncertain retries cannot change identity, stale totals are never resubmitted automatically, and UPI data is exact and encoded.

---

### Task 8: Build Cash, UPI, Credit, Setup, and Success Screens

**Files:**
- Modify: `store/app/pubspec.yaml`
- Modify: `store/app/pubspec.lock`
- Create: `store/app/lib/features/billing/presentation/checkout/checkout_sheet.dart`
- Create: `store/app/lib/features/billing/presentation/checkout/payment_selection_view.dart`
- Create: `store/app/lib/features/billing/presentation/checkout/cash_checkout_view.dart`
- Create: `store/app/lib/features/billing/presentation/checkout/upi_checkout_view.dart`
- Create: `store/app/lib/features/billing/presentation/checkout/credit_checkout_view.dart`
- Create: `store/app/lib/features/billing/presentation/checkout/checkout_success_view.dart`
- Create: `store/app/lib/features/billing/presentation/checkout/upi_setup_sheet.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Create: `store/app/test/features/billing/presentation/checkout_flow_test.dart`
- Create: `store/app/test/features/billing/presentation/checkout_accessibility_test.dart`

**Interfaces:**
- Consumes: Task 7 controller/state.
- Produces: Approved modal checkout flow and owner UPI setup surface.

- [ ] **Step 1: Add and lock QR dependency**

```bash
flutter pub add qr_flutter:^4.1.0
```

Inspect the resulting lockfile and run `flutter pub get`. Do not use a payment SDK; this milestone only renders an encoded payload.

- [ ] **Step 2: Write payment selection and dismissal tests**

Assert dominant total, bill number, item count, stable Cash/UPI/Credit order, direct one-tap transition, no customer fields on selection, no Continue button, and dismissal with zero repository mutations.

- [ ] **Step 3: Write method-specific widget tests**

Cash: exact prefill, suggestions, manual rupees, live change, disabled low tender, submitting lock, exact/change success retained until acknowledgement.

UPI: disabled setup state, owner setup action, staff instruction, `QrImageView` receives the exact payload, merchant/reference/total/warning visible, and only manual receipt confirmation mutates.

Credit: phone-first, debounce/loading/not-found/found states, editable filled name, optional date/note, keyboard-safe scrolling, required validation, and outstanding success copy.

- [ ] **Step 4: Write accessibility tests**

Use `tester.ensureSemantics()` and assert labels for selected method, QR purpose, waiting state, manual confirmation, tender, change, paid, and outstanding. Pump at `textScaler: const TextScaler.linear(1.3)` on a 360×640 logical surface and assert no overflow exception.

- [ ] **Step 5: Confirm checkout widget tests fail**

```bash
flutter test test/features/billing/presentation/checkout_flow_test.dart test/features/billing/presentation/checkout_accessibility_test.dart
```

Expected: missing checkout presentation.

- [ ] **Step 6: Implement one scroll-controlled Material sheet**

Keep the title, bill identity, total position, and primary-action region stable across states. Use `AnimatedSwitcher` or simple fade-through limited to 150–250 ms, and make state fully understandable with motion disabled.

Use `SafeArea`, `DraggableScrollableSheet` or constrained `showModalBottomSheet(isScrollControlled: true)`, `SingleChildScrollView`, and `MediaQuery.viewInsetsOf(context).bottom` so the IME does not cover the active field/action.

- [ ] **Step 7: Implement UPI setup with optimistic concurrency**

Owner submits both VPA and payee or clears both. Retain the same key across uncertain retry; on version conflict reload and show the latest profile. Successful setup returns to a configured UPI state and regenerates the QR from the confirmed profile.

- [ ] **Step 8: Run checkout and Billing page tests**

```bash
dart format lib/features/billing/presentation test/features/billing/presentation
flutter test test/features/billing/presentation
```

Expected: all tests pass with no overflow exceptions.

- [ ] **Step 9: Commit checkout UI**

```bash
git add pubspec.yaml pubspec.lock lib/features/billing/presentation test/features/billing/presentation
git commit -m "feat(billing): build cash upi and credit checkout"
```

**Acceptance criteria:** The UI follows the approved staged flow, the QR is functional, Cash change and Credit outstanding remain visible until acknowledged, and every state is accessible with large text and the keyboard open.

---

### Task 9: Integrate Permissions, Lifecycle, and Cross-Feature Regressions

**Files:**
- Modify: `store/app/lib/app.dart`
- Modify: `store/app/lib/features/auth/application/session_controller.dart` only if Billing resume state needs a store-scoped reset hook
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Modify: `store/app/test/widget_test.dart`
- Modify: `store/app/test/features/auth/presentation/rbac_navigation_test.dart`
- Create: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`
- Create: `store/app/test/features/billing/presentation/billing_permissions_test.dart`

**Interfaces:**
- Consumes: Tasks 4–8 complete Billing feature.
- Produces: Store-safe lifecycle behavior and full role enforcement.

- [x] **Step 1: Write lifecycle and store-switch tests**

Test Billing background/resume pauses and restarts camera safely; temporary sheets are not restored; active bill remains selected when still present; switching stores clears drafts, payment profile, customer lookup, scan sessions, idempotency maps, and checkout state; revoked Billing permission exits the workspace after session bootstrap.

- [x] **Step 2: Write role matrix tests**

Exercise owner, cashier, inventory-only, and combined roles. Assert visibility and enablement for Billing entry, line mutation, checkout, cancellation, unknown-product create/assign, customer lookup, and UPI setup. Backend denial must still trigger session re-bootstrap.

- [x] **Step 3: Confirm integration tests fail where wiring is incomplete**

```bash
flutter test test/features/billing/presentation/billing_lifecycle_test.dart test/features/billing/presentation/billing_permissions_test.dart test/features/auth/presentation/rbac_navigation_test.dart
```

- [x] **Step 4: Add provider invalidation and lifecycle boundaries**

Key Billing state by selected store ID or invalidate it synchronously on store change. Pause the scanner on `AppLifecycleState.inactive`, `paused`, and `detached`; reload authoritative drafts/profile and resume only after `resumed`.

- [x] **Step 5: Run full Flutter tests before formatting cleanup**

```bash
flutter test
```

Expected: all tests pass.

- [x] **Step 6: Commit lifecycle and permission integration**

```bash
git add lib/app.dart lib/features/auth/application/session_controller.dart lib/core/providers/repository_providers.dart test
git commit -m "fix(billing): harden lifecycle and role boundaries"
```

Implemented and verified on 2026-10-10 in mobile commit `4e63dcd`.
Formatting and analysis passed with zero issues; the complete Flutter suite
passed all 201 tests.

**Acceptance criteria:** Billing state cannot leak across stores or sessions, the camera respects lifecycle, and roles expose only authorized actions without relying on UI enforcement for security.

---

### Task 10: Complete Automated, Backend-Connected, and Physical-Device Verification

**Files:**
- Modify: `store/app/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/README.md`
- Modify: this plan only to mark completed checkboxes during execution
- Create: `docs/billing/verification/2026-10-10-flutter-billing-device-verification.md`
- Create: `docs/billing/assets/device-verification/` screenshots

**Interfaces:**
- Consumes: Completed implementation and local backend branch containing atomic checkout.
- Produces: Reproducible verification evidence and canonical handoff.

- [ ] **Step 1: Prove no legacy route remains**

```bash
rg -n "/api/v1/bills/.*/complete|completeBill|Complete bill" lib
```

Expected: no legacy endpoint/method/button matches in production client code. Tests may mention the removed name only to prove it is never requested.

- [ ] **Step 2: Run formatting, analysis, and all tests**

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Expected: exit 0 for all commands and no failing/skipped Flutter tests unless a skip is explicitly justified in the verification record.

- [ ] **Step 3: Start the verified local backend and confirm phone reachability**

Run the backend on `0.0.0.0` using the current LAN-safe development configuration. From the development machine, verify readiness. From the phone build, use the explicit development `API_BASE_URL=http://<lan-ip>:<port>`; release builds remain HTTPS-only.

- [ ] **Step 4: Execute the physical-device matrix**

On the Motorola moto g31, verify the twelve flows listed in specification section 15. Record date, app commit, backend commit, Android version, backend URL class (LAN, without secrets), Firebase project alias, result, and any defect reproduction.

- [ ] **Step 5: Capture valid screenshots**

Capture from the connected Android device, not a browser:

```bash
adb devices
adb -s <serial> exec-out screencap -p > /tmp/billing-phone.png
```

Save validated captures under `docs/billing/assets/device-verification/` with descriptive filenames. Repeat one checkout capture after setting font scale to 1.3, then restore 1.0.

- [ ] **Step 6: Compare the implementation against approved mockups**

Check hierarchy, active-bill clarity, camera/cart/action proportions, payment sequence, Cash change prominence, UPI waiting/manual warning, Credit outstanding copy, and error states. Record deviations as either defects or explicitly accepted differences caused by real Material/system constraints.

- [ ] **Step 7: Update canonical documentation**

Document exact API assumptions, local run command, QR dependency, test totals, physical-device evidence, and remaining deferred scope. Change specification/plan index statuses only after all required gates pass.

- [ ] **Step 8: Inspect both repositories before committing**

```bash
git -C /home/rahul/some-shit/app status --short
git -C /home/rahul/some-shit/app diff --check
git -C /home/rahul/some-shit/docs status --short
git -C /home/rahul/some-shit/docs diff --check
```

Expected: only intended mobile/documentation files and no whitespace errors. Preserve pre-existing untracked `PRODUCT.md` and `.impeccable/` content unless the user separately authorizes committing them.

- [ ] **Step 9: Commit mobile verification and documentation separately**

Mobile repository:

```bash
git add README.md lib test pubspec.yaml pubspec.lock
git commit -m "docs(billing): record connected checkout verification"
```

Documentation repository:

```bash
git add README.md PROJECT_PROGRESS.md billing
git commit -m "docs: verify flutter billing workspace and checkout"
```

**Acceptance criteria:** Automated gates pass, the real phone completes the connected end-to-end matrix, screenshots are valid, documentation is canonical, and both commits contain only intended files.

---

## Final Execution Gate

Before declaring this plan complete, verify all of the following from fresh output:

```bash
cd /home/rahul/some-shit/app
rg -n "/api/v1/bills/.*/complete|completeBill|Complete bill" lib
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
git status --short

cd /home/rahul/some-shit/docs
git status --short
git diff --check
```

Completion additionally requires the physical-device verification record to show successful Cash, UPI, and Credit checkout against the local backend. Passing widget tests alone is insufficient for camera, keyboard, QR readability, lifecycle, and LAN integration claims.

