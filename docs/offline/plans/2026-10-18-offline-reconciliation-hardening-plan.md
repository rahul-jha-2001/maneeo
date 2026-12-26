# Offline Draft Reconciliation and Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Preserve cashier work through conflicts, retries, process death, permission changes, and store transitions, then prove the complete offline-draft flow on a physical device.

**Architecture:** Conflict handling is deterministic and conservative: retain the authoritative server draft, reconstruct local work as a new recovered draft, and never merge by timestamp. Lifecycle triggers share one coalescing coordinator, while a feature flag provides a safe rollback to remote-first Billing.

**Tech Stack:** Flutter, Dart 3.13, Riverpod 3, Drift 2.35, FastAPI/PostgreSQL integration test environment, Android physical-device verification.

**Spec:** `docs/offline/specs/2026-10-18-offline-billing-architecture.md`

**Prerequisites:** All tasks in the backend, Flutter storage, and Flutter workflow offline plans.

## Global Constraints

- Never silently overwrite either side of a conflict.
- Never use device timestamps to choose a winner.
- Recovery creates a new client bill UUID and new stable operations from the final local projection.
- Pending/blocked work survives app restart and every automatic retry.
- Permission denial or authorization expiry changes the app to read-only without deleting drafts.
- Store transition/sign-out cannot expose previous-store rows.
- Checkout and stock deduction stay online-only.
- The feature must be independently disableable without deleting outbox data.

## Review Focus

- Conflict recovery must be crash-safe and must not create repeated recovered copies; Task 1 owns this test.
- A product/option removed while offline must identify the affected line and avoid an infinite retry loop; Task 1 owns this test.
- Process death with rows marked `sending` must retry the same operation IDs; Task 2 owns this test.
- Revoked membership between offline edit and reconnect must retain drafts but prevent further editing/push; Task 2 owns this test.
- Store switch/sign-out failure must not reveal the previous store through providers, streams, or scanner lookup; Task 3 owns this test.

---

## File Structure

| File | Responsibility |
|---|---|
| `store/app/lib/features/offline/application/draft_conflict_recovery.dart` | Atomic recovered-draft construction and conflict/rejection classification |
| `store/app/lib/features/offline/application/offline_lifecycle_coordinator.dart` | Launch/resume/connectivity trigger wiring and interrupted-send recovery |
| `store/app/lib/features/billing/presentation/workspace/draft_attention_sheet.dart` | Explain and resolve ownership/product/option problems |
| `store/app/test/integration/offline_draft_sync_integration_test.dart` | Real backend + file Drift tracer-bullet flow |
| `docs/offline/verification/2026-10-18-offline-billing-device-checklist.md` | Physical-device evidence and release decision |

## Task 1: Make Conflict Recovery Atomic and Idempotent

**Files:**
- Create: `store/app/lib/features/offline/application/draft_conflict_recovery.dart`
- Modify: `store/app/lib/features/offline/application/draft_sync_controller.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/draft_attention_sheet.dart`
- Test: `store/app/test/features/offline/application/draft_conflict_recovery_test.dart`
- Test: `store/app/test/features/billing/presentation/draft_attention_sheet_test.dart`

**Interfaces:**
- Produces: `Future<RecoveryResult> recover({required String conflictedBillId, required Bill authoritativeBill, required DraftConflict conflict})`.
- Produces: stable recovery marker linking original bill ID, recovered bill ID, and conflict operation ID so retry returns the same recovery.
- Produces: attention actions for ownership conflict, inactive/missing product, inactive/missing option, and price change.

- [ ] **Step 1: Write failing recovery projection tests**

Assert recovery preserves final local quantities/options/display name, creates a new UUID/ordinal, prefixes the label once, emits create then line operations, replaces the original with the authoritative server bill, and marks old operations superseded only in the same transaction.

- [ ] **Step 2: Write failing crash/idempotency tests**

