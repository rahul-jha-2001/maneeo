# Flutter Offline Draft Workflow Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Billing read and mutate drafts locally first, synchronize them safely when online, and keep checkout strictly online and synchronized.

**Architecture:** A local-first repository becomes the only draft boundary used by Billing controllers. It writes typed commands into the atomic Drift projection/outbox, while a separate coordinator validates the session, pushes stable operations, pulls server drafts, and then invokes the existing reference-data sync.

**Tech Stack:** Flutter, Dart 3.13, Riverpod 3, Drift 2.35, `http`, Flutter test.

**Spec:** `docs/offline/specs/2026-10-18-offline-billing-architecture.md`

**Prerequisites:** Backend draft-sync plan Tasks 1–4 and Flutter storage-foundation plan Tasks 1–3.

## Global Constraints

- Billing reads drafts from Drift only.
- Every supported draft edit succeeds without an HTTP request when cached authorization is writable.
- Checkout, payment, customers, inventory writes, and product writes remain remote-only.
- Push precedes server-draft pull; server pull never overwrites a draft with pending/blocked operations.
- Stable operation IDs and sequences are reused after every uncertain failure.
- Backend acknowledgement, never connectivity state, marks work synchronized.
- Prices and stock shown offline are cached estimates; backend validation remains final.
- Do not introduce a second in-memory authoritative draft state.

## Review Focus

- Rapid scans while offline must produce ordered durable operations without dropping or doubling quantities; Tasks 1 and 3 own this test.
- A server draft pull must not overwrite newer local pending work; Task 2 owns this test.
- Checkout pressed during an uncertain upload must remain blocked and must not create a second checkout request; Task 3 owns this test.
- A price changed on the server must update the synchronized total and notify the cashier; Tasks 2 and 4 own this test.
- Process restart must restore the same active/multiple drafts and pending status; Tasks 1 and 4 own this test.

---

## File Structure

| File | Responsibility |
|---|---|
| `store/app/lib/features/billing/data/local_first_billing_repository.dart` | Existing BillingRepository contract backed by Drift for drafts and remote checkout for completion |
| `store/app/lib/features/offline/data/draft_sync_repository.dart` | Batch-sync HTTP mapping and ownership transfer |
| `store/app/lib/features/offline/application/draft_sync_controller.dart` | Validation, push/ack, pull, coalescing, retry, and reference-sync ordering |
| `store/app/lib/features/billing/domain/bill.dart` | Nullable server number and explicit draft synchronization metadata |
| `store/app/lib/features/billing/presentation/workspace/draft_sync_status.dart` | Compact Offline/Saving/Waiting/Synced/Needs-attention UI |

## Task 1: Replace Remote Draft Mutations with a Local-First Repository

**Files:**
- Modify: `store/app/lib/features/billing/domain/bill.dart`
- Create: `store/app/lib/features/billing/data/local_first_billing_repository.dart`
- Modify: `store/app/lib/features/billing/data/billing_repository.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Test: `store/app/test/features/billing/data/local_first_billing_repository_test.dart`

**Interfaces:**
- Produces: `Bill.number: int?`, `localOrdinal`, `serverVersion`, `projectedServerVersion`, `ownerDeviceId`, `lastDeviceSequence`, `syncState`, and optional `syncErrorCode`.
- Keeps: `Bill.version` as a temporary compatibility getter returning `projectedServerVersion` for local draft commands.
- Produces: `Stream<List<Bill>> watchDrafts()` and `Stream<Bill?> watchDraft(String billId)` on `BillingRepository`.
- Produces: `LocalFirstBillingRepository`, using `DraftOutboxStore` for draft methods and the remote repository only for online checkout/history.

- [ ] **Step 1: Write failing offline repository contract tests**

With an API client that always throws, assert create, rename, add, quantity change, remove, cancel, list, get, and watch work from Drift; every mutation creates one operation. Assert checkout still calls the remote adapter and fails offline without changing local status.

- [ ] **Step 2: Write failing restart and multiple-draft tests**

Create and edit three drafts, close/reopen the file database, and assert local ordinals, active data, ordering, line snapshots, projected versions, and pending states survive.

- [ ] **Step 3: Implement domain mapping and repository**

Map local rows to the existing Bill aggregate, centralize display labels (`displayName`, then server number, then local ordinal), and remove direct `RemoteBillingRepository` wiring from Billing providers. Keep bill history remote until completed-bill synchronization is separately designed.

- [ ] **Step 4: Run focused repository/controller compatibility tests**

```bash
cd app
../.tooling/flutter/bin/flutter test test/features/billing/data/local_first_billing_repository_test.dart test/features/billing/application
```

Expected: local-first tests and existing Billing controller tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/billing store/app/lib/core/providers store/app/test/features/billing
git commit -m "feat(offline): make billing drafts local first"
```

