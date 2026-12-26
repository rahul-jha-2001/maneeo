# Camera-First Billing Phase 1: Lifecycle Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the current camera-collapse boolean and internally-created scanner with a safe two-state bill model, reason-based pause contract, and one explicitly configured workspace-owned scanner controller while preserving the existing Billing layout.

**Architecture:** `BillingWorkspaceController` remains authoritative for drawer and scan eligibility. `BillingPage` owns one `MobileScannerController` for its route lifetime and injects it into `BarcodeScannerView`; ordinary drawer and overlay pauses stop accepting detections without recreating the controller. This phase deliberately does not build the new full-screen surface.

**Tech Stack:** Flutter, Dart, Riverpod, `mobile_scanner: 7.4.2`, `flutter_test`.

**Spec:** `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`

## Global Constraints

- Run commands from `app/`; Flutter is `../.tooling/flutter/bin/flutter`.
- Preserve all backend, repository, checkout, inventory, quantity, selling-option, and idempotency contracts.
- Use exactly `BillingDrawerState.collapsed` and `BillingDrawerState.expanded`; no third stable state.
- `ScannerPauseReason.billExpanded` replaces the unused `manualReview` meaning.
- Removing one pause reason must never remove any other reason.
- Opening review invalidates the accepted pre-mutation scan generation before presentation animation begins.
- One `MobileScannerController` belongs to one mounted `BillingPage` and is disposed only with that page.
- Initial analysis resolution is `1280×720`; detection speed is normal; timeout is `250 ms`; `returnImage` and auto-zoom are false.
- No backend or database changes.

## Review Focus

- A duplicate expansion callback must not increment generation twice or create conflicting state; Task 1 pins idempotent controller intents.
- Collapsing while `sheetOpen` or `backgrounded` remains active must not resume scanning; Task 1 covers overlapping reasons.
- A scan callback arriving after review begins must be discarded; Task 2 covers generation and paused-state rejection.
- Rebuilding the page during mutations must retain the same native camera controller; Task 3 covers controller identity.
- Disposal while the torch is enabled must turn it off and release the controller once; Task 3 covers cleanup.

---

## File Map

- Modify `store/app/lib/features/billing/application/billing_workspace_state.dart` — drawer enum, pause reason, and derived eligibility.
- Modify `store/app/lib/features/billing/application/billing_workspace_controller.dart` — explicit review intents; remove boolean toggle.
- Create `store/app/lib/features/billing/presentation/workspace/billing_scanner_configuration.dart` — pinned controller construction.
- Modify `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart` — accept a supplied controller and an analysis-enabled flag.
- Modify `store/app/lib/features/billing/presentation/billing_page.dart` — own and dispose the Billing scanner controller.
- Modify `store/app/lib/features/billing/presentation/workspace/billing_scanner_panel.dart` — temporary compatibility wiring to the new drawer state.
- Modify affected provider overrides in existing widget tests for the new scanner-builder signature.

### Task 1: Replace camera-collapse state with drawer intents

**Files:**
- Modify: `store/app/lib/features/billing/application/billing_workspace_state.dart`
- Modify: `store/app/lib/features/billing/application/billing_workspace_controller.dart`
- Test: `store/app/test/features/billing/application/billing_workspace_controller_test.dart`

**Interfaces:**
- Consumes: existing immutable `BillingWorkspaceState`, scan generation, and pause-reason set.
- Produces: `BillingDrawerState`, `ScannerPauseReason.billExpanded`, `beginBillReview()`, and `finishBillReviewCollapse()`.

- [x] **Step 1: Write failing drawer-state tests**

Add tests named:

```dart
test('beginBillReview expands once and invalidates the current scan', () {
  controller.beginBillReview();
  final once = container.read(billingWorkspaceControllerProvider);
  controller.beginBillReview();
  final twice = container.read(billingWorkspaceControllerProvider);

  expect(once.drawerState, BillingDrawerState.expanded);
  expect(once.scannerPauseReasons, contains(ScannerPauseReason.billExpanded));
  expect(once.currentSession, isNull);
  expect(twice.generation, once.generation);
});

test('collapse removes only billExpanded and waits for other reasons', () {
  controller.pauseScanner(ScannerPauseReason.sheetOpen);
  controller.beginBillReview();
  controller.finishBillReviewCollapse();

  final state = container.read(billingWorkspaceControllerProvider);
  expect(state.drawerState, BillingDrawerState.collapsed);
  expect(state.scannerPauseReasons, {ScannerPauseReason.sheetOpen});
  expect(state.isScannerPaused, isTrue);
});
```

