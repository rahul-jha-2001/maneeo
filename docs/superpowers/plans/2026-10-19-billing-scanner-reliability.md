# Billing Scanner Reliability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Billing reliably resume scanning after routes and Android lifecycle changes, preserve rapid distinct scans, synchronize committed local work promptly, and provide accurate, accessible camera recovery UX.

**Architecture:** Keep `BillingPage` as the workspace orchestrator while moving camera failure, lifecycle serialization, and barcode admission into three focused scanner application units. Preserve the local-first Drift/outbox architecture; add a post-commit sync signal and a target-aware checkout drain without changing backend contracts. Land each behavior behind characterization tests and independently revertible commits.

**Tech Stack:** Flutter 3 / Dart 3.13.5, Riverpod 3.4.3, Drift 2.35.1, `mobile_scanner` 7.4.2, `camera` 0.12.1, ML Kit, `app_settings` 9.0.1, Flutter widget/unit/integration tests.

**Spec:** `docs/superpowers/specs/2026-10-19-billing-scanner-reliability-design.md`

## Global Constraints

- Do not change backend draft ordering, idempotency, or checkout contracts.
- Keep the outbox batch size at 100 and cap checkout draining at 50 batches.
- Permit exactly one active and one pending distinct barcode; never create an unbounded queue.
- Keep scanning paused until both draft refresh and native camera recovery succeed.
- Keep the single-camera feature flag as a rollback control.
- Keep Suggest tap-triggered; remote matching remains fallback-only.
- Use the exact disclosure copy from the spec and `app_settings: ^9.0.1`.
- All camera/header controls must be at least 48 by 48 logical pixels.
- Preserve 360 by 640 layouts at 200% text scale with no overflow.
- Do not expose exception class names or `toString()` values in cashier-facing copy.
- Run `graphify update .` after code or documentation changes.

## Review Focus

- App backgrounds while a product/search/checkout route is open: dismiss the route, do not invent review mode, and resume only after refresh plus camera recovery.
- A camera start from an old lifecycle generation finishes after a new pause: discard the late completion and remain stopped.
- Barcode A is processing while frames contain A, then B, then C: deduplicate A, retain B, deliberately drop C, and never remain busy after an exception.
- The target checkout bill sits behind more than 100 ordered operations and one batch makes no progress: drain in order when progress exists, fail safely when it does not, and never call checkout early.
- Permission changes while Settings owns the foreground: retain the typed denial until resume recovery confirms success, then restore focus and announce scanner readiness once.

---

## File Structure

**Create**

- `store/app/lib/features/scanner/application/camera_failure.dart` — typed camera failures and cashier-safe presentation metadata.
- `store/app/lib/features/scanner/application/camera_lifecycle_coordinator.dart` — serialized, generation-safe start/stop/retry policy with no plugin dependency.
- `store/app/lib/features/scanner/application/scan_intake_coordinator.dart` — one-active/one-pending asynchronous barcode admission.
- Matching unit tests under `store/app/test/features/scanner/application/`.

**Modify**

- `store/app/lib/features/billing/presentation/billing_page.dart` — route snapshot restoration, resume sequence, shared disclosure, failure actions, lifecycle coordinator wiring.
- `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart` — asynchronous intake and typed permission callback.
- `store/app/lib/features/scanner/presentation/single_camera_scanner.dart` — lifecycle ownership, recreate-on-resume, restart failure reporting, asynchronous intake.
- `store/app/lib/features/scanner/application/image_stream_switch.dart` — truthful stopped/running state after failed transitions.
- `store/app/lib/features/billing/application/billing_workspace_state.dart` and `billing_workspace_controller.dart` — replace camera boolean with `CameraFailure?`.
- `store/app/lib/features/billing/data/local_first_billing_repository.dart` and provider wiring — post-commit sync signal.
- `store/app/lib/features/offline/application/draft_sync_controller.dart` — draft-only local-mutation runs and target-aware checkout drain.
- Billing scanner UI/accessibility widgets and their existing tests.
- Verification/product documents whose current claims conflict with the implementation.

