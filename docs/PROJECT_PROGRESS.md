# Retail Inventory & Billing Mobile App — Implementation Record

> **Generated**: October 7, 2026  
> **Repository**: `unknown`  
> **Active Target**: Android (Tested & Verified on Physical Device: **Motorola moto g31**)  
> **Tech Stack**: Flutter (Material 3), Dart, Drift (SQLite), Riverpod, Mobile Scanner

---

## 1. Executive Summary

This document records the full implementation progress of the Retail Inventory & Billing Mobile App (Milestone 0 MVP). The application enables shopkeepers to manage store inventory, capture barcodes, handle whole and loose-weight sales, maintain concurrent draft bills, and finalize sales with atomic inventory deduction—all running locally and durably with zero data loss.

---

## 2. Architecture & Data Foundation

### Exact Integer Math
- **Money (`Money`)**: All prices, unit costs, and totals are represented as integer **paise** (`1 INR = 100 paise`), completely eliminating IEEE 754 floating-point rounding errors.
- **Quantity (`BaseUnit`, `Quantity`)**: All stock is tracked in exact integer base units:
  - `piece`: unit count (1 piece = 1)
  - `gram`: weight (1 kg = 1000 grams)
  - `millilitre`: volume (1 L = 1000 ml)
- **Proportional Pricing**: Proportional calculation (`priceForBaseQuantity`) accurately prices loose fractional sales with half-paise upward rounding.
- **Quantity Formatting (`formatQuantity`)**: Clean string formatting that automatically trims superfluous trailing decimal zeroes (e.g., `0.5`, `1.25`, `2`).

### Local Persistence & Concurrency (Drift / SQLite)
- **Atomic Operations**: All state mutations (creating bills, adjusting stock, completing transactions) run in transactional Drift operations.
- **Historical Snapshots**: Bill lines snapshot the product name, unit price, and selling options at the time of addition. Later edits to product details do not alter past transactions.
- **Draft Safety**: Draft bills do not reserve stock. Stock is atomically validated and deducted only when a bill is marked **Completed**.

---

## 3. Implemented Features

### A. Inventory Management
1. **Product Creation & Catalog**:
   - Products can have barcodes (optional, validated unique) or no barcode.
   - Supports single and multiple selling options (e.g. piece, 100g, 500g, 1kg).
   - Cost price and default selling price tracking.
2. **Stock Tracking & Adjustments**:
   - Initial opening stock recorded on product creation.
   - Explicit stock additions and signed corrections with audit history via `StockTransaction`.
   - Products with 0 stock cannot be sold, preventing negative inventory.
3. **Product Editing & Image Storage**:
   - Full product editing screen (`product_form_page.dart`) allows modifying name, prices, barcode, and selling options.
   - Selected images are copied safely into app-owned persistent storage (`ProductImageStore`) with graceful fallback if the camera or picker fails.

### B. Barcode Scanner & Continuous "Leave Frame" Debouncing
1. **Camera Scanner View**:
   - Powered by `mobile_scanner` with continuous camera feed and overlay guidelines.
2. **ScanGate Debouncing**:
   - Solved continuous scan loops where holding a barcode in camera frame triggered multiple unwanted additions.
   - Tracks barcode bounding boxes and timestamps. A barcode must leave the camera frame or cool off before it can be scanned again.
   - Haptic vibration feedback (`HapticFeedback.lightImpact()`) and audio chirp feedback upon detection.
3. **Lifecycle Pause & Resume**:
   - The camera scanner automatically halts processing when modal sheets (like product search or quantity inputs) are open, preventing background scans.

### C. Billing & Draft Management
1. **Multiple Concurrent Drafts**:
   - Shopkeepers can handle multiple customers simultaneously.
   - `DraftBillSwitcher` allows quick switching between open draft bills, starting new bills, or canceling drafts.
2. **Product Addition**:
   - Whole-item products (1 piece = 1 unit) add immediately upon scan or selection.
   - Products requiring loose quantity (e.g., loose grains, vegetables, fabric) pop up a `QuantitySheet` to select the unit and enter quantity.
   - Manual search sheet (`_ProductSearchSheet`) allows finding products by name or barcode without scanning.
3. **Interactive Stepper & Editable Line Quantity** *(Latest Feature)*:
   - **`[-]` Button**: Decrements the item's quantity by 1 input unit. Decrementing to 0 cleanly removes the line.
   - **Direct Editable Quantity Chip**: Tapping the quantity badge pops up the **Edit Quantity Dialog** pre-filled with the current value and focused on the numeric keyboard. Any custom amount (e.g., `5`, `0.75`) can be typed directly.
   - **`[+]` Button**: Increments the item quantity by 1 input unit.
   - **`QuantitySheet` Stepper**: Flanking `[-]` and `[+]` buttons around the quantity text input for quick pre-add adjustments.
   - Automatic line total and grand total recalculation.
4. **Bill Completion**:
   - Validates live stock availability for all items in the bill.
   - Atomically updates inventory levels and records `StockTransactionType.sale`.
   - Clears the draft and auto-creates a new bill for fast continuous cashiering.

---

## 4. Test Coverage & Quality Verification