## Task 2: Implement Push, Acknowledge, and Draft Pull

**Files:**
- Create: `store/app/lib/features/offline/data/draft_sync_repository.dart`
- Create: `store/app/lib/features/offline/application/draft_sync_controller.dart`
- Modify: `store/app/lib/features/offline/application/offline_providers.dart`
- Test: `store/app/test/features/offline/data/draft_sync_repository_test.dart`
- Test: `store/app/test/features/offline/application/draft_sync_controller_test.dart`

**Interfaces:**
- Produces: `Future<DraftSyncResponse> push(List<DraftOutboxOperation> operations)`.
- Produces: `Future<BillPage> listServerDrafts({String? cursor})` through the existing remote billing adapter.
- Produces: `Future<DraftSyncRunResult> synchronize({DraftSyncReason reason, String? billId})`.
- Produces: triggers `launch`, `resume`, `billingEntry`, `connectivityRestored`, `localMutation`, and `manualRetry`.

- [ ] **Step 1: Write failing JSON and error-mapping tests**

Pin every operation payload, maximum batch size, headers, all four result statuses, full bill mapping, redacted errors, timeout/network exceptions, and ownership transfer mapping.

- [ ] **Step 2: Write failing coordinator-order tests**

Assert bootstrap validation → pending push → acknowledgements → paginated draft pull → existing snapshot sync. Also assert one in-flight run, trigger coalescing, sequence order across bills, no pull overwrite of pending work, partial result application, and continuation from the first unacknowledged sequence.

- [ ] **Step 3: Implement repository and coordinator**

Before push, require successful online bootstrap and refresh cached authorization. Send at most 100 ordered rows, mark them `sending`, and atomically apply each returned result/full bill. On transport failure return rows to `pending`. Page every server draft and merge only clean local drafts, then invoke the existing sync controller.

- [ ] **Step 4: Verify sync tests**

Expected: deterministic fake-clock/fake-network tests PASS with no real Firebase or network dependency.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/offline store/app/test/features/offline
git commit -m "feat(offline): synchronize durable billing draft operations"
```

## Task 3: Gate Checkout on Successful Synchronization

**Files:**
- Modify: `store/app/lib/features/billing/data/remote_billing_repository.dart`
- Modify: `store/app/lib/features/billing/data/local_first_billing_repository.dart`
- Modify: `store/app/lib/features/billing/application/checkout_controller.dart`
- Modify: `store/app/lib/core/network/api_client.dart`
- Test: `store/app/test/features/billing/data/offline_checkout_guard_test.dart`
- Modify: `store/app/test/features/billing/presentation/checkout_flow_test.dart`

**Interfaces:**
- Consumes: `DraftSyncController.synchronize(reason: checkout, billId: ...)`.
- Produces: checkout headers `X-Device-ID` and `X-Draft-Sequence`.
- Produces: typed `DraftNotSynchronizedException` and `DraftOwnedByAnotherDeviceException`.

- [ ] **Step 1: Write failing preflight tests**

Assert no checkout HTTP call for offline, expired authorization, local-only number, pending/sending/blocked operations, owner mismatch, or failed preflight sync. Assert rapid double taps produce one sync and one checkout request.

- [ ] **Step 2: Write failing success/uncertain-response tests**

Assert synchronized checkout sends device/sequence/version headers and existing stable idempotency key. A lost checkout response retains the same checkout key, keeps the draft, and never treats it as completed until the server confirms.

- [ ] **Step 3: Implement preflight and remote guard mapping**

The local-first repository synchronizes the active bill, reloads it from Drift, rechecks clean/owned/numbered/current authorization, then delegates to the existing remote checkout. On success, persist the authoritative completed bill and trigger existing stock invalidation.

- [ ] **Step 4: Run checkout and billing regression tests**

Expected: new guard tests plus existing cash/UPI/credit/idempotency/stock-shortage tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/core/network store/app/lib/features/billing store/app/test/features/billing
git commit -m "feat(offline): require synchronized drafts before checkout"
```

