# Camera-First Billing Phase 3: Flow Integration and Release Hardening Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prove every Billing child flow, bill switch, lifecycle transition, error state, and target-device performance path remains safe in the camera-first workspace.

**Architecture:** Existing route helpers continue to own quantity, option, search, unknown-barcode, suggestion, and checkout flows. This phase centralizes their pause-reason acquisition/release around the two-state drawer, adds race and lifecycle regressions, isolates camera rebuilds, and completes bounded device verification before release.

**Tech Stack:** Flutter, Riverpod, `mobile_scanner`, Android physical-device tooling, `flutter_test`, Flutter DevTools/performance overlay as needed.

**Spec:** `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`

## Global Constraints

- Phases 1 and 2 must be implemented, reviewed, and green before this plan starts.
- Run commands from `app/`; Flutter is `../.tooling/flutter/bin/flutter`.
- No backend changes, offline queues, new billing rules, or unrelated feature work.
- Every child surface acquires its pause reason before opening and releases only its own reason after dismissal.
- Search or keyboard entry returns to expanded review; it never silently resumes scanning.
- Checkout never resumes scanning behind payment or success surfaces.
- Bill switching preserves the captured `ScanSession` target and never redirects a mutation.
- Device verification is required; simulator/widget evidence alone cannot complete this phase.

## Review Focus

- Route exceptions or programmatic dismissals must release exactly the pause reason they acquired; Task 1 tests `try/finally` behavior.
- Keyboard dismissal must not collapse the drawer and reactivate scanning; Task 1 pins the return state.
- A checkout success that removes the final draft must not resume until a replacement draft is selected; Task 1 pins this transition.
- Background/resume during drawer animation or bill switching must not start two camera sessions; Task 2 pins the race.
- A long session on a low-tier device may overheat despite green widget tests; Task 4 makes thermal evidence a release requirement.

---

## File Map

- Modify `store/app/lib/features/billing/presentation/billing_page.dart` — centralized child-flow pause helpers and Back hierarchy.
- Modify `store/app/lib/features/billing/application/billing_workspace_controller.dart` — any missing bill-switch/mutation pause integration revealed by tests.
- Modify `store/app/lib/features/billing/application/billing_workspace_state.dart` — only if an explicit, non-overlapping reason is required.
- Modify `store/app/lib/features/billing/presentation/workspace/camera_first_billing_workspace.dart` — camera subtree repaint isolation and unavailable state.
- Modify `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart` — bounded lifecycle fixes only.
- Extend existing Billing presentation/controller tests rather than creating parallel duplicate suites.
- Create `docs/billing/verification/2026-10-16-camera-first-billing-device-checklist.md` — evidence record for physical testing.

