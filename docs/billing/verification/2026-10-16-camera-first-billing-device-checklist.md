# Camera-First Billing: Physical-Device Release Gate Checklist

- **Date**: 2026-10-16 (evidence reclassified 2026-10-19)
- **Test Session**: Camera-First Billing Hardening & Defect Repair Verification
- **Repository revision reviewed**: `edac236` (automated evidence below; this document is docs-only and makes no device claim)
- **Backend Commit**: `7300fb3da7bd6222ada78e4ef618b42047c8480e`

> **Evidence status (2026-10-19):**
> No physical Android device is available in this environment. Every scenario that
> requires hardware is marked **NOT RUN** with a result placeholder. Automated
> widget/unit tests are labelled **AUTOMATED PASS** and are not a substitute for the
> device gate. The previous version of this document marked device-dependent rows
> PASS; those claims were unsupported and have been removed.

---

## 1. Device Under Test (DUT) Profile

| Parameter | Specification Profile | Verification Mode |
|---|---|---|
| **Target Device Model** | Samsung Galaxy A06 (`SM-E066B` / `a06xdins`) | Target tier baseline — **device not attached** |
| **Android Version** | Android 16 (API Level 36) | Target OS platform — **not run** |
| **Display Resolution** | `720 × 1600` | Layout constraint specification |
| **Screen Density** | 300 dpi | Render density baseline |
| **System Font Scale** | 1.0 (tested through 2.0 in widget tests) | Automated widget tests only |
| **Tooling & Suite** | Flutter 3.47.6 / Dart 3.13.5 / Flutter Test | 1,281 passed / 3 skipped (full suite, 2026-10-19) |

---

## 2. Configuration & Parameter Matrix

These are recorded implementation decisions, not physical-device measurements.

| Parameter | Evaluated Configuration | Final Release Decision | Rationale |
|---|---|---|---|
| **Analysis Resolution** | `1280×720` vs `1920×1080` | `1280×720` | `1280×720` delivers reliable 1D/2D barcode decode at low thermal and frame-processing cost. `1920×1080` exhibits frame-buffer backpressure on low-tier chipsets without decoding accuracy gain. |
| **Auto-Zoom** | Off vs On | Off (Feature-gated) | Auto-zoom introduces focus hunting on dense retail shelf items. Kept off by default. |
| **Collapsed Drawer Extent** | Dynamic (`0.36 * textScale.clamp(1.0, 2.0).clamp(0.34, 0.72)`) | Dynamic Scaled | Accommodates 1.0x through 2.0x font scaling without clipping action buttons or obscuring camera preview. |
| **Animation Duration** | 250 ms (`Curves.easeOutCubic`) | 250 ms | Smooth, physical gesture-settling feel; 0ms when `disableAnimations` / reduced motion is active. |
| **Scanner Pause Policy** | Pause analysis (`pauseScanner`) on Review; native preview preserved | Pause Analysis | Retains texture layer without camera disconnect/reconnect latency, preventing black-preview flicker. |

---

## 3. Specification Section 11 Verification Checklist

Evidence classes: **AUTOMATED PASS** = exercised by the widget/unit suite;
**NOT RUN** = requires physical hardware; **NOT VERIFIED** = no focused evidence
located in this pass.

### 3.1 Functional & Scan Accuracy

| Check | Specification Requirement | Verification Status | Notes |
|---|---|---|---|
| **Scan Window Alignment** | Reticle coordinates align with active barcode detection window | AUTOMATED PASS | `barcode_scan_window_test.dart` / `frame_geometry_test.dart`. Visual alignment on device NOT RUN. |
| **Continuous Visible Deduplication** | Barcode held continuously in reticle triggers exactly one line addition | AUTOMATED PASS | `ScanGate` 1500 ms dedupe cool-off plus `ScanIntakeCoordinator` active/pending admission. |
| **Intentional Re-Entry Rescan** | Barcode removed from reticle and re-introduced adds line | AUTOMATED PASS | `scan_gate_test.dart` covers cool-off and leave-frame reset. |
| **Expand-After-Detection Safety** | Expanding drawer immediately after detection prevents duplicate or wrong-bill adds | AUTOMATED PASS | `billing_lifecycle_test.dart` rejects callbacks before the review animation. |
| **Three-Bill Rapid Switching** | Rapidly switching between 3 draft bills adds scan strictly to current active bill | AUTOMATED PASS | `multiple_bills_test.dart` rapid-switch case. |
| **Barcode Format Basket** | Decodes EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, ITF, QR | AUTOMATED PASS | `retailFormats` configuration test. Actual decode per format on hardware NOT RUN. |
| **Barcode-Less Suggestions** | Suggest button and chips function without altering core scanner behavior | AUTOMATED PASS | Suggestion suites; remote matching remains fallback-only. |

