# Camera-First Billing Phase 2: Two-Detent Surface Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the vertical Billing screen with the approved edge-to-edge camera workspace and persistent collapsed/expanded bill drawer without changing billing behavior.

**Architecture:** A new `CameraFirstBillingWorkspace` composes a stable background scanner, safe-area header, scan guide, recent-bill rail, and `BillingBillDrawer` in one `Stack`. The drawer renders existing `BillCart` and action behavior at two deterministic detents; the controller from Phase 1 owns logical state while presentation owns animation completion.

**Tech Stack:** Flutter Material 3, Riverpod, `DraggableScrollableSheet`, existing Ink Ledger theme, `flutter_test`.

**Spec:** `docs/billing/specs/2026-10-16-camera-first-billing-workspace-design.md`

## Global Constraints

- Phase 1 must be implemented, reviewed, and green before this plan starts.
- Run commands from `app/`; Flutter is `../.tooling/flutter/bin/flutter`.
- Match mockups `docs/billing/assets/camera-first/04-research-backed-collapsed.png` and `05-research-backed-expanded.png` in hierarchy, not illustrative product imagery.
- Preserve current Billing mutations, permissions, quantity flows, suggestions, unknown-barcode recovery, checkout, recent bills, and stock-shortage behavior.
- Drawer has exactly two resting states and cannot be dismissed.
- The whole 64–80dp drawer header is one tap target; the handle and chevron are not separate semantics.
- Expanded bill is opaque; do not use full-screen blur or translucent cart rows.
- Minimum touch target is 48dp; test 360×640 and 200% text scale.
- Do not add dependencies or backend changes.

## Review Focus

- A short screen plus 200% text must keep active bill, total, Search, and Review & Pay reachable; Task 3 pins this layout.
- Dragging downward while the cart is scrolled must scroll content before collapsing; Task 2 pins nested-scroll ownership.
- Rapid taps during animation must settle at one requested detent without reversing unexpectedly; Task 2 pins transition idempotence.
- TalkBack must encounter one meaningful drawer-header action rather than handle, arrow, and label separately; Task 2 pins semantics.
- A permission-denied camera must not leave white-on-white overlays or remove bill controls; Task 3 pins fallback composition.

---

## File Map

- Create `store/app/lib/features/billing/presentation/workspace/camera_first_billing_workspace.dart` — stable `Stack` composition.
- Create `store/app/lib/features/billing/presentation/workspace/billing_bill_drawer.dart` — two-detent sheet and header semantics.
- Create `store/app/lib/features/billing/presentation/workspace/billing_camera_header.dart` — compact overlay header/status/torch.
- Create `store/app/lib/features/billing/presentation/workspace/billing_scan_guide.dart` — scan guide and status feedback independent of camera texture.
- Modify `store/app/lib/features/billing/presentation/workspace/recent_bill_bar.dart` — floating rail treatment and unchanged callbacks.
- Modify `store/app/lib/features/billing/presentation/workspace/bill_cart.dart` — accept the sheet-provided scroll controller.
- Modify `store/app/lib/features/billing/presentation/workspace/billing_action_bar.dart` — collapsed/expanded composition without behavioral changes.
- Refactor `store/app/lib/features/billing/presentation/billing_page.dart` — orchestration and routes only.
- Retire or reduce `billing_scanner_panel.dart` after equivalent states move into the new workspace components.

### Task 1: Build the camera-first composition shell

**Files:**
- Create: `store/app/lib/features/billing/presentation/workspace/camera_first_billing_workspace.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/billing_camera_header.dart`
- Create: `store/app/lib/features/billing/presentation/workspace/billing_scan_guide.dart`
- Test: `store/app/test/features/billing/presentation/camera_first_billing_workspace_test.dart`

**Interfaces:**
- Consumes: Phase 1 scanner widget/controller, active `Bill`, `ScannerStatus`, permissions, and callbacks already supplied by `BillingPage`.
- Produces: `CameraFirstBillingWorkspace`, a layout-only widget with stable keyed regions.