---

### Task 1: Preserve scan/review state across child routes

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:205-220,724-755`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart:434-700,1231-1365`

**Interfaces:**
- Consumes: existing `BillingDrawerState`, `ScannerPauseLease`, and `ScannerPauseReason`.
- Produces: private immutable `_PausedRouteSnapshot({required BillingDrawerState drawerState, required int lifecycleGeneration})`; `_runPausedRoute<T>` restores that snapshot unless lifecycle dismissal invalidated its generation.

- [ ] **Step 1: Replace the existing product-search expectation with two failing widget tests.** Add `product search opened while scanning returns to scanning` and `product search opened from review returns to review`. The first asserts `drawerState == collapsed`, `scannerStatus == ready`, and no `sheetOpen`/`billExpanded`; the second asserts `drawerState == expanded` and only `billExpanded` remains.
- [ ] **Step 2: Add the Review Focus lifecycle test.** `backgrounding with product search open does not add billExpanded` opens search from collapsed state, sends `paused`, verifies the route is dismissed, sends `resumed`, completes the fake refresh, and asserts `ScannerStatus.ready` with neither `sheetOpen` nor `billExpanded`.
- [ ] **Step 3: Run** `cd app && flutter test test/features/billing/presentation/billing_lifecycle_test.dart` — Expected: FAIL because `_runPausedRoute` always calls `beginBillReview()`.
- [ ] **Step 4: Implement `_PausedRouteSnapshot` and generation-aware restoration.** Capture drawer state before acquiring the route lease; increment `_lifecycleGeneration` before lifecycle-driven route removal; in `finally`, release only the route lease and restore collapsed/expanded state only when the snapshot generation is current.
- [ ] **Step 5: Run the lifecycle test file** — Expected: PASS.
- [ ] **Step 6: Commit** `fix(billing): restore scanner state after child routes`.

---

### Task 2: Add typed camera failures and a generation-safe lifecycle coordinator

**Files:**
- Create: `store/app/lib/features/scanner/application/camera_failure.dart`
- Create: `store/app/lib/features/scanner/application/camera_lifecycle_coordinator.dart`
- Create: `store/app/test/features/scanner/application/camera_failure_test.dart`
- Create: `store/app/test/features/scanner/application/camera_lifecycle_coordinator_test.dart`

**Interfaces:**
- Produces:
  ```dart
  enum CameraFailureKind { permissionDenied, restartFailed, unavailable }

  final class CameraFailure {
    const CameraFailure(this.kind, {this.debugCause});
    final CameraFailureKind kind;
    final Object? debugCause;
    String get title;
    String get message;
    String get actionLabel;
    bool get opensSettings;
  }

  typedef CameraLifecycleAction = Future<void> Function();
  typedef CameraFailureSink = void Function(CameraFailure? failure);

  abstract interface class CameraLifecycle {
    Future<bool> setActive(bool active);
    Future<bool> retry();
    Future<void> dispose();
  }

  final class CameraLifecycleCoordinator implements CameraLifecycle {
    CameraLifecycleCoordinator({
      required CameraLifecycleAction start,
      required CameraLifecycleAction stop,
      required CameraFailureSink onFailure,
    });
  }
  ```

- [ ] **Step 1: Write failing failure-model tests.** Assert the three exact titles/actions from the spec, `permissionDenied.opensSettings == true`, the other kinds are false, and no public message contains a supplied `StateError('secret')`.
- [ ] **Step 2: Write failing coordinator tests.** Cover serialized `setActive(false)` then `setActive(true)`, duplicate state coalescing, start failure returning false and emitting `restartFailed`, retry clearing failure after success, stop failure emitting `unavailable`, and the Review Focus case where a late start completes after a newer stop and remains inactive.
- [ ] **Step 3: Run** `flutter test test/features/scanner/application/camera_failure_test.dart test/features/scanner/application/camera_lifecycle_coordinator_test.dart` — Expected: FAIL because both files are missing.
- [ ] **Step 4: Implement the two application units.** Serialize transitions on one internal future, increment a generation for every requested state, and publish success/failure only when the completing generation is still current. `dispose()` invalidates generations, requests stop once, and prevents later start.
- [ ] **Step 5: Run the two test files** — Expected: PASS.
- [ ] **Step 6: Commit** `feat(scanner): add typed camera lifecycle boundary`.