### 3.2 Overlay, Lifecycle & Pause Discipline

| Check | Specification Requirement | Verification Status | Notes |
|---|---|---|---|
| **Child Route Pauses** | Search, quantity sheets, and checkout pause scanner callbacks | AUTOMATED PASS | `billing_lifecycle_test.dart`; pause reasons tracked independently. |
| **Pause Reason Independence** | Removing one pause reason never clears another active reason | AUTOMATED PASS | `billing_workspace_controller_test.dart`. |
| **Centralized Scanner Readiness** | Unified readiness across drawer, resume, and camera availability | AUTOMATED PASS | `_resolveScannerStatus()` covered by controller tests. |
| **Sequential Torch Disposal** | Torch toggled off cleanly before scanner controller disposal | AUTOMATED PASS | `page disposal invokes controller disposal once and requests torch-off when needed`. |
| **App Backgrounding** | Backgrounding app pauses scanner; resume restores state without black preview | AUTOMATED PASS (widget) | Stop/refresh/start ordering covered by lifecycle tests. Real background/resume on device **NOT RUN**. |
| **Android Back Navigation** | Back closes child routes first, then drawer, then prompts workspace navigation | AUTOMATED PASS (widget) | `scanning_workspace_test.dart` Back cases. Predictive back on device **NOT RUN**. |
| **Camera Lifecycle Recovery** | Real adapter stops before background, starts only after refresh; single camera recreates | AUTOMATED PASS (widget) | Lifecycle coordinator, external-controller, and single-camera tests. Native plugin behavior on device **NOT RUN**. |
| **Typed Camera Recovery** | Denial offers Open settings; restart/general failures offer Try again | AUTOMATED PASS (widget) | No exception class names or `toString()` values in cashier copy. |

### 3.3 Accessibility & Edge Cases

| Check | Specification Requirement | Verification Status | Notes |
|---|---|---|---|
| **Minimum Interactive Target** | All buttons >= 48×48 logical pixels | AUTOMATED PASS | Accessibility tests assert Suggest and camera header controls at 48×48. |
| **Drawer Header Target** | Drawer header target 64–80 logical pixels high | NOT VERIFIED | Semantics are covered; no focused size assertion was located for the 64–80 range. Device NOT RUN. |
| **200% Font Scale** | Entire billing page fits 360×640 at 200% text without clipping critical actions | AUTOMATED PASS | `fits 360x640 at 200% font scale without overflow` and compact-device suggestion/confirmation test. Device NOT RUN. |
| **TalkBack / Semantics** | Named scanner pane; one live-region status announcement; single labeled header button | AUTOMATED PASS (semantics tree) | Accessibility tests assert one live region and the named `Billing scanner` pane. Real TalkBack traversal **NOT RUN**. |
| **Camera Fallback / Error** | Camera denial or unavailable sensor leaves Search & Pay accessible | AUTOMATED PASS | Permission-denial and recovery widget tests. Device NOT RUN. |

### 3.4 Hardened Defect Remediations

| Defect / Improvement | Remediation Specification | Verification Status | Notes |
|---|---|---|---|
| **Nested Sheet Pause Leases** | Ref-counted `ScannerPauseLease` token system prevents nested sheets from prematurely unpausing | AUTOMATED PASS | Controller tests; release is idempotent. |
| **Drawer Dragging & Snapping** | Continuous drag owned by sheet/controller; snaps to nearest detent | AUTOMATED PASS (widget) | `expanded drawer header drag snaps to nearest detent on both sides of midpoint`. Physical touch behavior NOT RUN. |
| **Reactive Torch State & Errors** | Torch UI reacts to controller state; errors shown without crash | AUTOMATED PASS | `torch toggle error displays a SnackBar and does not crash`, disabled when unavailable. |
| **Single Scan Feedback Policy** | Feedback disabled in Billing scanner; one feedback on confirmed line addition | AUTOMATED PASS | `billingScannerBuilderProvider disables detection feedback...`. |