Inject a failure at every recovery statement and assert rollback. Replay the same conflict after success and assert no second recovered draft. Assert missing/inactive product/option leaves one blocked draft with affected line IDs rather than auto-recovering repeatedly.

- [ ] **Step 3: Implement recovery and attention UI**

Keep recovery rules outside the sync controller. The UI may remove/replace rejected lines only after online catalogue refresh; ownership conflicts offer `Review recovered bill` and `View server bill`.

- [ ] **Step 4: Verify focused recovery tests**

Expected: all atomicity, idempotency, classification, and presentation tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/features/offline store/app/lib/features/billing/presentation store/app/test/features/offline store/app/test/features/billing/presentation
git commit -m "feat(offline): preserve conflicted drafts through recovery"
```

## Task 2: Harden Lifecycle, Retry, and Authorization Revocation

**Files:**
- Create: `store/app/lib/features/offline/application/offline_lifecycle_coordinator.dart`
- Modify: `store/app/lib/features/offline/application/draft_sync_controller.dart`
- Modify: `store/app/lib/features/auth/application/session_controller.dart`
- Modify: `store/app/lib/app.dart`
- Test: `store/app/test/features/offline/application/offline_lifecycle_coordinator_test.dart`
- Modify: `store/app/test/features/auth/application/session_controller_test.dart`

**Interfaces:**
- Produces: one lifecycle owner that triggers sync on launch, resume, Billing entry, connectivity restoration, mutation, and manual retry.
- Produces: startup repair `sending → pending` without changing operation IDs/sequences.
- Produces: permission-revoked state that retains cached read access but disables local writes.

- [ ] **Step 1: Write failing trigger/coalescing tests**

Fire all trigger types concurrently and assert one in-flight run plus one follow-up when a mutation arrives during it. Assert backgrounding cancels no committed local work and disposal leaves no listener/timer.

- [ ] **Step 2: Write failing interrupted-send and revocation tests**

Persist `sending`, recreate providers/database, and assert identical-ID retry. Simulate bootstrap permission removal/suspension and assert pending work remains, push stops, mutation guards become read-only, and checkout remains blocked.

- [ ] **Step 3: Implement lifecycle ownership and revocation flow**

Place lifecycle wiring above feature pages so navigation does not duplicate listeners. Reuse the sync controller's in-flight handle/generation guard. Treat Firebase logout separately from permission revocation.

- [ ] **Step 4: Run lifecycle/auth regression tests**

Expected: all lifecycle, session, store-selection, sign-out, and sync invalidation tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/app.dart store/app/lib/features/offline store/app/lib/features/auth store/app/test/features/offline store/app/test/features/auth
git commit -m "fix(offline): harden retries lifecycle and authorization"
```

## Task 3: Prove Store Isolation and Feature Rollback