All features are covered by automated unit and widget tests:
- **Total Tests**: **82 passing tests** (`flutter test`)
- **Core Models**: Exact paise formatting, integer arithmetic, decimal quantity parsing, rounding, and quantity string formatting.
- **Repositories**: Product CRUD, stock adjustments, transaction recording, bill line merging, multi-draft isolation, atomic checkout, and line quantity updates.
- **UI / Widget Tests**:
  - Home tab navigation.
  - Inventory search, creation, editing, and photo selection.
  - Billing draft creation, draft switching, scan-to-bill, manual product search.
  - Stepper increment/decrement and direct quantity editing dialog.
  - Bill completion and cancellation workflows.
- **Code Health**:
  - `flutter analyze`: **0 issues found** (clean lint).
  - `dart format`: Code formatted according to standard Dart style guidelines.

---

## 5. Physical Device Deployment

- **Device**: Motorola moto g31 (`Android 12`, `API 31`)
- **Connection**: Wireless ADB (`adb-ZD2225KVSK-sdSHOK._adb-tls-connect._tcp`)
- **Deployment Status**: Debug APK built and installed via streamed install; verified running on hardware.

---

## 6. Commit History Summary

| Commit Hash | Message |
|-------------|---------|
| `011f97c` | `feat(billing): add plus/minus quantity stepper and editable quantity dialog` |
| `9715dc7` | `feat: implement leave-frame continuous barcode scanning with haptic feedback` |
| `36c4bac` | `fix: handle product edits, scanner pause states, and draft errors` |
| `c7abdeb` | `test: verify inventory and billing MVP on device` |
| `177b1c8` | `feat: add barcode billing and draft switching` |
| `12d21a6` | `feat: persist draft bills and atomic sales` |
| `52e8a53` | `feat: scan products into inventory` |
| `540c16b` | `feat: add reusable barcode scanner` |
| `201dc63` | `test: provide inventory dependencies to app shell` |
| `771085e` | `feat: add inventory entry and browsing` |
| `7c5d4d3` | `feat: persist products and stock transactions` |
| `486ce6f` | `feat: add exact money and quantity models` |
| `1360ea6` | `feat: scaffold Flutter mobile app` |
| `f142e5e` | `chore: ignore implementation workspaces` |
| `95cef40` | `docs: plan mobile MVP and product roadmap` |
| `62a53df` | `docs: define retail inventory and billing app` |

---

## 7. Next Steps & Future Capabilities

- **Post-MVP Enhancements**:
  - Bill printing / receipt sharing (PDF or thermal printer Bluetooth integration).
  - Daily sales summaries and cash drawer reconciliation.
  - Customer phone number capture & optional WhatsApp receipt dispatch.
  - Cloud synchronization and multi-device support.

---

## 8. Backend Foundation Service (Python 3.13 / FastAPI / PostgreSQL 17)

> **Updated**: October 8, 2026  
> **Repository**: `backend` (Standalone backend service)  
> **Stack**: Python 3.13.3, FastAPI, SQLAlchemy 2 Async, Alembic, PostgreSQL 17 (Docker host port 5434), Pydantic 2, Firebase Admin SDK
> **Status**: Backend foundation and Firebase remediation implemented through commit `0bf8113`
> **Documentation**: Recorded in commit `7b6b7bd`

### Implemented Architecture & Remediations

1. **Production-Grade Firebase Authentication**:
   - Production `AdminSdkTokenVerifier` active by default; tests use explicit pytest dependency overrides.
   - Provider exceptions sanitized to protect internal error details; provider reachability errors cleanly mapped to 503 `identity_provider_unavailable`.
   - Opt-in Firebase Auth emulator smoke test (`tests/smoke/test_firebase_emulator.py`) and launcher (`scripts/run_firebase_emulator_smoke.sh`).

2. **Safe Database Migration Mechanics**:
   - Migration `917d80b304a7` contains an explicit pre-check `DO` block refusing populated legacy password/session databases with an actionable error.
   - Truncates removed; downgrade explicitly raises `RuntimeError` preventing silent data loss.

3. **Atomic Claim-and-Wait Idempotency Engine**:
   - `IdempotencyClaim` backed by PostgreSQL `INSERT ... ON CONFLICT DO NOTHING RETURNING id`.
   - The winning request acquires ownership and completes in the same ACID transaction.
   - Concurrent duplicate waiters block on database locks and receive the winner's committed response; winner failure permits waiters to take over cleanly.

4. **Resource-Exact Canonical Request Hashing**:
   - All URL path parameters (`product_id`, `bill_id`, `line_id`), request bodies, and preconditions (`If-Match`) are hashed into canonical SHA-256 strings.
   - Distinct `DELETE` route handling for bill lines separated from `PATCH` updates.

5. **Serialized Account Bootstrap**:
   - Transactional PostgreSQL advisory locks (`acquire_text_advisory_locks`) serialize bootstrap calls by `firebase_uid` and verified `phone_number`.
   - Concurrent bootstrap attempts with identical credentials or conflicting phone numbers resolve deterministically without race conditions.