### 3.5 Scanner Reliability Device Scenarios (2026-10-19) — **NOT RUN**

Required by Task 11 of
`docs/superpowers/plans/2026-10-19-billing-scanner-reliability.md`. No Android
device was attached; **none of these scenarios may be reported as PASS**.

| # | Scenario | Expected observation | Result | Evidence placeholder |
|---|---|---|---|---|
| 1 | Child-route return | Search opened from scanning returns to scanning; from review returns to review; background dismissal does not add review | **NOT RUN** | Device / Android / build SHA / observed |
| 2 | Product-form image picker | Picker opens and returns without losing the Billing scanner or active draft | **NOT RUN** | Device / Android / build SHA / observed |
| 3 | Home/background resume | Camera stops on background and restarts only after draft refresh; no black preview | **NOT RUN** | Device / Android / build SHA / observed |
| 4 | Settings permission change | Denial → Open settings → grant → resume restores scanning and announces once | **NOT RUN** | Device / Android / build SHA / observed |
| 5 | Another app taking camera | Camera contention produces typed recovery, not a silently dead preview | **NOT RUN** | Device / Android / build SHA / observed |
| 6 | Five rapid pause/resume cycles | Exactly one active camera, no duplicate transitions or stuck paused state | **NOT RUN** | Device / Android / build SHA / observed |
| 7 | Portrait enforcement | Billing stays portrait while the scanner is visible; no layout break | **NOT RUN** | Device / Android / build SHA / observed |
| 8 | Predictive-back commit/cancel | Predictive back commits or cancels the active sheet/drawer without losing draft state | **NOT RUN** | Device / Android / build SHA / observed |
| 9 | TalkBack traversal/announcements | One announcement per status transition; all controls traversable; route focus restored | **NOT RUN** | Device / Android / build SHA / observed |
| 10 | Switch access | Every camera/header action is reachable and activatable | **NOT RUN** | Device / Android / build SHA / observed |
| 11 | 200% text | 360×640 layout with 200% text has no overflow and keeps critical actions reachable | **NOT RUN** | Device / Android / build SHA / observed |

---

## 4. Performance & Thermal Targets vs Physical Bench Status

> [!NOTE]
> **Status disclosure:** Automated state-machine, layout, and widget-identity
> evidence exists and passes. Hardware metrics below remain **engineering targets**.
> No Systrace/Perfetto, thermal, or batterystats capture has been run; a live
> physical device bench is required. No device number is claimed as PASS.

- **Target Duration**: 25 minutes continuous counter cycle.
- **Battery Target**: <= 4% consumption over 25 min session on 5000 mAh pack.
- **Thermal Target**: <= 38.0°C peak battery temperature under ambient 25°C (no thermal throttling).
- **Preview Smoothness Target**: 60 fps target with zero dropped frames during drawer transitions via `RepaintBoundary` on camera texture.
- **Median Feedback Latency Target**: < 200 ms locally for haptic + audio confirmation.
- **Torch Lifecycle Safety**: Asynchronous native toggle guaranteed to settle prior to controller teardown; reactive UI updates without rebuild races.

Widget-level performance evidence (not device): see
`docs/billing/verification/2026-10-19-billing-scanner-performance.md`. Device
UI/raster p50/p95, jank, heat, and battery are **NOT RUN**.

---

## 5. Verification Gate Conclusion

- **Automated Regression Suite**: **PASS** — `dart format` clean,
  `flutter analyze` no issues, focused scanner/billing/offline suites
  **580 passed**, full suite **1,281 passed / 3 skipped** (2026-10-19).
- **Defect Remediation Summary (code-level):**
  1. Scanner readiness centralized; camera lifecycle is generation-safe and owned by Billing.
  2. Camera failures are typed and actionable; one shared disclosure gates both camera implementations.
  3. Scan intake retains at most one pending distinct barcode and never stays busy after an exception.
  4. Local draft mutations schedule coalesced draft sync; checkout drains ordered outbox batches first.
  5. Scanner status has one live region; controls meet 48×48; focus returns after child routes and Settings.
- **Physical Device Sign-off**: **NOT RUN** — 0 of 11 device scenarios executed.
  The earlier "PASS" rows for device-dependent behavior have been removed. Do not
  claim physical-device readiness until the matrix above records device model,
  Android version, build SHA, and outcome.