- [x] **Step 1: Write failing composition tests**

Define keys:

```dart
const billingCameraLayerKey = ValueKey('billing-camera-layer');
const billingOverlayHeaderKey = ValueKey('billing-overlay-header');
const billingScanGuideKey = ValueKey('billing-scan-guide');
const billingRecentBillsRailKey = ValueKey('billing-recent-bills-rail');
const billingDrawerKey = ValueKey('billing-drawer');
```

Test that all five regions coexist in one `Stack`, camera is the first painted child, and changing bill totals rebuilds the drawer without replacing the keyed camera layer.

- [x] **Step 2: Run the focused test**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/presentation/camera_first_billing_workspace_test.dart`

Expected: compilation failure because the widgets and keys do not exist.

- [x] **Step 3: Implement `CameraFirstBillingWorkspace`**

Use a constructor that receives widgets/callbacks rather than Riverpod:

```dart
const CameraFirstBillingWorkspace({
  required Widget scanner,
  required Bill activeBill,
  required ScannerStatus scannerStatus,
  required BillingDrawerState drawerState,
  required Widget drawer,
  required Widget recentBills,
  required VoidCallback onBack,
  required VoidCallback onToggleTorch,
  required VoidCallback onOpenMenu,
  super.key,
});
```

Compose one `Stack(fit: StackFit.expand)` with camera, status/header, fixed scan guide, recent bills above the collapsed extent, and drawer. Respect top/bottom safe areas without shrinking the camera texture.

- [x] **Step 4: Implement compact header and scan guide**

`BillingCameraHeader` displays Back, bill identity, textual scanner status, torch, and overflow. `BillingScanGuide` contains only guide geometry and status/confirmation overlays; it never owns camera lifecycle or billing mutations.

- [x] **Step 5: Run focused tests and commit**

```bash
../.tooling/flutter/bin/dart format lib/features/billing/presentation/workspace test/features/billing/presentation/camera_first_billing_workspace_test.dart
../.tooling/flutter/bin/flutter test test/features/billing/presentation/camera_first_billing_workspace_test.dart
git add lib/features/billing/presentation/workspace test/features/billing/presentation/camera_first_billing_workspace_test.dart
git commit -m "feat(billing): add camera-first workspace shell"
```

Expected: focused tests pass.

### Task 2: Implement the persistent two-detent bill drawer

**Files:**
- Create: `store/app/lib/features/billing/presentation/workspace/billing_bill_drawer.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/bill_cart.dart`
- Test: `store/app/test/features/billing/presentation/billing_bill_drawer_test.dart`

**Interfaces:**
- Consumes: `BillingDrawerState`, `Bill`, existing cart callbacks, `beginBillReview()`, and `finishBillReviewCollapse()`.
- Produces: `BillingBillDrawer` with tap, drag, nested-scroll, semantics, and animation-completion callbacks.

- [x] **Step 1: Write failing two-detent tests**

Cover these assertions:

```dart
expect(find.text('Review bill'), findsOneWidget);
expect(find.text('3 items · ₹420'), findsOneWidget);
expect(tester.getSemantics(find.byKey(billingDrawerHeaderKey)).label,
    contains('Review Bill 24'));
```

Tap the header and assert `onExpandRequested` fires once. Rebuild expanded, assert `Back to scanning`, then tap and assert `onCollapseRequested` fires once. Drag to an intermediate extent, settle, and assert it snaps to the nearest of only the collapsed/expanded extents. With cart scroll offset greater than zero, a downward drag changes scroll offset rather than requesting collapse.

- [x] **Step 2: Run the focused drawer test**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_bill_drawer_test.dart`

Expected: compilation failure because the drawer does not exist.

- [x] **Step 3: Implement `BillingBillDrawer`**

Use this public contract:

