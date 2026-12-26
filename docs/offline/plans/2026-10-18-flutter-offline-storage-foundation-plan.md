# Flutter Offline Storage Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Drift safely persist one store's device identity, cached authorization, local billing projections, and immutable draft outbox.

**Architecture:** Extend the existing single persistent `retail_cache` database rather than introducing a second store. A narrow local persistence boundary owns device sequence allocation, local draft projection, operation append, and store/session erasure transactions.

**Tech Stack:** Flutter, Dart 3.13, Riverpod 3, Drift 2.35, SQLite, `uuid`, `connectivity_plus`, Flutter test.

**Spec:** `docs/offline/specs/2026-10-18-offline-billing-architecture.md`

**Backend prerequisite:** None for Tasks 1–3; Task 4 can use fake bootstrap/connectivity sources until the backend plan is available.

## Global Constraints

- Keep exactly one persistent application database named `retail_cache`.
- Store only one selected store; every store-owned row is explicitly stamped with `store_id`.
- Device sequence allocation, local projection mutation, and outbox append are atomic.
- An installation UUID is stable across sign-in/sign-out but may change after app-data deletion/reinstall.
- Cached authorization lasts exactly until the server-provided `offline_valid_until`; the device never extends it.
- Pending/blocked operations are never removed by age-based cleanup.
- Store change and sign-out clear store-owned rows and cached authorization in one transaction.
- Connectivity is a scheduling hint, never evidence that an API write succeeded.

## Review Focus

- A v6 database with existing bill history must migrate without corrupting line snapshots; Task 1 owns this test.
- A local mutation interrupted at any statement must persist both projection and operation or neither; Task 2 owns fault-injection tests.
- Concurrent operation creation must allocate unique increasing device sequences; Task 2 owns this test.
- A mismatched Firebase UID/store or expired authorization must never grant local write access; Task 3 owns these tests.
- Failed store clearing must leave the old store unreadable and must not partially expose the new store; Task 3 owns this test.

---

## File Structure

| File | Responsibility |
|---|---|
| `store/app/lib/core/database/app_database.dart` | Store-scoped schema and v6 migration |
| `store/app/lib/features/offline/data/device_identity_store.dart` | Singleton device UUID and monotonic sequence allocation |
| `store/app/lib/features/offline/data/offline_session_store.dart` | Cached membership/permission validity and store transition erasure |
| `store/app/lib/features/offline/data/draft_outbox_store.dart` | Atomic operation/projection persistence and retry states |
| `store/app/lib/features/offline/domain/offline_models.dart` | Device, session, operation, sync-state, and retry-state value types |
| `store/app/lib/features/offline/application/connectivity_monitor.dart` | Replaceable online/offline hint stream |

## Task 1: Migrate Drift to Store-Scoped Offline Billing

**Files:**
- Modify: `store/app/lib/core/database/app_database.dart`
- Regenerate: `store/app/lib/core/database/app_database.g.dart`
- Create: `store/app/test/core/database/offline_billing_schema_migration_test.dart`
- Modify: `store/app/test/core/database/billing_schema_migration_test.dart`

**Interfaces:**
- Produces: the `Bills`, `BillLines`, `Customers`, `BillSettlements`, and `StorePaymentProfiles` columns from spec section 8.1.
- Produces: `DeviceIdentities`, `OfflineSessions`, and `DraftOutboxOperations` tables.
- Produces: indexes `(store_id, status, updated_at)`, `(store_id, bill_id, device_sequence)`, `(retry_state, device_sequence)`, and unique `(device_id, device_sequence)`.

- [ ] **Step 1: Write a failing real-file v6 migration test**

Create a v6 database containing catalogue rows, a draft with lines, a completed bill with settlement/customer, payment profile, sync metadata, and embeddings. Reopen with the new schema and assert snapshots survive, the store stamp backfills billing rows, `number` is nullable, and new tables/constraints exist.

If v6 has no `SyncMetadata.storeId`, assert legacy working bill rows are cleared rather than guessed; catalogue data is already protected by the existing store-stamp logic.

- [ ] **Step 2: Write failing schema constraint tests**

Assert store-scoped customer uniqueness, nullable server number, per-store local ordinal, allowed sync/retry states, positive device sequence, and rejection of bill-line/store mismatch through the persistence API.

- [ ] **Step 3: Implement schema version and migration**

Recreate affected SQLite tables where nullability/unique constraints change. Backfill from the singleton sync metadata only when its store ID exists. Preserve historical bill/line financial snapshots. Add all new tables and indexes; regenerate Drift output.

- [ ] **Step 4: Verify focused migration tests and generated-code consistency**

```bash
cd app
../.tooling/flutter/bin/flutter test test/core/database/offline_billing_schema_migration_test.dart test/core/database/billing_schema_migration_test.dart
../.tooling/flutter/bin/dart run build_runner build --delete-conflicting-outputs
git diff --check
```