---

### Task 3: Own `MobileScannerController` lifecycle in Billing

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:67-130,150-233,379-430`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`

**Interfaces:**
- Consumes: `CameraLifecycle`, `CameraLifecycleCoordinator`, and `CameraFailure` from Task 2.
- Produces: `typedef BillingCameraLifecycleFactory = CameraLifecycle Function({required CameraLifecycleAction start, required CameraLifecycleAction stop, required CameraFailureSink onFailure});` and `billingCameraLifecycleFactoryProvider` for test injection.

- [ ] **Step 1: Add a fake `CameraLifecycle` to lifecycle tests.** Add failing tests `pause stops external mobile scanner once`, `resume waits for refresh before starting camera`, `refresh failure keeps background pause and does not start`, `restart failure keeps scanner paused`, and `five rapid pause resume cycles finish active without duplicate transitions`.
- [ ] **Step 2: Run** `flutter test test/features/billing/presentation/billing_lifecycle_test.dart` — Expected: FAIL because lifecycle events currently change only logical pause state.
- [ ] **Step 3: Wire `billingCameraLifecycleFactoryProvider`.** Create the coordinator with closures around `_scannerController.start()` and `_scannerController.stop()` and a failure sink kept privately in page state for this task; Task 6 moves that sink into the typed workspace API and actionable recovery UI.
- [ ] **Step 4: Make resume an awaited generation-safe operation.** Keep `_backgroundPauseLease`; await `controller.refresh()` first, then `cameraLifecycle.setActive(true)`; release the lease only when both succeed, the page is mounted, and the generation still matches. Stop on inactive/paused/hidden; dispose on page disposal/detached.
- [ ] **Step 5: Run** `flutter test test/features/billing/presentation/billing_lifecycle_test.dart` — Expected: PASS.
- [ ] **Step 6: Commit** `fix(scanner): own external mobile camera lifecycle`.

---

### Task 4: Recreate and recover the single-camera implementation

**Files:**
- Modify: `store/app/lib/features/scanner/application/image_stream_switch.dart`
- Modify: `store/app/lib/features/scanner/presentation/single_camera_scanner.dart`
- Modify: `store/app/test/features/scanner/application/image_stream_switch_test.dart`
- Create: `store/app/test/features/scanner/presentation/single_camera_scanner_lifecycle_test.dart`

**Interfaces:**
- Consumes: `CameraLifecycleCoordinator` and `CameraFailure` from Task 2.
- Produces: optional constructor seam `CameraLifecycle? lifecycle` on `SingleCameraScanner` for widget tests; production constructs the coordinator using native initialize/start-stream and stop/dispose actions. Adds `ValueChanged<CameraFailure>? onCameraFailure`.

- [ ] **Step 1: Add failing `ImageStreamSwitch` tests.** Assert a failed stop leaves `running == false` so a later `request(on: true)` calls start; assert a failed start leaves `running == false` and a second `request(on: true)` retries.
- [ ] **Step 2: Add failing widget lifecycle tests.** With an injected fake lifecycle, verify paused/hidden requests inactive, resumed requests active, restart failure renders the typed retry state, tapping Try again calls `retry`, and dispose prevents a late start from updating UI.
- [ ] **Step 3: Run** `flutter test test/features/scanner/application/image_stream_switch_test.dart test/features/scanner/presentation/single_camera_scanner_lifecycle_test.dart` — Expected: FAIL.
- [ ] **Step 4: Make `SingleCameraScanner` a `WidgetsBindingObserver`.** On pause/hidden stop the stream and dispose its `CameraController`; on resume recreate it and start analysis. Await every transition, surface `restartFailed`, and keep generation/disposed guards around `availableCameras`, controller initialization, and stream startup.
- [ ] **Step 5: Correct `ImageStreamSwitch` state transitions.** Set the observed running state to false before/after failed stop and only true after successful start; allow a same-direction request to retry after failure.
- [ ] **Step 6: Run scanner application and presentation tests** — Expected: PASS.
- [ ] **Step 7: Commit** `fix(scanner): recreate single camera after lifecycle loss`.