```dart
const BillingBillDrawer({
  required BillingDrawerState state,
  required Bill bill,
  required Widget collapsedConfirmation,
  required Widget expandedCart,
  required Widget actions,
  required VoidCallback onExpandRequested,
  required VoidCallback onCollapseRequested,
  required VoidCallback onCollapseAnimationCompleted,
  super.key,
});
```

Use `DraggableScrollableSheet` with `snap: true`, `shouldCloseOnMinExtent: false`, and exactly two snap extents derived from layout. The presentation callback requests logical expansion at transition start; `onCollapseAnimationCompleted` removes the pause reason only after the collapsed extent settles.

- [x] **Step 4: Implement one semantic header target**

Create `billingDrawerHeaderKey`. Exclude drag-handle and chevron semantics. The parent semantics expose `button: true`, `expanded`, and the state-dependent labels from the specification. Header height remains within 64–80dp at normal text scale and grows rather than clips at 200%.

- [x] **Step 5: Give `BillCart` the sheet scroll controller**

Add:

```dart
final ScrollController? scrollController;
```

Use the supplied controller for the expanded line list. Existing callers may omit it. Preserve keys, quantity callbacks, shortage markers, and line highlighting.

- [x] **Step 6: Run drawer, cart, and shortage tests**

```bash
../.tooling/flutter/bin/dart format lib/features/billing/presentation/workspace test/features/billing/presentation
../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_bill_drawer_test.dart test/features/billing/presentation/stock_shortage_cart_test.dart
```

Expected: all tests pass.

- [x] **Step 7: Commit the drawer**

```bash
git add lib/features/billing/presentation/workspace/billing_bill_drawer.dart lib/features/billing/presentation/workspace/bill_cart.dart test/features/billing/presentation/billing_bill_drawer_test.dart test/features/billing/presentation/stock_shortage_cart_test.dart
git commit -m "feat(billing): add persistent two-state bill drawer"
```