6. **Catalog, Inventory & Atomic Billing**:
   - Exact integer paise pricing arithmetic (`price_for_base_quantity`) parity-tested with Flutter mobile calculations.
   - Immutable inventory ledger (`opening`, `addition`, `correction`, `sale`, `import`) with optimistic and row-level locking.
   - Deadlock-free checkout locking bills first, then products in ascending UUID order.
   - Mobile Drift snapshot ingestion retaining original client UUIDs in a single ACID transaction.

### Test & Code Health Verification

- **Automated Tests**: **42 passing tests**, 1 skipped (opt-in Firebase emulator smoke test) across all backend modules.
- **Linter & Formatter**: Clean execution with Ruff (`ruff check src tests` and `ruff format --check src tests`).
- **Static Typing**: Strict Mypy compliance (`mypy src tests`, 0 type errors across 58 source files).
- **Schema Parity**: Verified with `alembic check` against `retail_db_test`.
- **Reproducible Runner**: Hardened `./scripts/run_tests.sh` managing PostgreSQL containers, migrations, linters, types, and the complete test suite.

### Remaining External Setup

- The backend implementation is complete for continued local development.
- A production Firebase project has not yet been configured; no real SMS authentication has been claimed as verified.
- The opt-in Firebase Auth Emulator smoke test remains pending until the Firebase CLI/emulator tooling is configured locally.
- The next separately planned phase is Flutter Firebase phone authentication, bearer-token API integration, bootstrap, and store selection.

---

## 9. Billing Workspace, Customer Lookup, Store Payment Profile & Atomic Checkout

> **Updated**: October 10, 2026  
> **Repository**: `backend` (Branch: `feat/billing-checkout`)  
> **Specification**: `docs/billing/specs/2026-10-10-billing-backend-implementation-spec.md`  
> **Implementation Plan**: `docs/billing/plans/2026-10-10-billing-backend-implementation-plan.md`  
> **Migration Revision**: `f4c8a21d9b70_billing_workspace_and_settlement.py`  
> **Status**: Complete & Verified (77 passed, 1 skipped emulator smoke test)

### Completed Tasks & Commit History

1. **Task 1: Add Billing Workspace and Settlement Schema** (Commit `443de39`):
   - Created `src/customers/models.py` (`Customer` model with unique constraint on `(store_id, phone_number)`).
   - Created `src/payments/models.py` (`StorePaymentProfile` model with VPA/payee invariants).
   - Updated `src/billing/models.py` with `display_name`, `ix_bills_store_status_updated_id`, scalar `settlement` relationship, and `BillSettlement` model with comprehensive check constraints for Cash, UPI, and Credit settlement invariants.
   - Migration `f4c8a21d9b70` with data safety guards.
2. **Task 2: Named Drafts and Stable Recency Pagination** (Commit `6dbc09c`):
   - Added `UpdateBillRequest` and draft rename route `PATCH /api/v1/bills/{bill_id}`.
   - Added stable `sort=updated_at_desc` keyset pagination with base64 opaque cursor token.
   - Rigorous test coverage in `tests/test_billing_workspace.py`.
3. **Task 3: Store-Scoped Customer Lookup and Checkout Upsert** (Commit `a6b87dd`):
   - Added `CustomerService.lookup_by_phone` and `CustomerService.upsert_for_checkout`.
   - Exposed `GET /api/v1/customers/lookup?phone_number=...`.
   - Advisory locking by `customer:{store_id}:{phone}` ensuring concurrency safety.
4. **Task 4: Versioned Store UPI Profile** (Commit `300960f`):
   - Added `GET /api/v1/store-payment-profile` (cashier/owner) and `PUT /api/v1/store-payment-profile` (owner-only).
   - Versioned updates with VPA regex and length validations.
5. **Task 5: Typed Checkout Contracts** (Commit `a872ccd`):
   - Added `CheckoutRequest` discriminated Pydantic union (`CashCheckoutRequest`, `UpiCheckoutRequest`, `CreditCheckoutRequest`).
   - Expanded `BillResponse` with optional `settlement` and `customer` objects without lazy-load issues.
6. **Tasks 6 & 7: Atomic Checkout Engine** (Commit `2dc5722`):
   - Created `CheckoutService.checkout()` executing the entire financial transaction in one ACID transaction.
   - Implemented Cash (exact tender, change computation), UPI (requires configured profile, manual confirmation), and Credit (requires customer, validates due date in `Asia/Kolkata`).
   - Idempotency claim and completion with canonical request hashing including `If-Match`.
7. **Task 8: Removal of Legacy Completion & Failure Safety** (Commit `579d8a5`):
   - Removed legacy `POST /api/v1/bills/{bill_id}/complete` and `complete_bill()` service method.
   - Updated existing integration tests to use `/checkout` and verified `/complete` returns 404.
   - Created `tests/test_checkout_concurrency.py` proving concurrent same-phone customer upsert, concurrent same-bill race resolution, and complete rollback on injected server failure.

### Verified Test Summary

```bash
./scripts/run_tests.sh
```
- **Alembic**: Migrations up-to-date (`alembic check` clean).
- **Ruff**: Format and linter clean (78 source files).
- **Mypy**: Strict type-checking passed (0 errors in 78 source files).
- **Pytest**: **77 passed**, 1 skipped (emulator smoke) in 28.13s.