---

### Task 5: Retain one rapid distinct barcode without locking it out

**Files:**
- Create: `store/app/lib/features/scanner/application/scan_intake_coordinator.dart`
- Create: `store/app/test/features/scanner/application/scan_intake_coordinator_test.dart`
- Modify: `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart:14-96`
- Modify: `store/app/lib/features/scanner/presentation/single_camera_scanner.dart:224-260`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:67-110,385-390`
- Modify: scanner builder overrides in Billing tests.

**Interfaces:**
- Produces:
  ```dart
  typedef AsyncBarcodeHandler = Future<void> Function(String barcode);

  final class ScanIntakeCoordinator {
    ScanIntakeCoordinator({
      required AsyncBarcodeHandler onAccepted,
      required bool Function() isEnabled,
      ScanGate? gate,
      void Function(String barcode)? onDropped,
    });
    Future<void> submit(String rawBarcode);
    void clear();
  }
  ```
- Changes both scanner builders and scanner widgets from `ValueChanged<String>` to `AsyncBarcodeHandler`.

- [ ] **Step 1: Write failing coordinator tests.** Assert A then B calls `[A, B]` in order; repeated A while A runs is ignored; A/B/C while A runs calls A and B and reports C dropped; blank input is ignored; disabling before A completes drops pending B; an exception from A still releases the slot and processes B; `clear()` discards pending work.
- [ ] **Step 2: Run** `flutter test test/features/scanner/application/scan_intake_coordinator_test.dart` — Expected: FAIL because the file is missing.
- [ ] **Step 3: Implement `ScanIntakeCoordinator`.** Check busy admission before `ScanGate`; trim codes; retain at most one distinct pending value; always release active state in `finally`; consult `isEnabled` before dispatching pending work.
- [ ] **Step 4: Integrate it into both scanner widgets.** Await the page's existing async detection handler; trigger haptic/audio only for accepted dispatches; clear intake when analysis becomes disabled or the widget disposes.
- [ ] **Step 5: Add a Billing widget regression test** `rapid distinct barcodes add two lines in order` using the scanner builder seam, plus `rapid repeated barcode adds one line`.
- [ ] **Step 6: Run** `flutter test test/features/scanner test/features/billing/presentation/billing_page_test.dart` — Expected: PASS.
- [ ] **Step 7: Commit** `fix(scanner): queue one distinct scan while billing is busy`.

---

### Task 6: Make camera recovery typed, actionable, and accurately disclosed

**Files:**
- Modify: `store/app/pubspec.yaml`
- Modify: `store/app/lib/features/billing/application/billing_workspace_state.dart`
- Modify: `store/app/lib/features/billing/application/billing_workspace_controller.dart:975-992`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:73-110,392-430`
- Modify: `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart:82-135`
- Modify: `store/app/lib/features/scanner/presentation/camera_disclosure_gate.dart:143-170`
- Modify: camera and permission tests under `store/app/test/features/billing/presentation/` and `store/app/test/features/scanner/presentation/`.

**Interfaces:**
- Consumes: `CameraFailure` from Task 2 and `AppSettings.openAppSettings()` from `app_settings: ^9.0.1`.
- Produces: `CameraFailure? cameraFailure` in `BillingWorkspaceState`; `void reportCameraFailure(CameraFailure failure)` and `void clearCameraFailure()` in `BillingWorkspaceController`. `isCameraAvailable` becomes `cameraFailure == null` compatibility getter during this migration.