Also assert that calling `finishBillReviewCollapse()` while already collapsed is a no-op.

- [x] **Step 2: Run the focused controller tests**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/application/billing_workspace_controller_test.dart`

Expected: compilation failures for the new enum, pause reason, and methods.

- [x] **Step 3: Implement the state migration**

In `billing_workspace_state.dart`, add:

```dart
enum BillingDrawerState { collapsed, expanded }
```

Replace `isCameraCollapsed` and its `copyWith` parameter with:

```dart
final BillingDrawerState drawerState;
BillingDrawerState? drawerState,
```

Default to `BillingDrawerState.collapsed`. Remove `manualReview`, add `billExpanded`, and keep `isScannerPaused` derived only from the pause set, scanner status, and camera availability.

- [x] **Step 4: Implement explicit controller intents**

In `billing_workspace_controller.dart`, remove `toggleCameraCollapsed()` and add:

```dart
void beginBillReview();
void finishBillReviewCollapse();
```

Both methods are idempotent. `beginBillReview()` performs the generation/session/pause/drawer update in one assignment. `finishBillReviewCollapse()` removes only `billExpanded` and computes status using the remaining reasons, camera availability, and `state.activeBill != null`.

- [x] **Step 5: Run controller tests and format**

Run:

```bash
../.tooling/flutter/bin/dart format lib/features/billing/application test/features/billing/application
../.tooling/flutter/bin/flutter test test/features/billing/application/billing_workspace_controller_test.dart
```

Expected: formatting changes zero files on the second format run; focused tests pass.

- [x] **Step 6: Commit the state contract**

```bash
git add lib/features/billing/application/billing_workspace_state.dart lib/features/billing/application/billing_workspace_controller.dart test/features/billing/application/billing_workspace_controller_test.dart
git commit -m "refactor(billing): model bill review as scanner pause state"
```

### Task 2: Pin the Billing scanner configuration

**Files:**
- Create: `store/app/lib/features/billing/presentation/workspace/billing_scanner_configuration.dart`
- Create: `store/app/test/features/billing/presentation/billing_scanner_configuration_test.dart`

**Interfaces:**
- Consumes: `mobile_scanner` controller constructor.
- Produces: `MobileScannerController createBillingScannerController({bool autoZoom = false})`.

- [x] **Step 1: Write the failing configuration test**

```dart
test('billing scanner uses the measured MVP configuration', () {
  final controller = createBillingScannerController();
  addTearDown(controller.dispose);

  expect(controller.cameraResolution, const Size(1280, 720));
  expect(controller.detectionSpeed, DetectionSpeed.normal);
  expect(controller.detectionTimeoutMs, 250);
  expect(controller.returnImage, isFalse);
  expect(controller.autoZoom, isFalse);
  expect(controller.formats, containsAll(<BarcodeFormat>[
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upcA,
    BarcodeFormat.upcE,
    BarcodeFormat.code128,
    BarcodeFormat.code39,
    BarcodeFormat.itf14,
    BarcodeFormat.codabar,
    BarcodeFormat.qrCode,
    BarcodeFormat.dataMatrix,
  ]));
});
```

- [x] **Step 2: Run the focused test**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_scanner_configuration_test.dart`

Expected: compilation failure because the factory does not exist.

- [x] **Step 3: Implement `createBillingScannerController`**

Create the factory with this signature:

```dart
MobileScannerController createBillingScannerController({
  bool autoZoom = false,
});
```

Set `autoStart: true`, `cameraResolution: const Size(1280, 720)`, `DetectionSpeed.normal`, `250`, the exact format list above, `returnImage: false`, and the supplied `autoZoom`.

- [x] **Step 4: Run the focused test**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_scanner_configuration_test.dart`

Expected: all tests pass without opening a platform camera.

- [x] **Step 5: Commit explicit configuration**

```bash
git add lib/features/billing/presentation/workspace/billing_scanner_configuration.dart test/features/billing/presentation/billing_scanner_configuration_test.dart
git commit -m "feat(billing): pin scanner analysis configuration"
```


### Task 3: Give Billing one persistent scanner controller

**Files:**
- Modify: `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_scanner_panel.dart`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`
- Modify: `store/app/test/features/billing/presentation/scanning_workspace_test.dart`
- Modify: scanner-builder overrides found by `rg -n 'billingScannerBuilderProvider' app/test`

**Interfaces:**
- Consumes: `createBillingScannerController`, `BillingDrawerState`, and existing test scanner injection.
- Produces: `BarcodeScannerView(controller:, analysisEnabled:, onDetected:, compact:)` and a Billing scanner builder that receives the workspace-owned controller.

