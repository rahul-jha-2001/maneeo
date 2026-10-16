# Camera-First Billing Workspace Design

> **Status:** Implemented and Verified  
> **Date:** 2026-10-16  
> **Repository:** `unknown` (Flutter mobile application)  
> **Mode:** Operate — repeated, one-handed counter work under interruption  
> **Verification Evidence:** [Device Checklist](../verification/2026-10-16-camera-first-billing-device-checklist.md)

## 1. Purpose and authority

This specification replaces the current split vertical Billing layout with a full-screen camera workspace and a persistent two-state bill drawer. It changes Flutter presentation and camera lifecycle only. Billing, inventory, checkout, idempotency, product-selection, and backend contracts remain authoritative and unchanged.

Read the following inputs in order:

1. [This specification](2026-10-16-camera-first-billing-workspace-design.md)
2. [Camera-first Billing UX research](../../../reports/Camera%20first%20billing%20UX.md)
3. [Billing workspace and multiple-bill research](../research/2026-10-10-billing-workspace-scanning-and-multiple-bills-ux-research.md)
4. [Flutter Billing workspace and checkout specification](2026-10-10-flutter-billing-workspace-and-checkout-implementation-spec.md)
5. [Collapsed research-backed mockup](../assets/camera-first/04-research-backed-collapsed.png)
6. [Expanded research-backed mockup](../assets/camera-first/05-research-backed-expanded.png)

This document is normative for behavior, state, hierarchy, copy, accessibility, and failure handling. The mockups are normative for direction and hierarchy, not pixel-perfect geometry or illustrative product photography.

## 2. Outcome

The cashier can keep the camera aimed at products while always seeing which bill will receive the next scan, the current item count and total, the last confirmed addition, manual search, and the route to checkout. The cashier can open the bill into an opaque review surface, edit it safely while barcode analysis is paused, and return to scanning with one tap, drag, or Android Back action.

Success means:

- scanning owns the dominant screen area;
- the bill never disappears or becomes an unrelated page;
- opening the bill cannot add an accidental product;
- closing one overlay cannot resume scanning while another pause condition remains;
- bill switching cannot redirect an accepted scan;
- camera denial never removes search, bill editing, or checkout;
- the interface remains usable at 200% font scale and with TalkBack; and
- the camera is not recreated during ordinary drawer movement.

## 3. Scope

### Included

- Edge-to-edge Billing camera preview.
- Persistent two-detent bill drawer: `collapsed` and `expanded`.
- Research-backed collapsed and expanded layouts.
- Stable active-bill identity, recent-bill rail, last-added confirmation, search, and checkout access.
- Explicit scanner pause/resume integration with drawer state.
- One workspace-owned `MobileScannerController` with explicit configuration.
- Android Back, keyboard, system inset, TalkBack, reduced-motion, and 200% text behavior.
- Widget, controller, lifecycle, accessibility, performance, and physical-device verification.

### Excluded

- Backend changes or new endpoints.
- New billing, checkout, inventory, customer, or settlement rules.
- Offline billing or cache synchronization.
- Changes to selling-option or measured-quantity decisions.
- Auto-zoom as an unconditional release behavior; it remains device-tested and feature-gated.
- Tablet-specific layout work.
- Brand-name, logo, or illustration work.

## 4. Interaction model

### 4.1 Exactly two stable drawer states

```dart
enum BillingDrawerState { collapsed, expanded }
```

The drawer is persistent and cannot be dismissed. It may animate between its two detents, but it must never settle at an arbitrary height.

| State | Cashier goal | Drawer contents | Scanner |
|---|---|---|---|
| `collapsed` | Aim, scan, confirm, switch bill | Active bill, item count, total, `Review bill`, last-added confirmation, search, payment action | Active if no pause reason remains |
| `expanded` | Inspect and edit the cart | `Back to scanning`, bill lines, quantities, stock errors, total, search, payment action | Analysis paused |

The collapsed drawer occupies the minimum height required by its content and system insets. The initial target is approximately 24–28% of a 360×640-class screen, but content and accessibility take precedence over a fixed fraction.

The expanded drawer occupies the available height below the safe-area header while retaining only a shallow, dimmed camera context strip. Its surface is opaque.

### 4.2 Drawer header contract

The entire drawer header is one 64–80 logical-pixel-high tap target.

Collapsed header:

- visible label: `Review bill`;
- supporting summary: `<count> items · ₹<total>`;
- upward chevron;
- accessibility action: expand;
- semantic label example: `Review Bill 24, 3 items, total 420 rupees`.

Expanded header:

- visible label: `Back to scanning`;
- downward chevron;
- accessibility action: collapse;
- semantic label example: `Collapse Bill 24 and resume scanner`.

The drag handle and chevron are decorative children of this single semantic control. They must not create duplicate TalkBack focus targets. Dragging accelerates the interaction; tapping is the guaranteed alternative.

### 4.3 Gesture, scrolling, and Back behavior

- A tap anywhere on the drawer header toggles the state.
- An upward drag from the collapsed header expands it.
- A downward drag collapses only when the expanded line list is already at its top.
- Inner bill scrolling becomes active only after the drawer reaches `expanded`.
- Android Back resolves in this order:
  1. close the topmost quantity, selling-option, search, unknown-barcode, checkout, or confirmation surface;
  2. collapse the expanded bill;
  3. leave Billing.
- Predictive Back, where available, follows the same hierarchy.

## 5. Screen contract

### 5.1 Collapsed scanning state

The screen contains, from back to front:

1. Edge-to-edge live camera preview.
2. A fixed scan guide wholly above the drawer.
3. Safe-area Billing header with Back, active bill identity, scanner state, torch, and overflow.
4. Recent-bill rail with the active bill visibly selected and a new-bill action.
5. Persistent opaque bill drawer.

The drawer must expose:

- `Review bill` and the up chevron;
- item count and formatted total;
- durable last-added product, selling quantity, and line amount when available;
- labeled `Search item`;
- `Review & Pay · ₹<total>` when checkout is permitted;
- permission-aware disabled or absent actions consistent with existing policy.

Detection, lookup, addition, quantity-needed, not-found, rejected, and camera-unavailable states remain visually distinguishable. Success feedback occurs only after the authoritative bill mutation succeeds.

### 5.2 Expanded review state

The scanner status reads `Scanner paused while reviewing`. The drawer becomes an opaque cart surface and exposes:

- `Back to scanning` and the down chevron;
- active bill name/number;
- item count and total;
- full line list with existing quantity, measured-unit, deletion, shortage, and permission behavior;
- labeled `Search item`;
- sticky `Review & Pay · ₹<total>`.

The camera feed must not compete visually with bill content. No live blur, translucent bill rows, or text directly over arbitrary camera imagery is permitted.

### 5.3 Empty, unavailable, and loading states

- With no draft loaded, retain the current permission-aware create/reuse behavior and do not activate scanning until an active draft exists.
- During initial load or store switch, the active target must remain unambiguous; analysis stays paused.
- With camera permission denied or hardware unavailable, replace the preview with an explanatory state and retry/settings route while leaving bill review, search, switching, and checkout usable.
- With no lines, expanded review shows an operational empty state and `Back to scanning`; it does not become a dead-end blank page.

## 6. Application state and controller contract

### 6.1 State migration

Replace the presentation meaning of:

```dart
bool isCameraCollapsed
```

with:

```dart
BillingDrawerState drawerState
```

`isCameraCollapsed` currently hides the scanner panel and therefore cannot represent the new design. The camera is now the workspace background; the bill changes state above it.

Add:

```dart
enum ScannerPauseReason {
  billExpanded,
  sheetOpen,
  suggestionCapture,
  checkoutOpen,
  backgrounded,
  error,
}
```

The existing unused `manualReview` reason is removed or migrated to `billExpanded`; both names must not survive with overlapping meanings.

The derived rule remains authoritative:

```dart
bool get isScannerPaused =>
    scannerPauseReasons.isNotEmpty ||
    scannerStatus == ScannerStatus.paused ||
    !isCameraAvailable;
```

Drawer state must not be added as a second independent boolean condition. Opening and closing the drawer adds and removes `ScannerPauseReason.billExpanded` through controller intents.

### 6.2 Controller intents

The workspace controller exposes intent-level methods, not a toggle:

```dart
void beginBillReview();
void finishBillReviewCollapse();
```

`beginBillReview()` performs one atomic state update:

- add `billExpanded`;
- invalidate the current scan session;
- increment the workspace generation;
- set scanner status to paused; and
- set `drawerState` to expanded.

`finishBillReviewCollapse()` is called only after the collapse animation reaches its detent. It:

- sets `drawerState` to collapsed;
- removes only `billExpanded`; and
- returns scanner status to ready only when the full pause-reason set is empty, camera is available, and an active bill exists.

There is no blind `toggleDrawer()` at the application layer. Presentation knows the desired target state and sends the appropriate intent, preventing duplicated taps or animation callbacks from reversing state unexpectedly.

### 6.3 Scan-session safety

Existing immutable `ScanSession` targeting remains authoritative. Each accepted detection carries its captured store ID, bill ID, bill version, generation, barcode, and detection time.

When expansion begins:

- reject subsequent decoded values immediately;
- invalidate pre-mutation sessions through generation change;
- never retarget an already submitted mutation; and
- render its eventual result only against the captured bill if the current workspace still accepts it.

Bill switching retains the existing hard scan-session boundary. Drawer work must not weaken it.

## 7. Camera architecture

### 7.1 Ownership

Billing owns one persistent `MobileScannerController` for the lifetime of the Billing workspace. Ordinary pause reasons and drawer movement must not recreate the controller or remove the scanner texture on every transition.

`BarcodeScannerView` remains reusable and gains controlled configuration rather than creating all behavior internally. Billing supplies the controller and its desired edge-to-edge presentation. Other scanner surfaces may retain constrained sizing.

### 7.2 Initial explicit configuration

Use measured defaults, not plugin defaults:

- analysis resolution: begin at `1280×720`;
- detection speed: normal;
- detection timeout: approximately `250 ms`;
- `tapToFocus: true`;
- `returnImage: false`;
- retail formats: EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, ITF, Codabar, QR, and Data Matrix;
- auto-zoom: off by default and feature-gated until device testing.

The implementation may retain `1920×1080` only if comparative device tests show materially better reliability without unacceptable heat, latency, or battery cost.

### 7.3 Scan guide and preview mapping

The displayed scan guide and accepted scan window must coincide after safe-area, drawer, crop, rotation, and device aspect-ratio transformations. The accepted window is an error-prevention boundary, not a CPU optimization: `mobile_scanner` filters decoded results after ML Kit analyzes the frame.

Do not update scan-window geometry on every drag pixel. Recompute it after a detent settles or when layout, orientation, or insets change.

## 8. Lifecycle and pause rules

The pause-reason set is the single authority. Removing one reason must never clear another.

| Situation | Add | Remove | Resume requirement |
|---|---|---|---|
| Bill expansion begins | `billExpanded` | Collapse animation settles | No other reason; active bill and camera available |
| Child sheet/search opens | `sheetOpen` | Route and keyboard fully close | Drawer collapsed and no other reason |
| Suggestion capture | `suggestionCapture` | Capture flow resolves | No other reason |
| Checkout opens | `checkoutOpen` | Checkout is abandoned, or valid next draft selected after success | Never resume behind checkout |
| App backgrounds | `backgrounded` | Resume refresh finishes | Current store and active bill remain valid |
| Camera error | `error` or unavailable status | Camera restart succeeds | Search remains available meanwhile |

Keyboard entry forces expanded review before the IME opens. Closing the keyboard returns to expanded review, not directly to scanning.

## 9. Accessibility and motion

- Minimum interactive target: 48×48 logical pixels.
- Drawer header target: 64–80 logical pixels high.
- Support Android font scaling at 200% without losing active bill, total, review action, search, or payment action.
- The expanded drawer is announced as a named pane: `Bill review, Bill <number>`.
- On collapse, accessibility focus returns to `Review bill`.
- Successful additions use one polite, debounced live announcement; camera frames never announce.
- State uses icon, text, and shape—not color alone.
- Reduced-motion mode uses an immediate transition or short fade; it preserves pause timing, focus movement, and semantic state.
- Manual search must complete a bill when a user cannot visually aim the camera.

## 10. Performance rules

- Keep the camera subtree and controller identity stable across drawer animation and cart mutations.
- Isolate bill-list and total rebuilds from the scanner texture.
- Do not use full-screen `BackdropFilter`, live translucent cart rows, or returned camera frames.
- Stop accepting scans at expansion start; do not start/stop the native camera for every drag frame.
- Dispose or stop the camera only when Billing is left, the owning session/store is replaced, or lifecycle policy requires it.
- Reset torch when Billing closes or the controller is disposed.