- [ ] **Step 1: Write failing controller tests.** Assert each failure kind pauses scanning as `cameraUnavailable`, clearing failure restores the status implied by remaining pause reasons, and clearing camera failure does not clear unrelated `backgrounded` or `billExpanded` leases.
- [ ] **Step 2: Write failing widget tests.** Permission denial shows `Camera permission is off` and `Open settings`; restart/general failures show `Try again`; a successful retry clears failure; Settings-open failure retains denial and shows only cashier-safe copy.
- [ ] **Step 3: Write failing disclosure tests.** Assert both scanner builder modes are gated and the disclosure contains the exact four-sentence copy from the spec before either camera child builds.
- [ ] **Step 4: Run** `flutter test test/features/billing/application/billing_workspace_controller_test.dart test/features/billing/presentation/billing_permissions_test.dart test/features/scanner/presentation/camera_disclosure_gate_test.dart` — Expected: FAIL.
- [ ] **Step 5: Add `app_settings: ^9.0.1`, replace boolean camera state with the typed model, and wire recovery actions.** Move `CameraDisclosureGate` around the shared scanner slot in `BillingPage`; remove the inner gate from `BarcodeScannerView` so it is shown exactly once.
- [ ] **Step 6: Run the tests from Step 4 and `flutter pub get`** — Expected: PASS.
- [ ] **Step 7: Commit** `fix(scanner): add actionable camera recovery and disclosure`.

---

### Task 7: Schedule draft-only sync after every committed local mutation

**Files:**
- Modify: `store/app/lib/features/billing/data/local_first_billing_repository.dart:18-61,127-225,313-321`
- Modify: `store/app/lib/core/providers/repository_providers.dart:188-210`
- Modify: `store/app/lib/features/offline/application/draft_sync_controller.dart:162-290`
- Modify: `store/app/test/features/billing/data/local_first_billing_repository_test.dart`
- Modify: `store/app/test/features/offline/application/draft_sync_controller_test.dart`

**Interfaces:**
- Produces: `typedef LocalMutationCommitted = void Function(String billId);`; optional `LocalMutationCommitted? onLocalMutationCommitted` constructor argument on `LocalFirstBillingRepository`.
- Provider wiring calls `unawaited(draftSyncControllerProvider.notifier.synchronize(reason: DraftSyncReason.localMutation, billId: billId))` and absorbs transport errors because local commit already succeeded.

- [ ] **Step 1: Add failing repository tests.** For create, rename, add, quantity change, remove, and cancel, assert the callback receives the affected bill only after `DraftOutboxStore.apply` and projection read succeed. Assert a failed local command emits no callback and a two-command option replacement emits one signal after the final committed result.
- [ ] **Step 2: Add failing sync-controller tests.** Assert `localMutation` pushes/pulls drafts but does not call reference-data `checkAndRefresh`; resume/manual/checkout still call it; a local mutation arriving during an in-flight run produces one follow-up run for its bill.
- [ ] **Step 3: Run** `flutter test test/features/billing/data/local_first_billing_repository_test.dart test/features/offline/application/draft_sync_controller_test.dart` — Expected: FAIL.
- [ ] **Step 4: Add the post-commit callback.** Invoke it after the final bill exists; for remove-then-add option replacement suppress the intermediate signal and emit once after the second command.
- [ ] **Step 5: Wire the provider and split reference refresh policy by reason.** Local mutation sync remains non-blocking and draft-only; all other existing trigger behavior remains unchanged.
- [ ] **Step 6: Run the two test files** — Expected: PASS.
- [ ] **Step 7: Commit** `feat(offline): sync committed billing mutations`.

---

### Task 8: Drain ordered outbox work through the checkout target

**Files:**
- Modify: `store/app/lib/features/offline/application/draft_sync_controller.dart`
- Modify: checkout synchronizer wiring in `store/app/lib/features/offline/application/offline_providers.dart` or `store/app/lib/core/providers/repository_providers.dart` (use the file that currently constructs `CheckoutSynchronizer`).
- Modify: `store/app/test/features/offline/application/draft_sync_controller_test.dart`
- Modify: `store/app/test/features/billing/data/offline_checkout_guard_test.dart`