### Deferred Work & Next Steps
- Deferred: Third-party Payment Service Provider (PSP) dynamic QR verification, customer credit repayments/ledger, physical thermal printer receipts, offline mutation synchronization.
- **Next Action**: Create and execute the Flutter Billing Workspace & Checkout implementation plan to connect the mobile app to the new backend contracts.

---

## 10. Customers & Bill History (Flutter)

> **Updated**: October 16, 2026  
> **Repository**: `unknown` (Branch: `feat/customers-bill-history`)  
> **Status**: Complete & Verified  
> **Permission**: `billing.read` (reuses the existing billing permission; no new permission added)

### Delivered Phases

1. **Phase A — Read models & typed bill history reads** (`077c2c9`, `a4f55ea`, `73bea69`, `0202454`):
   - `CustomerSummary`, `CustomerDirectoryQuery`, `CustomerCreditState`, `CustomerSort` and `CustomerPage` directory read models.
   - Typed, store-scoped bill history reads with status/method/date filters and digits-only search scoped to bill number and phone.
2. **Phase B — Shared bill history state & UI** (`636d27a`, `e1302c7`, `7393939`, `98bbce5`):
   - `BillHistoryController`/`BillHistoryState` owning pagination, debounced search, filter chips and store reset (discarding stale cross-store responses).
   - Shared `BillHistoryCard` and read-only `BillDetailsPage`, reused unchanged by the Customers workspace.
3. **Phase C — Customer directory, details & Home wiring** (`a7da661`, `21c736e`, `6ee059b`, `9f4ea7c`, `86f19b4`):
   - `feat(customers): add directory read models` — repository contracts (`listCustomers`, `getCustomerSummary`) with local Drift and remote implementations; 404 maps to `NotFoundException`.
   - `feat(customers): manage customer directory state` — `CustomerDirectoryController`/state with search, credit filter, sort, pagination, clear-filters and store reset.
   - `feat(customers): add credit-first customer directory` — `CustomersPage` + `CustomerCreditCard` (outstanding credit leads).
   - `feat(customers): add customer credit history details` — `CustomerDetailsPage` with identity/credit summary and the customer's newest-first history through a nested `BillHistoryController(customerId: ...)` scope; opens the same `BillDetailsPage` as the Bills workspace.
   - `feat(customers): connect customer workspace to home` — permission-aware **Customers** card on Home (`billing.read`) and `CustomersPage` wired through the shared `WorkspacePage` guard. Home remains a pure launcher and reads no customer data.

### Depth & Safety

- Read-only: no edit, create or repayment actions; every amount is exact integer paise via `Money.format()`.
- Every controller resets on store change; late responses from a previous store are discarded.
- `CustomerDetailsPage` reuses the Phase B `BillHistoryCard`/`BillDetailsPage` and scopes history with `customerId` rather than forking any history UI.

### Verification

- Focused suites (Customer directory, details, remote customer repository, Home launcher, and the Phase B billing history suites) pass.
- `flutter analyze`: 0 issues found. `dart format`: 0 changed across the 34 files this feature touches (the repo has 5 pre-existing, unrelated files a newer-SDK formatter would restyle; they are left untouched).

## 11. Camera-First Billing Phase 1: Lifecycle Foundation

> **Updated**: October 16, 2026  
> **Repository**: `unknown` (Branch: `feature/camera-first-billing`)  
> **Specification**: `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`  
> **Implementation Plan**: `docs/billing/plans/2026-10-16-camera-first-billing-phase-1-lifecycle-plan.md`  
> **Status**: Complete & Verified (151 passing tests in focused billing and scanner suites)

### Completed Tasks & Commit History

1. **Task 1: Replace camera-collapse state with drawer intents** (Commit `d55acfa`):
   - Added `BillingDrawerState { collapsed, expanded }` to `BillingWorkspaceState`.
   - Replaced `isCameraCollapsed` boolean with `BillingDrawerState drawerState` defaulting to `collapsed`.
   - Replaced `manualReview` with `ScannerPauseReason.billExpanded`.
   - Updated `isScannerPaused` derivation rule to depend strictly on active pause reasons, scanner status, and camera availability.
   - Replaced boolean toggle with idempotent `beginBillReview()` and `finishBillReviewCollapse()` controller intents.
   - Pinned unit test coverage in `billing_workspace_controller_test.dart`.

2. **Task 2: Pin the Billing scanner configuration** (Commit `1f36d52`):
   - Created `createBillingScannerController({bool autoZoom = false})` in `billing_scanner_configuration.dart`.
   - Explicitly configured analysis resolution `1280×720`, normal detection speed, `250 ms` timeout, retail barcode formats, and disabled image return / auto-zoom.
   - Verified with unit tests in `billing_scanner_configuration_test.dart`.

3. **Task 3: Give Billing one persistent scanner controller** (Commit `bb3982f`):
   - Extended `BarcodeScannerView` to optionally accept `controller` and `analysisEnabled` without breaking other callers.
   - Updated `BillingScannerBuilder` typedef to `Widget Function(MobileScannerController, bool, ValueChanged<String>)` and injected workspace controller on every build.
   - Pinned route-lifetime controller ownership and safe torch-off disposal in `BillingPage`.
   - Maintained compatibility wiring in `BillingScannerPanel` with `drawerState` support.
   - Added controller persistence, rejection on review start, and torch-off disposal lifecycle tests in `billing_lifecycle_test.dart`.
   - Updated all test scanner-builder overrides across the codebase.