Expected: tests PASS; a second codegen run creates no diff.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/core/database store/app/test/core/database
git commit -m "feat(offline): add store-scoped draft and outbox schema"
```

## Task 2: Add Device Identity and Atomic Outbox Persistence

**Files:**
- Create: `store/app/lib/features/offline/domain/offline_models.dart`
- Create: `store/app/lib/features/offline/data/device_identity_store.dart`
- Create: `store/app/lib/features/offline/data/draft_outbox_store.dart`
- Test: `store/app/test/features/offline/data/device_identity_store_test.dart`
- Test: `store/app/test/features/offline/data/draft_outbox_store_test.dart`

**Interfaces:**
- Produces: `enum DraftSyncState { local, pending, synced, conflicted }`.
- Produces: `enum DraftOperationType { create, rename, addLine, changeQuantity, removeLine, cancel }`.
- Produces: `enum DraftRetryState { pending, sending, acknowledged, blocked, superseded }`.
- Produces: `Future<DeviceIdentity> getOrCreate()` and transaction-only `Future<int> allocateSequence()`.
- Produces: `Future<LocalMutationResult> apply(DraftCommand command, OfflineAuthorization authorization)`.
- Produces: ordered `pendingBatch({int limit = 100})`, acknowledgement, block, supersede, and seven-day acknowledged cleanup methods.

- [ ] **Step 1: Write failing identity stability/concurrency tests**

Assert repeated open returns one UUID, sign-out does not change it, reinstall/new database does, and 100 concurrent allocations produce exactly `1..100` without duplicates.

- [ ] **Step 2: Write failing atomic mutation tests**

For each of the six commands, assert one projection change, one operation with canonical JSON payload, one sequence increment, one projected-version increment, and `pending` bill state. Inject a failure after each statement and assert full rollback.

- [ ] **Step 3: Implement the deep persistence modules**

Keep JSON encoding/canonical hashing inside `DraftOutboxStore`; callers pass typed commands. Validate store/owner/status/quantity locally, allocate IDs with `Uuid.v4()`, and use one Drift transaction per command. `sending` is recoverable to `pending` at application start.

- [ ] **Step 4: Verify focused tests**

```bash
cd app
../.tooling/flutter/bin/flutter test test/features/offline/data/device_identity_store_test.dart test/features/offline/data/draft_outbox_store_test.dart
```

Expected: all identity, ordering, atomicity, and cleanup tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/offline store/app/test/features/offline
git commit -m "feat(offline): persist atomic local draft operations"
```

## Task 3: Cache and Enforce the 24-Hour Offline Session

**Files:**
- Create: `store/app/lib/features/offline/data/offline_session_store.dart`
- Modify: `store/app/lib/features/auth/domain/auth_models.dart`
- Modify: `store/app/lib/features/auth/application/session_controller.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Test: `store/app/test/features/offline/data/offline_session_store_test.dart`
- Modify: `store/app/test/features/auth/application/session_controller_test.dart`

**Interfaces:**
- Produces: `OfflineAuthorization` containing Firebase UID, user ID, store ID, membership, permissions, `validatedAt`, and `validUntil`.
- Produces: `Future<OfflineAccess> evaluate({required String? firebaseUid, required String? storeId, required DateTime now})` returning `writable`, `readOnlyExpired`, or `unavailable`.
- Produces: `clearForStoreChange(nextStoreId)` and `clearForSignOut()` transactions that erase store-owned working data and session metadata but retain installation identity.

- [ ] **Step 1: Write failing authorization tests**

Assert exact-boundary behaviour, wrong UID, wrong store, missing permission, suspended membership, future `validatedAt`, and server-provided expiry. At `now == validUntil`, writes are expired.

- [ ] **Step 2: Write failing session-controller fallback tests**

Assert successful bootstrap caches the selected membership, network failure enters cached ready/read-only state only for the same Firebase UID/store, expired cache is visible but non-editable, and first sign-in never succeeds offline.

- [ ] **Step 3: Implement cached session and transition erasure**

Parse the two backend timestamps without locally extending them. Keep Firebase as the sign-in identity. On store change, complete the erasure transaction before exposing the new store. On sign-out, revoke local access immediately, attempt erasure, and still call Firebase sign-out if erasure fails.

- [ ] **Step 4: Run focused auth/storage tests**

Expected: tests PASS with fake clocks at `validUntil - 1ms`, `validUntil`, and `validUntil + 1ms`.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/offline store/app/lib/features/auth store/app/lib/core/providers store/app/test/features/offline store/app/test/features/auth
git commit -m "feat(offline): cache bounded store authorization"
```

## Task 4: Add Connectivity Hint and Foundation Verification

**Files:**
- Modify: `store/app/pubspec.yaml`
- Modify: `store/app/pubspec.lock`
- Create: `store/app/lib/features/offline/application/connectivity_monitor.dart`
- Create: `store/app/lib/features/offline/application/offline_providers.dart`
- Test: `store/app/test/features/offline/application/connectivity_monitor_test.dart`

**Interfaces:**
- Produces: `abstract interface class ConnectivityMonitor { Stream<bool> get onlineHints; Future<bool> get currentHint; }`.
- Produces: production adapter backed by `connectivity_plus` and an overrideable Riverpod provider.
- Constraint: no caller may mark an outbox row acknowledged from a connectivity event.

- [ ] **Step 1: Write failing mapping and boundary tests**

Assert none/offline and one-or-more network transports/online mapping, duplicate event suppression, provider override, and that connectivity restoration emits only a scheduling signal.

- [ ] **Step 2: Add dependency and implementation**

Add the current project-compatible `connectivity_plus` version. Normalize platform result sets to a boolean hint and keep all plugin types inside the adapter.

- [ ] **Step 3: Run the Flutter foundation gate**

```bash
cd app
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test test/core/database test/features/offline test/features/auth/application/session_controller_test.dart
git diff --check
```

Expected: format clean, analyzer clean, and all focused tests PASS.

- [ ] **Step 4: Commit**

```bash
git add store/app/pubspec.yaml store/app/pubspec.lock store/app/lib/features/offline store/app/test/features/offline
git commit -m "feat(offline): expose network availability hints"
```
