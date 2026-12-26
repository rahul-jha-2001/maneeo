# Billing Scanner Review Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the six post-implementation review findings without changing the intended camera-first billing workflow.

**Architecture:** Keep camera ownership inside the scanner that is actually rendered, make resume recovery independent from data refresh success, and serialize every draft-outbox push through one coordinator lane. Reuse the existing disclosure and semantics components instead of adding parallel UI systems.

**Tech Stack:** Flutter, Dart, Riverpod, `mobile_scanner`, `camera`, Flutter widget tests.

**Spec:** `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`

## Global Constraints

- Preserve exactly one active native camera implementation at a time.
- A failed data refresh must not leave the camera paused.
- Permission-denied UI clears only after camera activation succeeds.
- Preserve ascending device-sequence order for every outbox push.
- Keep one scanner-status live region; do not introduce duplicate announcements.
- Use `../.tooling/flutter/bin/flutter` from `app/` for verification.

## Review Focus

- Resume while the single-camera scanner is enabled must not start the unused `MobileScannerController`.
- Returning from Settings without granting permission must retain the denial action; granting it must clear the action.
- A thrown or false refresh result must not strand the background pause lease.
- A normal sync requested after checkout starts must wait until checkout finishes pushing and pulling.
- Unacknowledged installs must not construct a camera at any scanner entry point.

---

### Task 1: Do not restart the unused mobile scanner

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:191-325`
- Test: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`

**Interfaces:**
- Consumes: `autoSuggestEnabledProvider`, `suggestionsEnabledProvider`, `CameraLifecycle.setActive(bool)`.
- Produces: a private `bool get _usesSingleCameraScanner` decision used by resume and recovery.

- [ ] Add a failing widget test named `resume in single-camera mode does not activate the unused mobile scanner`. Enable both suggestion providers, inject `_FakeCameraLifecycle`, pause/resume the app, and assert that the external lifecycle receives no activation request while the rendered single-camera scanner remains present.
- [ ] Run `../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_lifecycle_test.dart --plain-name "resume in single-camera mode does not activate the unused mobile scanner"`; expect failure because `_resumeAfterRefresh()` currently calls the external lifecycle unconditionally.
- [ ] Add `_usesSingleCameraScanner` to `BillingPage` and branch `_resumeAfterRefresh()` and non-single-camera recovery so `_cameraLifecycle.setActive(true)` is called only when `BarcodeScannerView` is the active implementation. The single-camera widget continues to own its own lifecycle.
- [ ] Run the focused lifecycle test; expect PASS.
- [ ] Commit as `fix: avoid restarting inactive billing camera`.

### Task 2: Clear permission denial only after successful recovery

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:300-430`
- Modify: `store/app/lib/features/scanner/presentation/single_camera_scanner.dart:43-210`
- Test: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`
- Test: `store/app/test/features/scanner/presentation/single_camera_scanner_lifecycle_test.dart`

**Interfaces:**
- Consumes: `CameraFailureSink`, `BillingWorkspaceController.clearCameraFailure()`.
- Produces: nullable success/failure reporting from `SingleCameraScanner.onCameraFailure`.

- [ ] Add two failing tests: `successful Settings resume clears permission denial` and `failed Settings resume keeps permission denial`. Assert both workspace state and presence of the `Open settings` action.
- [ ] Add a single-camera lifecycle test asserting that a successful restart reports `null` after an earlier permission failure.
- [ ] Run both test files and confirm the new assertions fail.
- [ ] Change `SingleCameraScanner.onCameraFailure` from `ValueChanged<CameraFailure>?` to `CameraFailureSink?`, and publish both failure and `null` from `_recordFailure`. Keep the existing rule that a restart failure cannot overwrite a permission denial.
- [ ] In the external-scanner resume path, call `clearCameraFailure()` only after `setActive(true)` returns true for the current lifecycle generation. Do not clear before activation, on `false`, or on an exception.
- [ ] Run both focused test files; expect PASS.
- [ ] Commit as `fix: clear camera denial after verified recovery`.

### Task 3: Resume the camera even when billing refresh fails

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart:300-334`
- Test: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`

**Interfaces:**
- Consumes: `BillingWorkspaceController.refresh()`, `ScannerPauseLease.release()`.
- Produces: resume flow in which camera recovery and data refresh have independent outcomes.

- [ ] Add parameterized widget tests for `refresh()` returning false and throwing. In both cases assert that camera activation is attempted, the background pause lease is released after activation, and scanning is no longer paused.
- [ ] Add a test proving that camera activation failure still retains the pause lease and recovery UI.
- [ ] Run the named tests; expect the refresh-failure cases to fail because `_resumeAfterRefresh()` returns early.
- [ ] Refactor `_resumeAfterRefresh()` so it records the refresh outcome but always proceeds to camera activation for the current generation. Release the background lease after verified camera activation; trigger resume draft sync only when the page is mounted and recovery completes. Leave refresh error presentation to the existing workspace/sync state.
- [ ] Run `../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_lifecycle_test.dart`; expect PASS.
- [ ] Commit as `fix: recover billing camera after refresh failure`.