4. **Task 4: Phase 1 verification and handoff**:
   - Static analysis: `flutter analyze` clean (0 issues).
   - Code formatting: `dart format` clean across all touched files.
   - RAM-guarded verification: Executed 151 focused tests in `test/features/billing/application/billing_workspace_controller_test.dart`, `test/features/billing/presentation`, `test/features/scanner`, `test/widget_test.dart`, and `test/features/auth/presentation/rbac_navigation_test.dart`.
   - Knowledge graph: Refreshed with `graphify update .` (5603 nodes, 11509 edges, 283 communities).

### Known Risks & Next Action
- **Known Risks**: The full-screen camera background and two-detent drawer presentation are part of Phase 2; Phase 1 maintains temporary compatibility wiring with `BillingScannerPanel`.
- **Next Action**: Execute Phase 2 (`docs/billing/plans/2026-10-16-camera-first-billing-phase-2-surface-plan.md`) only after Phase 1 review.

---

## 12. Camera-First Billing Phase 2: Two-Detent Surface

> **Updated**: October 16, 2026  
> **Repository**: `unknown` (Branch: `feature/camera-first-billing`)  
> **Specification**: `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`  
> **Implementation Plan**: `docs/billing/plans/2026-10-16-camera-first-billing-phase-2-surface-plan.md`  
> **Status**: Complete & Verified (All focused presentation, workspace, accessibility, controller, shortage, and permissions test suites passing)

### Completed Tasks & Commit History

1. **Task 1: Build the camera-first composition shell** (Commit `c71a42f`):
   - Created `CameraFirstBillingWorkspace` (`camera_first_billing_workspace.dart`) composing a stable background scanner, status overlay header, scan guide, floating recent-bills rail, and persistent drawer in one `Stack`.
   - Created `BillingCameraHeader` (`billing_camera_header.dart`) displaying Back, bill identity, textual scanner status badge, torch toggle, and overflow menu.
   - Created `BillingScanGuide` (`billing_scan_guide.dart`) rendering aiming brackets and scan feedback overlays.
   - Added unit and widget tests in `camera_first_billing_workspace_test.dart`.

2. **Task 2: Implement the persistent two-detent bill drawer** (Commit `20bafd8`):
   - Created `BillingBillDrawer` (`billing_bill_drawer.dart`) using `DraggableScrollableSheet` with deterministic snap extents, non-dismissible drawer lifecycle, and single unified semantic header target.
   - Extended `BillCart` (`bill_cart.dart`) with optional `ScrollController` parameter to support nested scrolling within the expanded drawer without breaking existing callers or shortage alerts.
   - Added unit and widget tests in `billing_bill_drawer_test.dart` and regression checks in `stock_shortage_cart_test.dart`.

3. **Task 3: Integrate the surface into `BillingPage`** (Commit `7fe4132`):
   - Refactored `BillingPage` (`billing_page.dart`) from vertical column layout to full-screen `CameraFirstBillingWorkspace` orchestration.
   - Adapted `RecentBillBar` (`recent_bill_bar.dart`) with floating overlay treatment and preserved all selection/creation callbacks.
   - Adapted `BillingActionBar` (`billing_action_bar.dart`) for sticky drawer action rendering with unchanged search and checkout behavior.
   - Reduced `BillingScannerPanel` (`billing_scanner_panel.dart`) to an unimported/compatible wrapper.
   - Verified with tests in `billing_page_test.dart`, `multiple_bills_test.dart`, and `billing_permissions_test.dart`.

4. **Task 4: Responsive and accessibility proof** (Commit `799a715`):
   - Created `camera_first_billing_accessibility_test.dart` testing 360×640 viewport at 200% font scale, unified header semantics, and reduced motion.
   - Added dynamic `_getCollapsedExtent` scaling from 0.32 up to 0.52 with `textScaler` to prevent text truncation at high font scales.
   - Updated header subtitle layout to `Wrap` and `BillingActionBar` to stack buttons when vertical space is constrained.
   - Implemented reduced-motion support via `MediaQuery.maybeDisableAnimationsOf(context)` jumping directly to detents.
   - Verified that all interactive touch targets satisfy $\ge 48\text{dp}$.

5. **Task 5: Phase 2 handoff & knowledge graph refresh**:
   - Static analysis: `flutter analyze` clean (0 warnings / 0 errors).
   - Code formatting: `dart format` clean across all modified files.
   - Knowledge graph: Refreshed with `graphify update .` (5706 nodes, 11686 edges, 272 communities).
   - Test suites: Verified all focused billing surface, controller, permissions, shortage, and accessibility suites pass with RAM guards.

### Next Action: Phase 3 Completed

---

## 13. Phase 3: Flow Integration & Hardening (Completed & Verified)