- [x] **Step 1: Write failing lifecycle tests**

Add widget tests proving:

```dart
testWidgets('billing retains one scanner controller across rebuilds', (tester) async {
  // Capture controllers passed to the overridden scanner builder.
  // Trigger a bill mutation/rebuild.
  // Assert every captured value is identical to the first.
});

testWidgets('review starts rejecting scanner callbacks before animation', (tester) async {
  // Start review, invoke the retained fake scan callback immediately,
  // and assert the billing repository receives no add-line mutation.
});
```

Add a cleanup test using an injected controller factory or controller seam that asserts page disposal invokes controller disposal exactly once and requests torch-off when needed.

- [x] **Step 2: Run the lifecycle and scanning tests**

Run:

```bash
../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_lifecycle_test.dart test/features/billing/presentation/scanning_workspace_test.dart
```

Expected: failures because Billing does not own or inject a controller.

- [x] **Step 3: Extend `BarcodeScannerView` without breaking other callers**

Add optional parameters:

```dart
final MobileScannerController? controller;
final bool analysisEnabled;
```

Pass `controller` into `MobileScanner`. `_handleCapture` returns before the gate when `analysisEnabled` is false. Preserve the existing internally-created controller behavior when none is supplied so non-Billing scanner surfaces remain compatible.

- [x] **Step 4: Change the Billing scanner builder seam**

Use this typedef:

```dart
typedef BillingScannerBuilder = Widget Function(
  MobileScannerController controller,
  bool analysisEnabled,
  ValueChanged<String> onDetected,
);
```

Update all test overrides to accept the three parameters while continuing to render their existing fake scanner widgets.

- [x] **Step 5: Own and dispose the controller in `BillingPage`**

Add one late-final controller created in `initState()` with `createBillingScannerController()`. Pass it through the scanner builder on every build. On disposal, turn the torch off when necessary, then dispose once. Do not call native start/stop from drawer drag callbacks in this phase.

Temporarily map the existing review control to `beginBillReview()` and its resume control to `finishBillReviewCollapse()` so the old layout remains usable until Phase 2.

- [x] **Step 6: Run affected presentation tests**

Run:

```bash
../.tooling/flutter/bin/dart format lib/features/scanner lib/features/billing/presentation test/features/billing test/widget_test.dart test/features/auth/presentation/rbac_navigation_test.dart
../.tooling/flutter/bin/flutter test test/features/scanner test/features/billing/presentation test/widget_test.dart test/features/auth/presentation/rbac_navigation_test.dart
```

Expected: all tests pass; no platform camera is required by widget tests.

- [x] **Step 7: Commit persistent ownership**

```bash
git add lib/features/scanner/presentation/barcode_scanner_view.dart lib/features/billing/presentation test/features/billing/presentation test/widget_test.dart test/features/auth/presentation/rbac_navigation_test.dart
git commit -m "refactor(billing): retain one scanner controller per workspace"
```

### Task 4: Phase 1 verification and handoff

**Files:**
- Modify: `docs/billing/plans/2026-10-16-camera-first-billing-phase-1-lifecycle-plan.md`
- Modify: `docs/PROJECT_PROGRESS.md`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: verified lifecycle foundation consumed by Phase 2.

- [x] **Step 1: Run static and focused verification**

```bash
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test test/features/billing/application/billing_workspace_controller_test.dart test/features/billing/presentation test/features/scanner
```

Expected: formatting exits 0, analyzer reports no issues, and every selected test passes.

- [x] **Step 2: Run the focused task-relevant suite (RAM guarded)**

Run: task-needed tests after checking available RAM: `test/features/scanner`, `test/features/billing/application/billing_workspace_controller_test.dart`, `test/features/billing/presentation`, `test/widget_test.dart`, `test/features/auth/presentation/rbac_navigation_test.dart`.

Expected: all task-relevant tests pass without exceeding RAM budget.

- [x] **Step 3: Refresh the project graph**

Run from repository root: `graphify update .`

Expected: graph update completes successfully.

- [x] **Step 4: Record the verified handoff**

Check completed boxes in this plan and update `docs/PROJECT_PROGRESS.md` with the branch, commits, exact commands/results, known risks, and next action: execute Phase 2 only after Phase 1 review.

- [x] **Step 5: Commit the Phase 1 handoff**

Run this commit from the repository root:

```bash
git add docs/billing/plans/2026-10-16-camera-first-billing-phase-1-lifecycle-plan.md docs/PROJECT_PROGRESS.md graphify-out
git commit -m "docs: record camera-first billing lifecycle verification"
```