### Task 3: Integrate the surface into `BillingPage`

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/recent_bill_bar.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_action_bar.dart`
- Modify or remove: `store/app/lib/features/billing/presentation/workspace/billing_scanner_panel.dart`
- Modify: `store/app/test/features/billing/presentation/billing_page_test.dart`
- Modify: `store/app/test/features/billing/presentation/multiple_bills_test.dart`
- Modify: `store/app/test/features/billing/presentation/billing_permissions_test.dart`

**Interfaces:**
- Consumes: Tasks 1–2 and all existing Billing callbacks.
- Produces: the user-visible camera-first workspace with behavior parity.

- [x] **Step 1: Write failing page-state tests**

Add tests that:

- collapsed state shows camera, active bill, recent bills, last-added confirmation, Search, and Review & Pay;
- tapping `Review bill` expands, pauses scanner, and exposes cart lines;
- tapping `Back to scanning` animates closed and resumes only after settle;
- selecting another draft while collapsed preserves the correct active target;
- permissions still hide or disable create, edit, cancel, and checkout actions exactly as before.

- [x] **Step 2: Run focused page regressions**

```bash
../.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_page_test.dart test/features/billing/presentation/multiple_bills_test.dart test/features/billing/presentation/billing_permissions_test.dart
```

Expected: failures against the old vertical layout and missing drawer controls.

- [x] **Step 3: Refactor `BillingPage` to orchestration only**

Replace its top-level `Column` layout with `CameraFirstBillingWorkspace`. Preserve methods that own routes and mutation intents. Pass existing `BillCart`, recent bills, search, checkout, quantity, unknown-code, suggestion, and permission callbacks into the new components rather than duplicating their logic.

- [x] **Step 4: Adapt recent bills and actions to overlay placement**

Keep existing keys and callbacks. Change only layout/visual treatment needed for the floating rail and drawer actions. The active rail item includes bill number and total and is distinguishable without color alone.

- [x] **Step 5: Retire obsolete scanner-panel composition**

Move remaining status logic into `BillingScanGuide`/header. Delete `billing_scanner_panel.dart` only if no active import remains; otherwise reduce it to a compatibility wrapper with no lifecycle ownership. Verify with:

Run: `rg -n 'BillingScannerPanel|billing_scanner_panel' lib test`

Expected: either zero results after deletion or only intentional compatibility references named in the commit.

- [x] **Step 6: Run focused presentation regressions and commit**

```bash
../.tooling/flutter/bin/dart format lib/features/billing/presentation test/features/billing/presentation
../.tooling/flutter/bin/flutter test test/features/billing/presentation
git add lib/features/billing/presentation test/features/billing/presentation
git commit -m "feat(billing): adopt camera-first billing surface"
```

Expected: all Billing presentation tests pass.

### Task 4: Responsive and accessibility proof

**Files:**
- Create: `store/app/test/features/billing/presentation/camera_first_billing_accessibility_test.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_bill_drawer.dart`
- Modify: `store/app/lib/features/billing/presentation/workspace/billing_camera_header.dart`

**Interfaces:**
- Consumes: integrated Phase 2 surface.
- Produces: verified 360×640, 200% text, TalkBack semantics, and reduced-motion behavior.

- [x] **Step 1: Add failing accessibility and layout tests**

At a 360×640 surface with `textScaler: const TextScaler.linear(2)` assert no render exception and visibility of active bill, total, drawer action, Search, and Review & Pay. Inspect semantics to assert one drawer header node with the correct expanded state and no separately focusable handle/chevron. With animations disabled, assert state transition and focus restoration still complete.

- [x] **Step 2: Run the new test**

Run: `../.tooling/flutter/bin/flutter test test/features/billing/presentation/camera_first_billing_accessibility_test.dart`

Expected: fail until responsive wrapping/scrolling and semantics are complete.

- [x] **Step 3: Fix layout and semantics without changing hierarchy**

Allow drawer summary/actions to wrap or grow. Keep critical actions reachable above gesture insets. Use `Semantics(container: true, button: true, expanded: ...)`, `ExcludeSemantics` on decoration, and `MediaQuery.disableAnimations` for reduced-motion timing.

- [x] **Step 4: Run Phase 2 verification**

```bash
../.tooling/flutter/bin/dart format --output=none --set-exit-if-changed lib test
../.tooling/flutter/bin/flutter analyze
../.tooling/flutter/bin/flutter test test/features/billing/presentation test/features/billing/application/billing_workspace_controller_test.dart
```

Expected: no formatting changes, no analyzer issues, all selected tests pass.

- [x] **Step 5: Commit accessibility hardening**

```bash
git add lib/features/billing/presentation test/features/billing/presentation
git commit -m "test(billing): harden camera-first surface accessibility"
```

### Task 5: Phase 2 handoff

**Files:**
- Modify: `docs/billing/plans/2026-10-16-camera-first-billing-phase-2-surface-plan.md`
- Modify: `docs/PROJECT_PROGRESS.md`

**Interfaces:**
- Consumes: completed Phase 2.
- Produces: reviewed surface ready for flow hardening.

- [x] **Step 1: Run the complete Flutter suite**

Run: `../.tooling/flutter/bin/flutter test`

Expected: all tests pass.

- [x] **Step 2: Refresh the graph**

Run from repository root: `graphify update .`

Expected: graph update succeeds.

- [x] **Step 3: Record evidence and next action**

Check completed boxes and update `docs/PROJECT_PROGRESS.md` with commits, commands/results, screenshots or golden references if produced, remaining device risks, and next action: Phase 3.

- [x] **Step 4: Commit the handoff**

Run this commit from the repository root:

```bash
git add docs/billing/plans/2026-10-16-camera-first-billing-phase-2-surface-plan.md docs/PROJECT_PROGRESS.md graphify-out
git commit -m "docs: record camera-first billing surface verification"
```
