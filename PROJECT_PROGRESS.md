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

> **Generated**: October 7, 2026  
> **Repository**: `backend` (Standalone backend service)  
> **Stack**: Python 3.13.3, FastAPI, SQLAlchemy 2 Async, Alembic, PostgreSQL 17 (Docker host port 5434), Pydantic 2, Pwdlib (Argon2id), PyJWT

### Implemented Architecture & Capabilities

1. **Scaffolding & Infrastructure (Milestone 1)**:
   - Python 3.13 isolated virtual environment managed via `uv`.
   - PostgreSQL 17 containerized on port 5434 (`retail-backend-db`).
   - Shared configuration with Pydantic Settings, async SQLAlchemy engine, and Alembic migrations.
   - Observability middleware (`X-Request-ID`) and health probes (`/health/live`, `/health/ready`).
   - Exact integer paise pricing arithmetic (`price_for_base_quantity`) parity-tested with Flutter mobile calculations.
   - Production-safe environment guards preventing wildcard CORS and requiring `FIREBASE_PROJECT_ID` in production.

2. **Firebase Phone Identity & Scoped Membership (Milestone 1)**:
   - Migrated identity from local password/device-session tables to Firebase Phone Authentication Bearer tokens.
   - Pluggable `FirebaseTokenVerifier` protocol with production `AdminSdkTokenVerifier` and local deterministic `FakeFirebaseTokenVerifier` (`fake-token:<uid>:<phone>`).
   - Account bootstrap endpoint `POST /api/v1/auth/bootstrap` creating users, default stores, and `owner` memberships.
   - Endpoint `GET /api/v1/auth/me` returning active profile and store memberships.
   - Dynamic phone number synchronization with conflict detection (409 `phone_number_conflict`).
   - Multi-tenant isolation enforced via `X-Store-ID` header (400 `invalid_store_context` if missing/malformed, 404 `store_not_found` if store does not exist or user lacks membership).

3. **Universal Mutation Safety & Idempotency Engine**:
   - Mandatory `Idempotency-Key` (UUID) across all mutating HTTP endpoints (400 `idempotency_key_required` / `invalid_idempotency_key`).
   - Scoped idempotency engine (`ScopedIdempotency`) with canonical request hashing:
     - `firebase_user` scope for pre-membership bootstrap operations.
     - `store_user` (`{store_id}:{user_id}`) scope for tenant mutations.
   - Mandatory `If-Match` version precondition headers on resource updates (428 `precondition_required`, 400 `invalid_if_match`, 409 `version_conflict`).

4. **Catalog & Inventory Ledger (Milestone 2)**:
   - Store-scoped unique barcodes with support for multiple selling options per product.
   - Optimistic concurrency control via `If-Match: "{version}"` ETags on product updates.
   - Immutable inventory ledger (`opening`, `addition`, `correction`, `sale`, `import`) with row-level locking (`SELECT ... FOR UPDATE`).
   - Balance cached in `products.stock_base_quantity` transactionally maintained in PostgreSQL.

5. **Billing & Atomic Checkout (Milestone 3)**:
   - Server-allocated store-scoped sequential bill numbers.
   - Complete draft bill lifecycle: adding lines, updating quantities, draft cancellation.
   - Historical line snapshots: product name and selling option unit price frozen at addition time.
   - Atomic checkout service:
     - Locks bill row with `SELECT ... FOR UPDATE`.
     - Locks product rows in **ascending UUID order** to guarantee deadlock freedom.
     - Validates stock availability; rolls back atomically on insufficient stock with 409 `insufficient_stock`.
     - Appends sale ledger entries, decrements cached stock balances, and marks bill completed.
   - Concurrency tests verifying parallel competing checkouts cannot oversell and multiple product checkouts cannot deadlock.

6. **One-Time Mobile Drift Snapshot Ingestion (Milestone 4)**:
   - Atomic ingestion endpoint `POST /api/v1/imports/mobile-snapshot` with scoped idempotency.
   - Validates target store emptiness (409 `store_not_empty` on populated stores).
   - Recomputes and validates entire payload: products, options, stock ledger deltas, bills, and bill line totals.
   - Inserts all entities retaining original mobile client UUIDs in a single ACID transaction.

### Test & Code Health Verification

- **Automated Tests**: **25 passing tests** across 10 test suites covering Firebase identity, bootstrap, phone sync, tenant isolation, preconditions (428), idempotency keys, config safety, catalog, inventory ledger, billing lifecycle, concurrency deadlock freedom, overselling prevention, and mobile snapshot import.
- **Linter & Formatter**: Clean execution with Ruff (`ruff check src tests` and `ruff format src tests`).
- **Static Typing**: Clean execution with Mypy (`mypy src`, 0 type errors across 38 source files).
- **Reproducible Runner**: Added `backend/scripts/run_tests.sh` to execute the full quality pipeline in isolated environment.