### Task 4: Serialize checkout and background draft synchronization

**Files:**
- Modify: `store/app/lib/features/offline/application/draft_sync_controller.dart:120-340`
- Test: `store/app/test/features/offline/application/draft_sync_controller_test.dart:731-930`

**Interfaces:**
- Produces: private `Future<T> _runExclusive<T>(Future<T> Function() operation)` used by both `_run(...)` and the checkout drain.
- Preserves: public `synchronize(...) -> Future<DraftSyncRunResult>` and `synchronizeForCheckout(String) -> Future<bool>` signatures.

- [ ] Add a failing concurrency test named `normal synchronization requested during checkout waits for checkout`. Gate the first checkout push, invoke `synchronize()`, assert only one push is active, release the gate, and assert the log order is checkout pushes/pull followed by normal synchronization.
- [ ] Add the inverse test: checkout requested during a normal run waits, then drains the target without interleaving.
- [ ] Run the two tests; expect the first to fail because checkout is not registered in `_inFlight` and a new normal run can start.
- [ ] Add a small FIFO exclusive queue inside `DraftSyncController`. Route the actual normal run and the entire checkout authorization/recover/push/pull sequence through it. Retain normal-run coalescing and the guaranteed local-mutation follow-up, but remove `_awaitInFlight()` as the checkout synchronization mechanism.
- [ ] Assert `isSynchronizing` stays true while queued work is executing and returns false after the final operation.
- [ ] Run `../.tooling/flutter/bin/flutter test test/features/offline/application/draft_sync_controller_test.dart`; expect PASS.
- [ ] Commit as `fix: serialize checkout with draft synchronization`.

### Task 5: Restore camera disclosure at every scanner entry point

**Files:**
- Modify: `store/app/lib/features/inventory/presentation/barcode_capture_page.dart:1-45`
- Modify: `store/app/lib/features/stores/presentation/store_detail_page.dart:305-335`
- Test: `store/app/test/features/inventory/presentation/product_form/product_identity_step_test.dart`
- Test: `store/app/test/features/stores/presentation/store_detail_page_test.dart`

**Interfaces:**
- Consumes: `CameraDisclosureGate` and the existing install-wide acknowledgement preference.

- [ ] Add tests proving an unacknowledged inventory scan and payment-QR scan show `cameraDisclosureCopy` and do not build `BarcodeScannerView`.
- [ ] Add acknowledged-path tests proving each scanner builds immediately after the shared preference reports true.
- [ ] Run the two test files; expect the unacknowledged cases to fail.
- [ ] Wrap the inventory scanner builder result in `CameraDisclosureGate` with purpose `scan a product barcode`. Wrap `_QrScanDialog`'s scanner in the same gate with purpose `scan a payment QR code`. Do not put the gate back inside `BarcodeScannerView`, because Billing already gates its shared scanner slot.
- [ ] Run the focused tests; expect PASS.
- [ ] Commit as `fix: gate all camera scanner entry points`.

### Task 6: Announce review mode without adding a second live region

**Files:**
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_scan_guide.dart:20-55`
- Test: `store/app/test/features/billing/presentation/camera_first_billing_accessibility_test.dart`

**Interfaces:**
- Produces: the existing `BillingScanGuide` live region remains mounted in expanded mode with label `Scanner paused. Review mode` while visual scan-guide content stays hidden.

- [ ] Add a failing accessibility test that expands the bill drawer and asserts exactly one live region whose label contains `Scanner paused` and `Review mode`.
- [ ] Run the named accessibility test; expect failure because expanded mode currently returns `SizedBox.shrink()` and the header copy is excluded from semantics.
- [ ] In expanded mode, return `_announced(label: 'Scanner paused. Review mode', child: const SizedBox.shrink())` instead of removing the guide entirely. Do not use `Offstage`, which would also remove its semantics. Keep `BillingCameraHeader` visually unchanged and excluded from semantics so it does not create a duplicate announcement.
- [ ] Run `../.tooling/flutter/bin/flutter test test/features/billing/presentation/camera_first_billing_accessibility_test.dart`; expect PASS and exactly one live region.
- [ ] Commit as `fix: announce billing review mode accessibly`.

### Final Verification

- [ ] Run `../.tooling/flutter/bin/dart format --set-exit-if-changed lib test` from `app/`.
- [ ] Run `../.tooling/flutter/bin/flutter analyze` from `app/`.
- [ ] Run `../.tooling/flutter/bin/flutter test test/features/scanner test/features/billing test/features/offline` from `app/`.
- [ ] Run `../.tooling/flutter/bin/flutter test` from `app/`; expect 1,281 passing and 3 skipped or an explained count change from the new tests.
- [ ] On Android, verify denial, Settings grant, Settings no-grant, refresh failure, five background/resume cycles, and both scanner modes.
- [ ] Run `graphify update .` from the repository root.