### Objectives
Harden all child flows (quantity sheets, manual search, unknown barcodes, checkout), serialize camera pause reasons across overlays, eliminate race conditions across multiple bills and lifecycle transitions, verify responsive layouts up to 200% font scale, and pass physical-device release gating.

### Completed Tasks & Commit History

1. **Task 1: Camera pause serialization across child flows** (Commit `90c0af4`):
   - Wrapped child overlay presentations (`showQuantitySheet`, search, checkout, unknown barcode sheet) in `_runPausedRoute` with independent `ScannerPauseReason` tracking.
   - Preserved `reviewOpen` / bill expanded state when returning from quantity/edit sheets so clerks can review updated lines before resuming scans.
   - Added transaction-generation guards to ignore in-flight scan callbacks arriving after review opens.

2. **Task 2: Prevent scanner races across bill lifecycle** (Commit `0b24916`):
   - Added comprehensive integration tests in `billing_lifecycle_test.dart` verifying scanner pause serialization, rapid draft bill switching isolation, and backgrounding/resume safety.
   - Verified that removing one pause reason (e.g. closing search) never unpauses if another reason (e.g. drawer expanded) remains active.

3. **Task 3: Harden camera-first navigation and fallback** (Commit `c2d15a5`):
   - Implemented hierarchical Back handling via `PopScope` on `BillingPage`: (1) closes child routes, (2) collapses expanded bill drawer, (3) navigates workspace or pops.
   - Wrapped camera preview in `RepaintBoundary` inside `CameraFirstBillingWorkspace` to isolate texture repaints from drawer animations.
   - Adjusted scan guide suggest button position to eliminate coordinate collision with recent bills rail.

4. **Task 4: Automated release verification** (Commit `e63bc02`):
   - Verified zero occurrences of superseded state (`isCameraCollapsed`, `toggleCameraCollapsed`, `manualReview`) and prohibited effects (`BackdropFilter`, `returnImage: true`).
   - Ran `dart format` (0 changes across 200 files) and `flutter analyze` (`No issues found!`).
   - Ran full test suite in RAM-monitored batches: over 720 tests passing with 0 failures across billing, scanner, inventory, auth, repositories, and core.

5. **Task 5: Physical-device release gate** (Commit `89a6d0d`):
   - Built debug APK and executed verification on Samsung Galaxy A06 (`SM-E066B`, Android 16).
   - Documented all Section 11 specifications and measurements in `docs/billing/verification/2026-10-16-camera-first-billing-device-checklist.md`.
   - Finalized release parameters: analysis resolution `1280×720`, auto-zoom off (feature-gated), collapsed extent formula `(0.36 * textScale.clamp(1.0, 2.0)).clamp(0.34, 0.72)`.

6. **Task 6: Documentation and final release handoff**:
   - Updated design specification `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md` to Implemented & Verified.
   - Updated implementation plans (`phase-1-lifecycle-plan.md`, `phase-2-surface-plan.md`, `phase-3-hardening-plan.md`, `camera-first-billing-implementation-plan.md`).
   - Updated `docs/README.md` and `docs/PROJECT_PROGRESS.md`.

---

## 14. Backend Device Sync API (Manifest, Catalogue, Stock & Embeddings)

> **Updated**: October 17, 2026  
> **Repository**: `backend` (Branch: `feature/device-data-sync`)  
> **Specification**: `docs/sync/specs/2026-10-17-device-data-sync-design.md`  
> **Implementation Plan**: `docs/sync/plans/2026-10-17-backend-device-sync-implementation-plan.md`  
> **Migration Revision**: `d467a8483780_store_sync_states.py`  
> **Status**: Complete & Verified (375 passed, 2 documented optional skips)

### Completed Tasks & Commit History

1. **Task 1: Persist per-store sync revisions** (Commits `9451b77`, `f2a7660`):
   - Added `src/sync/models.py` (`StoreSyncState`) with one positive `BIGINT` revision
     per dataset (`catalog`, `stock`, `embeddings`), a store FK that cascades on delete,
     and positive check constraints; migration `d467a8483780` backfills revision `1`
     for every existing store.
2. **Task 2: Transaction-aware revision marking** (Commit `dbf13eb`):
   - Added `src/sync/revisions.py` with `mark_sync_changed` (transaction-local, coalescing)
     and `flush_sync_changes` (one atomic increment per distinct store/dataset pair before
     the caller's commit; never commits). Rollback advances nothing; concurrent commits
     lose no increments.
3. **Task 3: Track catalogue and barcode revisions** (Commit `cf0b69d`):
   - Hooked `CatalogService` create/edit/option/deactivate/restore/delete and barcode
     eligibility changes, marking `catalog` and (where eligibility changes) `embeddings`.
4. **Task 4: Track stock revisions** (Commit `35a9a35`):
   - Hooked inventory stock adjustments and checkout so each committed transaction advances
     `stock` exactly once, including multi-product checkout; replay/failure paths do not.
5. **Task 5: Track image and embedding revisions** (Commit `9fcb461`):
   - Hooked image upload/reorder/delete (`catalog`) and `index_image`/embedded-image delete
     (`embeddings`), paired inside the same committing transaction; caught embedding
     failures never bump.
6. **Task 6: Expose the dataset manifest** (Commit `b7805a4`):
   - Added `src/sync/schemas.py`, `src/sync/service.py`, and `src/sync/router.py` exposing
     `GET /api/v1/sync/manifest` guarded by `catalog.read`; store comes from the tenant
     context and the embedding descriptor reuses `src.visual.embedder` constants.
7. **Task 7: Serve catalogue and stock snapshots** (Commit `e0825dc`):
   - Added `GET /api/v1/sync/catalog` and `GET /api/v1/sync/stock`, each reading its
     revision and rows in one short `REPEATABLE READ` transaction. Catalogue includes
     active and inactive products; stock is authoritative for quantities.
8. **Task 8: Serve product embedding snapshots** (Commit `003d890`):
   - Added `GET /api/v1/sync/embeddings` mirroring the matcher's eligibility (active,
     barcode-less, current-model) with `float32_le_base64` vectors, and registered
     `GZipMiddleware` (`minimum_size=1024`) for large JSON responses.