**Interfaces:**
- Produces: `Future<bool> synchronizeForCheckout(String billId)` on `DraftSyncController`; it waits for an existing run, then drains at most `maxCheckoutBatches = 50` ordered batches until `billIdsWithOutstandingOperations()` excludes `billId`.
- Consumes: existing `CheckoutSynchronizer = Future<bool> Function(String billId)` without changing `BillingRepository`.

- [ ] **Step 1: Add failing drain tests.** Seed 101 preceding operations plus one target operation and assert two ordered pushes, target clear, and true. Add authorization failure, transport failure, blocked target, empty response/no acknowledgement, 50-batch cap, and an existing in-flight local-mutation run followed by checkout.
- [ ] **Step 2: Add the Review Focus checkout integration test.** Assert remote checkout is never called while target work remains; after successful multi-batch drain it is called exactly once.
- [ ] **Step 3: Run** `flutter test test/features/offline/application/draft_sync_controller_test.dart test/features/billing/data/offline_checkout_guard_test.dart` — Expected: FAIL because checkout uses one global batch.
- [ ] **Step 4: Extract one-batch push into a private result-returning method and implement `synchronizeForCheckout`.** Preserve ascending device sequence, compare acknowledged/outstanding counts to detect no progress, stop on blocked/transport/auth failures, and enforce 50 iterations.
- [ ] **Step 5: Wire `CheckoutSynchronizer` to the new method.** Keep `LocalFirstBillingRepository.checkout`'s final local outstanding check as defense in depth.
- [ ] **Step 6: Run the two test files** — Expected: PASS.
- [ ] **Step 7: Commit** `fix(offline): drain target bill before checkout`.

---

### Task 9: Announce scanner state once and restore route focus

**Files:**
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_scan_guide.dart:41-190`
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_camera_header.dart:37-157`
- Modify: `store/app/lib/features/billing/presentation/workspace/camera_first_billing_workspace.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/test/features/billing/presentation/camera_first_billing_accessibility_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`

**Interfaces:**
- Produces: `const billingScannerPaneKey = ValueKey('billing-scanner-pane')`; private `_PausedRouteSnapshot` gains `FocusNode? returnFocus`; no new public domain API.

- [ ] **Step 1: Add failing semantics tests.** For looking-up, adding, rejected, unavailable, paused, and added states assert exactly one live-region node with the visible status; assert the header duplicate is excluded; assert the expanded label is `Scanner paused · Review mode`.
- [ ] **Step 2: Add failing target and focus tests.** Assert Suggest is at least 48 by 48, the scanner pane is a named semantic container, product search returns focus to Search when present, and permission Settings return falls back to the scanner pane.
- [ ] **Step 3: Run** `flutter test test/features/billing/presentation/camera_first_billing_accessibility_test.dart test/features/billing/presentation/billing_lifecycle_test.dart` — Expected: FAIL.
- [ ] **Step 4: Make `BillingScanGuide` the only live region.** Exclude the header status from semantics, update expanded copy, enforce `minimumSize: Size(48, 48)`, and add the named scanner container.
- [ ] **Step 5: Capture and restore route focus.** Store `FocusManager.instance.primaryFocus` in `_PausedRouteSnapshot`; after route-state restoration, request it if attached, otherwise request the scanner pane's focus node.
- [ ] **Step 6: Run accessibility and lifecycle tests at default and 200% text scale** — Expected: PASS with no overflow and one announcement source.
- [ ] **Step 7: Commit** `fix(billing): improve scanner accessibility and focus recovery`.

---

### Task 10: Measure and bound Billing rebuild cost

**Files:**
- Modify if threshold is exceeded: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify if threshold is exceeded: focused widgets under `store/app/lib/features/billing/presentation/workspace/`
- Modify: `store/app/test/features/billing/presentation/scanning_workspace_test.dart`
- Create: `docs/billing/verification/2026-10-19-billing-scanner-performance.md`

**Interfaces:**
- Consumes: existing Riverpod `.select`, keyed scanner element, and `RepaintBoundary`.
- Produces: no new domain interface; if needed, private ConsumerWidget boundaries for camera overlay, recent-bill rail, and bill drawer, each selecting only its render inputs.