## 11. Verification contract

### Automated coverage

Tests must prove:

- drawer state and `billExpanded` pause reason move together;
- duplicate expand/collapse callbacks are idempotent;
- collapse removes only `billExpanded` and cannot clear `sheetOpen`, `checkoutOpen`, or `backgrounded`;
- scan callbacks are rejected from expansion start until collapse settles;
- a pre-expansion in-flight mutation cannot land in another bill;
- Android Back closes child surface, then drawer, then Billing;
- camera widget/controller identity stays stable across drawer animation;
- collapsed and expanded layouts work at 360×640 and 200% font scale;
- TalkBack exposes one labeled drawer-header action rather than separate handle/arrow targets;
- camera denial leaves Search and Review & Pay reachable; and
- store switching clears the previous workspace without resuming its scanner.

### Physical-device release gate

- Verify scan guide and accepted window alignment on the target phone and at least one tall/narrow Android phone.
- Scan EAN-13, EAN-8, UPC, Code 128, QR, glossy, curved, damaged, low-contrast, and small labels in bright and dim shop lighting.
- Confirm one add while a barcode remains continuously visible and an intentional second add after exit/re-entry.
- Expand immediately after detection and verify zero duplicate or wrong-bill additions.
- Rapidly switch among three drafts and verify zero wrong-bill additions.
- Exercise every overlay and confirm scanning remains paused until all reasons clear.
- Repeat expand/collapse, background/resume, lock/unlock, and permission-settings return without black preview or duplicate controllers.
- Test Android Back, TalkBack, switch access, reduced motion, keyboard, gesture insets, and 200% font scale.
- Run a 20–30 minute session on low- and mid-tier phones and record scan latency, preview smoothness, resume delay, temperature, battery trend, and torch impact.
- Compare `1280×720` and `1920×1080`, and auto-zoom off/on, using the same barcode basket.

Release targets:

- zero wrong-bill additions in the switching stress test;
- zero duplicate additions while a barcode stays continuously visible;
- at least 95% successful intentional rescans after exit/re-entry;
- median confirmed-add feedback within one second on the target local setup;
- no critical target below 48 logical pixels; and
- no clipped or unreachable critical action at 200% font scale.

## 12. Implementation decomposition after approval

After this specification is approved, create three separate agent-readable plans:

1. **Camera lifecycle and workspace state** — state migration, persistent controller, explicit scanner configuration, pause-reason safety, and controller tests.
2. **Two-detent Billing surface** — edge-to-edge stack, drawer, headers, recent bills, cart integration, Back/drag/tap behavior, responsive and accessibility widget tests.
3. **Flow integration and release hardening** — quantity/search/unknown/checkout integration, lifecycle and store-switch regressions, performance isolation, full regression suite, and physical-device checklist.

Each plan must be implemented, reviewed, verified, and committed independently. No plan may bundle backend work or unrelated Home, Inventory, Users, Customers, or Bills-history features.

## 13. Deliberately deferred decisions (Measured & Resolved)

Measured and resolved during Phase 3 physical-device release gating on Samsung Galaxy A06 (`SM-E066B`, Android 16):

- **Final collapsed height**: Dynamic fraction `(0.36 * textScale.clamp(1.0, 2.0)).clamp(0.34, 0.72)` — fits 1.0x through 2.0x accessibility font scaling within 640px vertical viewports without clipping action buttons or obscuring camera preview.
- **Analysis resolution**: `1280×720` default — verified reliable retail decode at optimal thermal and frame processing budgets; `1920×1080` showed no recognition improvement on retail barcodes and introduced memory/buffer overhead on lower-tier chipsets.
- **Auto-zoom default**: Off (feature-gated) — prevents focus-hunting on tightly spaced retail shelf items.
- **Animation duration and easing**: 250 ms with `Curves.easeOutCubic` (immediate 0 ms when reduced-motion/`disableAnimations` is active).
- **Native `pause()` versus `stop()`**: `pauseScanner` (pauses ML Kit frame analysis callbacks while preserving texture layer identity and native preview) — avoids black-preview flicker and re-initialization delays during opaque cart review.
- **Landscape-specific composition**: Centered single-column layout with safe-area insets.
- **Full Verification Evidence**: See [2026-10-16-camera-first-billing-device-checklist.md](../verification/2026-10-16-camera-first-billing-device-checklist.md).