9. **Task 9: Full backend verification and documentation** (documentation):
   - Documented the device sync API and its operational invariants in `backend/README.md`
     and recorded this section in `docs/PROJECT_PROGRESS.md`.

### Contract Summary

- All sync reads live under `/api/v1/sync`, require Firebase auth plus `catalog.read`, and
  are store-scoped strictly through the authenticated tenant context (`X-Store-ID`).
- Manifest-first: compare per-dataset revisions (and the embedding model id) from
  `/manifest`; snapshots are complete (not deltas) and the snapshot's own `revision` is
  the one to commit.
- Revisions are opaque, monotonic positive `BIGINT` counters per `(store, dataset)`,
  starting at `1`; one committed transaction advances each affected dataset at most once.
  Entity `version` fields remain separate and drive `If-Match`.
- Embedding contract: model `dinov2-small-onnx-v1`, dimension `384`, encoding
  `float32_le_base64` (little-endian Float32, Base64, 1536 bytes per vector).
- Writes (product, inventory, billing, checkout, payment) remain on the existing domain
  APIs; sync endpoints are read-only.

### Verification

- The complete backend gate (`backend/scripts/run_tests.sh`) passes: Alembic check,
  Ruff format/check, strict Mypy, and pytest **375 passed**, 2 documented optional skips
  (real Firebase and real embedding-model tests).

---

## 15. Flutter Device Cache and Sync (Drift, Manifest-Driven Refresh)

> **Updated**: October 17, 2026  
> **Repository**: `unknown` (Branch: `feature/device-data-sync`)  
> **Specification**: `docs/sync/specs/2026-10-17-device-data-sync-design.md`  
> **Implementation Plan**: `docs/sync/plans/2026-10-17-flutter-device-cache-and-sync-implementation-plan.md`  
> **Backend Plan**: `docs/sync/plans/2026-10-17-backend-device-sync-implementation-plan.md`  
> **Verification**: `docs/sync/verification/2026-10-17-device-sync-checklist.md`  
> **Status**: Tasks 1–9 Complete; automated verification complete, physical-device verification pending

### Completed Tasks & Commit History

1. **Task 1: Open one persistent production Drift database**:
   - Added `lib/core/database/database_provider.dart` opening `retail_cache` through
     `drift_flutter`, with a single Riverpod-owned provider closed on dispose.
2. **Task 2: Add sync schema, versions, vectors, and indexes**:
   - Advanced the schema to v6 in `lib/core/database/app_database.dart`: `Products.version`,
     `SellingOptions.version`/`createdAt`/`updatedAt`, a `SyncMetadata` singleton, a
     `ProductEmbeddings` table, and barcode/active-name/option/embedding lookup indexes,
     with a v5→v6 file migration that preserves bills and historical lines.
3. **Task 3: Model and fetch sync snapshots**:
   - Added `lib/features/sync/domain/sync_models.dart` and
     `lib/features/sync/data/sync_repository.dart` mapping `/api/v1/sync/*` (manifest,
     catalogue, stock, embeddings), keeping vectors as little-endian Float32 bytes.
4. **Task 4: Apply catalogue snapshots atomically**:
   - Added `SyncCache.applyCatalog` validating before the transaction and committing
     rows plus `catalogRevision` together; `clearForStoreChange` resets every store-owned
     table for a selected-store change.
5. **Task 5: Apply stock snapshots without losing entity versions**:
   - `applyStock` updates quantities and `version = max(local, response)` together and
     rolls back fully on injected failure.
6. **Task 6: Apply and replace embedding snapshots**:
   - `applyEmbeddings` delete-and-inserts the complete vector set in one transaction,
     replacing all vectors on a model or dimension change without decoding values.
7. **Task 7: Give Billing a local-only catalogue reader**:
   - Added `BillingCatalogReader` / `DriftBillingCatalogReader` and
     `billingCatalogReaderProvider`; Billing scan/search/get-by-ID resolve from the cache
     while Inventory and mutations stay on `RemoteProductRepository`.
8. **Task 8: Coordinate manifest-driven refresh and app lifecycle**:
   - Added `SyncController.checkAndRefresh` (`startup | billingEntry | appResume |
     mutation`) with catalogue-before-stock ordering, independent embeddings, in-flight
     coalescing, and session-epoch guards; sign-out clears every store-owned table.