- [ ] **Step 1: Capture a profile-mode baseline.** On the target Android device, record Flutter DevTools UI/raster p50 and p95, shader jank, scanner-widget build count, workspace build count, heat, and battery delta during 30 rapid scans. Save device model, Android version, build SHA, and raw observations in the verification file.
- [ ] **Step 2: Apply the decision gate.** Refactor only if UI or raster p95 exceeds 16.7 ms, any jank frame appears after warm-up, or the scanner widget rebuilds/reinitializes during the 30-scan run. Extract narrow ConsumerWidgets and replace broad watches with `.select`; keep the existing scanner key and controller identity.
- [ ] **Step 3: Add/update `scanner identity survives workspace state churn`.** Drive ready → lookingUp → adding → added → ready for 30 cycles and assert one scanner state instance/controller identity and no disposal.
- [ ] **Step 4: Run** `flutter test test/features/billing/presentation/scanning_workspace_test.dart` and repeat the same device trace — Expected: PASS; no camera reinitialization; UI/raster p95 at or below 16.7 ms or materially improved with remaining device limitation recorded.
- [ ] **Step 5: Commit** `perf(billing): isolate scanner workspace rebuilds` when code changed, otherwise `docs(billing): record scanner performance baseline`.

---

### Task 11: Full verification and documentation truth pass

**Files:**
- Modify: `app/PRODUCT.md`
- Modify: `docs/CONSOLIDATED.md`
- Modify: `docs/billing/verification/2026-10-16-camera-first-billing-device-checklist.md`
- Modify: `docs/audits/2026-10-14-scanner-and-billing-speed-audit.md`
- Modify: `docs/superpowers/specs/2026-10-19-billing-scanner-reliability-design.md` status only after acceptance.

**Interfaces:**
- Consumes: all prior tasks.
- Produces: accurate architecture/release documentation and recorded device evidence; no runtime API.

- [ ] **Step 1: Run formatting and static analysis.** `cd app && dart format --output=none --set-exit-if-changed lib test && flutter analyze` — Expected: exit 0.
- [ ] **Step 2: Run focused suites.** `flutter test test/features/scanner test/features/billing test/features/offline` — Expected: all PASS.
- [ ] **Step 3: Run the complete Flutter suite.** `flutter test` — Expected: all PASS.
- [ ] **Step 4: Run Android device scenarios.** Verify child-route return, product-form image picker, home/background resume, Settings permission change, another app taking camera, five rapid pause/resume cycles, portrait enforcement, predictive-back commit/cancel, TalkBack traversal/announcements, switch access, and 200% text. Record observed results; do not mark unrun scenarios PASS.
- [ ] **Step 5: Correct stale documents.** Describe Billing as local-first with an outbox; distinguish widget evidence from physical-device evidence; remove unsupported “PASS” claims; mark the old speed audit's online-first path as superseded where appropriate.
- [ ] **Step 6: Run** `graphify update .` — Expected: graph update completes successfully and includes both new superpowers documents and changed code relationships.
- [ ] **Step 7: Run** `git diff --check` and inspect `git diff --stat` — Expected: no whitespace errors and only task-owned files.
- [ ] **Step 8: Commit** `docs(billing): align scanner architecture and verification evidence`.

---

## Self-Review Result

- **Spec coverage:** Every goal and acceptance criterion maps to Tasks 1–11; no backend protocol change or full redesign is included.
- **Step scan:** Each task has one failing-test cycle, one bounded implementation result, verification, and an independent commit. Device-only claims remain in explicit device steps.
- **Type consistency:** Tasks 2–6 consistently use `CameraFailure`, `CameraLifecycle`, and `AsyncBarcodeHandler`; Tasks 7–8 retain the existing `CheckoutSynchronizer` signature.
- **Review Focus:** Route/lifecycle overlap is covered in Tasks 1 and 3, late camera generations in Tasks 2–4, scan bursts in Task 5, checkout backlog/no-progress in Task 8, and Settings/focus recovery in Tasks 6 and 9.
- **Proportion:** The plan specifies decisions, interfaces, assertions, and commands without transcribing implementations.