## Task 4: Present Offline and Draft Synchronization States

**Files:**
- Create: `store/app/lib/features/billing/presentation/workspace/draft_sync_status.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/recent_bill_bar.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/all_bills_sheet.dart`
- Test: `store/app/test/features/billing/presentation/offline_billing_flow_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_page_test.dart`

**Interfaces:**
- Consumes: local draft streams, connectivity hint, authorization access, and sync-controller state.
- Produces: exact user states/copy from spec section 11 and manual `Retry sync`.

- [ ] **Step 1: Write failing UI-state tests**

Cover `Offline`, `Saving locally`, `Waiting to sync`, `Synced`, `Needs attention`, recovered bill label, nullable bill number, price-updated notice, cached-stock timestamp, checkout disabled reason, and expired-session read-only state.

- [ ] **Step 2: Implement compact status presentation**

Use one status component in the workspace header and one status marker per draft card. Avoid blocking modals for ordinary offline work. Keep camera/scanner available while the cached authorization is writable.

- [ ] **Step 3: Wire launch/resume/entry/retry triggers**

Trigger sync without awaiting it before rendering cached drafts. Dispose lifecycle subscriptions and ensure repeated resume/entry events coalesce in the coordinator.

- [ ] **Step 4: Run Billing presentation tests at constrained layouts**

Test 360x640 and 200% text scale, keyboard open, drawer collapsed/expanded, and offline status copy without overflow.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/billing/presentation store/app/test/features/billing/presentation
git commit -m "feat(offline): show durable draft sync state"
```

## Task 5: Make Inventory Explicitly Read-Only Offline

**Files:**
- Modify: `store/app/lib/features/inventory/presentation/inventory_page.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart`
- Modify: `store/app/lib/features/inventory/presentation/receive_stock_page.dart`
- Modify: `store/app/lib/features/inventory/presentation/stock_correction_sheet.dart`
- Test: `store/app/test/features/inventory/presentation/offline_inventory_test.dart`

**Interfaces:**
- Consumes: connectivity hint plus cached authorization state.
- Produces: cached product browse with disabled mutation entry points and exact copy `Internet is required to change inventory`.

- [ ] **Step 1: Write failing offline inventory tests**

Assert cached list/detail/stock/options remain visible; add/edit/deactivate/restore/receive/correct actions are disabled before navigation or repository calls; returning online restores normal permission-based controls.

- [ ] **Step 2: Implement one shared mutation guard**

Add a reusable guard at the action boundary rather than repeating network checks in every repository. Backend errors remain authoritative when the hint is wrong.

- [ ] **Step 3: Run the Flutter workflow verification gate**

```bash
cd app
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test test/features/offline test/features/billing test/features/inventory/presentation/offline_inventory_test.dart
git diff --check
```

Expected: format/analyzer clean and focused suites PASS.

- [ ] **Step 4: Commit**

```bash
git add store/app/lib/features/inventory store/app/test/features/inventory
git commit -m "feat(offline): keep inventory cached and read only"
```