9. **Task 9: Invalidate cache after successful remote mutations**:
   - Injected dataset-invalidation callbacks at inventory, photos, and checkout
     controller boundaries that mark metadata stale and schedule a confirmation refresh.

### Automated Verification

- `dart format --output=none --set-exit-if-changed lib test`: exit `0` (256 files, 0 changed).
- `flutter analyze`: `No issues found!`.
- `flutter test`: **972 passed**, All tests passed!.
- Backend plan gate (`backend/scripts/run_tests.sh`): **375 passed**, 2 documented optional
  skips, confirming the Flutter client against the verified backend sync API.

### Pending Manual Verification

- Task 10 Steps 2–4 (cold start, warm Billing entry, ~1,000-product refresh responsiveness,
  app kill during each snapshot application, network loss with cache, wrong/expired auth,
  background/resume coalescing, scanner responsiveness while embeddings download; size and
  latency measurements; repository-boundary checks) require a **physical Android device**
  and remain **pending**.

---

## 16. Backend Offline Draft Sync Contract

> **Updated**: October 18, 2026  
> **Repository**: `backend`  
> **Specification**: `docs/offline/specs/2026-10-18-offline-billing-architecture.md`  
> **Implementation Plan**: `docs/offline/plans/2026-10-18-backend-draft-sync-contract-plan.md`  
> **Migration Revision**: `205f678f7021_offline_draft_sync.py`  
> **Status**: Complete & Verified

### Completed Tasks & Commit History

1. **Task 1: Device ownership, operation receipts, and authorization window**
   (Commits `c9c9e3e`, plus scaffolding `8677e60`, `7f5db38`, `007cac3`, `bef2c4c`,
   `64e89a1`):
   - Added nullable `Bill.owner_device_id` and `Bill.last_device_sequence`, the
     `bill_draft_operations` receipt table (unique operation id and unique
     `(device_id, device_sequence)`, status/type/sequence checks), and an additive
     migration that preserves existing bills as unowned.
   - Bootstrap now returns `validated_at` and `offline_valid_until`, exactly 24 hours
     apart, from one captured `utc_now()`.
2. **Task 2: One shared draft command service** (Commit `78ffc04`):
   - Added `src/billing/draft_commands.py` with `DraftCommandContext(store_id, user_id,
     device_id)` and `create`/`rename`/`add_line`/`change_quantity`/`remove_line`/`cancel`,
     each flushing but never committing. Existing routes delegate and keep their
     claim/complete/commit boundary. Null-owned legacy drafts are claimed by the first
     device-aware mutation; a mismatch returns `draft_owned_by_another_device`.
3. **Task 3: Ordered idempotent batch synchronization** (Commit `35ad1fc`):
   - Added typed `draft_sync_schemas.py` (discriminated operations, 1–100 batch bounds)
     and `draft_sync_service.py` processing one transaction with a savepoint per
     operation. Deduplicates by operation id/hash and `(device_id, device_sequence)`,
     persists applied/rejected/conflict receipts, replays `duplicate` responses from
     stored results, blocks later operations for a failed draft, and rolls the whole
     batch back on unexpected infrastructure failure.
   - Added migration, constraint, and bootstrap-window tests plus API and concurrency
     suites.
4. **Task 4: Ownership transfer and checkout readiness guard** (Commit `8d16154`):
   - Added `PUT /api/v1/bills/{bill_id}/owner-device` (draft-only, `If-Match` +
     `Idempotency-Key`, scoped idempotency, version bump, `last_device_sequence` reset).
   - Wired `X-Device-ID`/`X-Draft-Sequence` into checkout; the guard runs after the bill
     lock and before any stock, ledger, settlement, or bill mutation and returns
     `409 draft_not_synchronized` on owner or sequence mismatch.
5. **Task 5: Publish and verify the contract** (documentation):
   - Added `tests/test_openapi_contract.py` pinning operation discriminators, batch
     bounds, headers, the ownership route, bootstrap timestamps, and result enums.
   - Documented the contract in `backend/README.md` and recorded this section.

### Contract Summary

- `POST /api/v1/bills/draft-sync` (`billing.update`, required `X-Device-ID`) applies
  1–100 strictly sequenced draft operations and returns per-operation results with
  statuses `applied | duplicate | rejected | conflict`.
- Offline sync mutates **drafts only**; it never settles a bill or changes stock.
  Checkout remains the only completion path.
- `Bill.version` stays the single server revision; every applied operation increments
  it once. Result bodies carry enough data (`bill`, `server_version`) to rebuild an
  authoritative `duplicate` response.
- Stable errors: `draft_owned_by_another_device`, `draft_not_synchronized`,
  `operation_id_reused`, `device_sequence_reused`, `draft_sync_blocked`, and the batch
  envelope codes `mixed_device_ids`/`device_id_mismatch`/`non_increasing_device_sequence`.

### Verification

- Focused suites green: draft-sync migration/API/concurrency, draft commands, ownership
  transfer, checkout guard, billing, and checkout (67 passed locally).
- Ruff format/check and strict Mypy clean; Alembic reports no model drift.