**Files:**
- Modify: `store/app/lib/core/config/app_config.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Modify: `store/app/lib/features/auth/application/session_controller.dart`
- Test: `store/app/test/features/offline/store_isolation_test.dart`
- Test: `store/app/test/features/offline/offline_feature_flag_test.dart`

**Interfaces:**
- Produces: compile-time `OFFLINE_DRAFTS_ENABLED`, default `false` until device checklist approval.
- Produces: local-first repository when enabled and current remote repository when disabled.
- Constraint: disabling never deletes outbox rows; re-enabling resumes them after session/store validation.

- [ ] **Step 1: Write failing cross-store isolation tests**

Populate catalogue, drafts, lines, outbox, customers, settlement/profile, embeddings, and cached session for store A. Switch/sign out with success and injected clear failure; assert no store-A provider/stream/scanner query exposes rows under store B or signed-out state.

- [ ] **Step 2: Write failing flag rollback tests**

Assert disabled uses remote-first draft methods, enabled uses local-first, toggling between builds preserves pending rows, and re-enable refuses replay until UID/store authorization matches.

- [ ] **Step 3: Implement flag and provider boundary**

Keep the switch in repository/provider wiring, not scattered UI branches. Preserve the local database in both modes. The selected-store stamp remains the final read guard if erasure fails.

- [ ] **Step 4: Run isolation and existing sync tests**

Expected: new tests plus existing cache store-mismatch/session tests PASS.

- [ ] **Step 5: Commit**

```bash
git add store/app/lib/core store/app/lib/features/auth store/app/test/features/offline
git commit -m "feat(offline): add safe rollout and store isolation"
```

## Task 4: Add a Real Backend-to-Device Tracer Bullet

**Files:**
- Create: `store/app/test/integration/offline_draft_sync_integration_test.dart`
- Create: `store/backend/tests/test_offline_draft_tracer.py`
- Create: `store/app/test/support/test_api_server.dart`

**Interfaces:**
- Consumes: production FastAPI routes, PostgreSQL test database, file-backed Drift, Firebase test verifier, and local-first repository.
- Produces: one repeatable integration scenario from bootstrap/cache through offline work, retry, synchronization, and online checkout.

- [ ] **Step 1: Build the failing tracer-bullet fixture**

Create one store/user/product/option and warm the Flutter cache online. Disable the test transport, create/edit two drafts, close/reopen Drift, restore transport, synchronize, and checkout one bill.

- [ ] **Step 2: Assert cross-system invariants**

Assert one server bill per client UUID, one line effect per operation, server numbers allocated, operation IDs persisted once, synchronized Drift matches server drafts, checkout decrements stock once, and the untouched second draft remains editable.

- [ ] **Step 3: Add lost-response and conflict variants**

Drop the first batch response after commit and assert duplicate replay. Separately transfer/modify the server draft and assert one recovered local bill with neither copy overwritten.

- [ ] **Step 4: Run integration then complete automated gates**

```bash
cd backend && ./scripts/run_tests.sh
cd ../app
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test
git diff --check
```

Expected: backend and Flutter full suites PASS; format/analyzer clean; no diff errors.

- [ ] **Step 5: Commit**

```bash
git add store/backend/tests store/app/test/integration store/app/test/support
git commit -m "test(offline): verify draft sync end to end"
```

## Task 5: Execute Physical-Device Gate and Enable the Feature

**Files:**
- Create: `docs/offline/verification/2026-10-18-offline-billing-device-checklist.md`
- Modify: `docs/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `store/app/lib/core/config/app_config.dart`

**Interfaces:**
- Consumes: completed automated gates and development backend.
- Produces: timestamped device/build evidence and the explicit default-on/default-off release decision.

- [ ] **Step 1: Record the device/build setup**

Record phone model, Android version, app commit, backend commit, database migration revision, API base URL mode, and tester. Do not record OTPs, tokens, phone numbers, or customer data.

- [ ] **Step 2: Execute the required physical scenarios**

Verify: warm-cache airplane launch; multiple drafts; scan/search and quantity editing; process kill/restart; repeated reconnect; accepted-request/lost-response simulation; revoked permission; stale price; stale stock checkout refusal; two-device ownership conflict/recovery; checkout-before-sync; expired 24-hour authorization; sign-out/store isolation; 360x640 and 200% text.

- [ ] **Step 3: Fix and repeat any failed scenario**

Every failure receives a linked test before its repair. Repeat the affected scenario and the complete automated gate; record evidence rather than checking a box from assumption.

- [ ] **Step 4: Make the release decision**

Set `OFFLINE_DRAFTS_ENABLED` default true only when every critical scenario passes. Otherwise leave false and record blockers. Update docs index/progress and mark all four offline plans accurately.

- [ ] **Step 5: Run final verification and commit**

```bash
cd app
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test
cd ../backend
./scripts/run_tests.sh
cd ..
git diff --check
```

Expected: all gates PASS and the checklist contains physical evidence.

```bash
git add docs/offline docs/README.md docs/PROJECT_PROGRESS.md store/app/lib/core/config/app_config.dart
git commit -m "docs(offline): verify and release offline billing drafts"
```