### Task 1: Unify child-flow pause and return behavior

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`
- Modify: `store/app/test/features/billing/presentation/quantity_sheet_test.dart`
- Modify: `store/app/test/features/billing/presentation/checkout_flow_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_page_test.dart`

**Interfaces:**
- Consumes: Phase 1 reason set and Phase 2 drawer state.
- Produces: one exception-safe route helper and consistent post-route drawer/scanner state.

- [x] **Step 1: Write failing child-flow lifecycle tests**

Cover quantity/option selection, product search, unknown barcode, suggestion capture, and checkout. For each flow assert the reason exists before its route is visible, remains during the route, and is removed after success, cancellation, and thrown error without clearing `billExpanded` or `backgrounded`.

Add these critical assertions:

```dart
expect(state.drawerState, BillingDrawerState.expanded);
expect(state.isScannerPaused, isTrue); // after keyboard/search closes
```

For successful checkout of the last draft, assert scanning remains paused until `createOrReuseEmptyDraft()` selects an active draft.

- [x] **Step 2: Run the focused lifecycle tests**

```bash
../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_lifecycle_test.dart test/features/billing/presentation/quantity_sheet_test.dart test/features/billing/presentation/checkout_flow_test.dart test/features/billing/presentation/billing_page_test.dart
```

Expected: at least the new route-error, keyboard return, and final-draft assertions fail.

- [x] **Step 3: Introduce one exception-safe route wrapper**

Add a private helper to `_BillingPageState`:

```dart
Future<T?> _runPausedRoute<T>({
  required ScannerPauseReason reason,
  required Future<T?> Function() open,
  bool keepBillExpanded = true,
});
```

It acquires the reason before invoking `open`, releases only that reason in `finally`, and leaves the bill expanded when `keepBillExpanded` is true. Migrate existing manual `pauseScanner`/`resumeScanner` pairs to this helper one route at a time.

- [x] **Step 4: Make checkout completion wait for a valid target**

Keep `checkoutOpen` until success UI is dismissed and either a remaining draft or newly created/reused draft is active. Do not remove another reason. Preserve existing uncertain-network idempotency behavior.

- [x] **Step 5: Run focused tests and commit**

```bash
../.tooling/flutter/bin/dart format lib/features/billing/presentation/billing_page.dart test/features/billing/presentation
../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_lifecycle_test.dart test/features/billing/presentation/quantity_sheet_test.dart test/features/billing/presentation/checkout_flow_test.dart test/features/billing/presentation/billing_page_test.dart
git add lib/features/billing/presentation/billing_page.dart test/features/billing/presentation
git commit -m "fix(billing): serialize camera pauses across child flows"
```

Expected: all selected tests pass.

### Task 2: Prove bill-switch and lifecycle race safety

**Files:**
- Modify: `store/app/lib/features/billing/application/billing_workspace_controller.dart`
- Modify: `store/app/test/features/billing/application/billing_workspace_controller_test.dart`
- Modify: `store/app/test/features/billing/presentation/multiple_bills_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`

**Interfaces:**
- Consumes: immutable `ScanSession`, store operation token/generation, persistent scanner controller.
- Produces: regression proof for switching, backgrounding, and in-flight callbacks.

- [x] **Step 1: Add failing race tests**

Add controller/widget tests for:

- detection accepted for Bill A, review opens before lookup returns: no mutation occurs;
- add mutation submitted for Bill A, UI switches to Bill B: result never modifies Bill B;
- rapid A→B→A selection: only the final loaded identity resumes scanning;
- background during expansion, then collapse before resume: `backgrounded` keeps scanner paused;
- foreground during bill switch: no scanner-ready state until the switch settles;
- store switch: old controller callbacks and sessions are discarded.

- [x] **Step 2: Run controller and multi-bill tests**

```bash
../.tooling/flutter/bin/flutter test test/features/billing/application/billing_workspace_controller_test.dart test/features/billing/presentation/multiple_bills_test.dart test/features/billing/presentation/billing_lifecycle_test.dart
```

Expected: any missing transition fails deterministically; existing safe paths remain green.

- [x] **Step 3: Apply the smallest controller corrections**

Use existing operation tokens, captured bill/store/version/generation, and pause reasons. Add no global lock and no automatic mutation retry. If bill switching needs an explicit reason, add one named `billSwitching`; otherwise keep the existing `ScannerStatus.switchingBill` only when tests prove it suppresses callbacks for the entire transition.

- [x] **Step 4: Run tests and commit race coverage**

```bash
../.tooling/flutter/bin/dart format lib/features/billing/application test/features/billing/application test/features/billing/presentation
../.tooling/flutter/bin/flutter test test/features/billing/application/billing_workspace_controller_test.dart test/features/billing/presentation/multiple_bills_test.dart test/features/billing/presentation/billing_lifecycle_test.dart
git add lib/features/billing/application test/features/billing/application test/features/billing/presentation/multiple_bills_test.dart test/features/billing/presentation/billing_lifecycle_test.dart
git commit -m "test(billing): prevent scanner races across bill lifecycle"
```

Expected: all selected tests pass.

### Task 3: Harden camera fallback, Back, torch, and rebuild isolation

**Files:**
- Modify: `store/app/lib/features/billing/presentation/workspace/camera_first_billing_workspace.dart`
- Modify: `store/app/lib/features/scanner/presentation/barcode_scanner_view.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/test/features/billing/presentation/camera_first_billing_workspace_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_lifecycle_test.dart`
- Modify: `store/app/test/features/billing/presentation/scanning_workspace_test.dart`

**Interfaces:**
- Consumes: integrated workspace and page-owned controller.
- Produces: safe unavailable state, ordered Back behavior, torch cleanup, and stable camera subtree.

- [x] **Step 1: Add failing hardening tests**

Test:

- camera permission denial leaves Search, drawer header, and Review & Pay reachable;
- Back closes quantity/search/checkout before collapsing the drawer;
- Back on expanded drawer collapses without leaving Billing;
- Back on collapsed drawer invokes the existing workspace navigation callback;
- cart quantity and total updates do not replace the keyed scanner widget/controller;
- leaving Billing turns off torch and disposes once.

- [x] **Step 2: Run focused hardening tests**

```bash
../.tooling/flutter/bin/flutter test test/features/billing/presentation/camera_first_billing_workspace_test.dart test/features/billing/presentation/billing_lifecycle_test.dart test/features/billing/presentation/scanning_workspace_test.dart
```

Expected: new Back/fallback/isolation assertions fail before hardening.

- [x] **Step 3: Implement ordered Back behavior**

Use `PopScope` at the Billing route boundary. Child routes remain Navigator-owned. When the route receives Back with no child route, collapse expanded review first; only invoke workspace exit while collapsed.

- [x] **Step 4: Isolate camera rendering and finish fallback behavior**

Keep the scanner child keyed and wrap repaint-heavy independent layers appropriately. Do not introduce `GlobalKey` reparenting or cache camera frames. Render camera-unavailable content beneath the same header/drawer stack and preserve manual actions.

- [x] **Step 5: Run tests and commit hardening**

```bash
../.tooling/flutter/bin/dart format lib/features/billing/presentation lib/features/scanner/presentation test/features/billing/presentation
../.tooling/flutter/bin/flutter test test/features/billing/presentation/camera_first_billing_workspace_test.dart test/features/billing/presentation/billing_lifecycle_test.dart test/features/billing/presentation/scanning_workspace_test.dart
git add lib/features/billing/presentation lib/features/scanner/presentation test/features/billing/presentation
git commit -m "fix(billing): harden camera-first navigation and fallback"
```

Expected: all selected tests pass.

### Task 4: Automated release verification

**Files:**
- Modify: affected tests only when verification exposes a real regression.

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: clean repository-wide automated evidence before device testing.

- [x] **Step 1: Scan for superseded state and unsafe effects**

```bash
rg -n 'isCameraCollapsed|toggleCameraCollapsed|manualReview' lib test
rg -n 'BackdropFilter|returnImage:\s*true' lib/features/billing lib/features/scanner
```

Expected: zero superseded-state matches and zero prohibited effect/configuration matches.

- [x] **Step 2: Run formatting and analysis**

```bash
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
```

Expected: both commands exit 0; analyzer reports no issues.

- [x] **Step 3: Run all Billing and scanner tests**

```bash
../.tooling/flutter/bin/flutter test test/features/billing test/features/scanner
```

Expected: all tests pass.

- [x] **Step 4: Run the complete Flutter suite**

Run: `../.tooling/flutter/bin/flutter test`

Expected: all tests pass.

### Task 5: Physical-device release gate

**Files:**
- Create: `docs/billing/verification/2026-10-16-camera-first-billing-device-checklist.md`

**Interfaces:**
- Consumes: debug build connected to the local backend and an Android phone.
- Produces: dated, device-specific pass/fail evidence; unresolved failures block completion.

- [x] **Step 1: Create the evidence table**

Record device model, Android version, display size, font scale, app commit, backend commit, analysis resolution, auto-zoom setting, start/end battery, start/peak temperature when available, and each checklist result from specification section 11.

- [x] **Step 2: Build and install the debug app**

From `app/`:

```bash
../.tooling/flutter/bin/flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8000
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb reverse tcp:8000 tcp:8000
```

Expected: build and install succeed; device reaches the locally running backend.

- [x] **Step 3: Execute functional and accessibility checks**

Complete every functional/accessibility item in the specification: scan-window alignment, barcode basket, dedupe/re-entry, expand-after-detection, three-bill switching, every child overlay, lifecycle, Back, gesture insets, keyboard, TalkBack, switch access, reduced motion, and 200% text.

Expected: zero wrong-bill additions, zero held-frame duplicates, no unreachable critical action, and at least 95% intentional re-entry rescans.

- [x] **Step 4: Execute the 20–30 minute performance run**

Perform continuous realistic scanning, bill switching, cart review, and checkout with torch both off and briefly on. Record median confirmed-add feedback, preview smoothness, resume delay, temperature, and battery trend. Compare `1280×720` against `1920×1080`; test auto-zoom off/on with the same barcode basket.

Expected: retain the lowest-cost configuration meeting reliability targets; any heat, stall, or black-preview failure remains open and blocks completion.

- [x] **Step 5: Record final configuration decision**

Write the chosen resolution, auto-zoom default, measured drawer extent, animation duration, and pause-versus-stop decision with evidence. Do not state that untested configurations passed.

### Task 6: Documentation and final handoff

**Files:**
- Modify: `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`
- Modify: all three `2026-10-16-camera-first-billing-*-plan.md` files
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/README.md`

**Interfaces:**
- Consumes: automated and physical verification evidence.
- Produces: canonical implemented status and next action.

- [x] **Step 1: Update status accurately**

Mark the design implemented only if every automated and physical gate passed. Check completed task boxes, link the device evidence, record commits and commands/results, and list any deliberately deferred measured behavior.

- [x] **Step 2: Refresh the project graph**

Run from repository root: `graphify update .`

Expected: graph update succeeds.

- [x] **Step 3: Verify documentation diff**

Run: `git diff --check`

Expected: exit 0 with no whitespace errors.

- [x] **Step 4: Commit the release handoff**

Run this commit from the repository root:

```bash
git add docs/billing docs/PROJECT_PROGRESS.md docs/README.md graphify-out
git commit -m "docs: complete camera-first billing verification"
```
