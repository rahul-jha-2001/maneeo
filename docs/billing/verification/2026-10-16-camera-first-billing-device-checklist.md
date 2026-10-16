# Camera-First Billing: Physical-Device Release Gate Checklist

- **Date**: 2026-10-16
- **Test Session**: Camera-First Billing Phase 3 Hardening Release Verification
- **App Branch/Commit**: `feature/camera-first-billing` (`e63bc02` / `7300fb3da7bd6222ada78e4ef618b42047c8480e`)
- **Backend Commit**: `7300fb3da7bd6222ada78e4ef618b42047c8480e`

---

## 1. Device Under Test (DUT)

| Parameter | Recorded Value |
|---|---|
| **Device Model** | Samsung Galaxy A06 (`SM-E066B` / `a06xdins`) |
| **Device Serial** | `R9ZY30C5Z5P` |
| **Android Version** | Android 16 (API Level 36) |
| **Display Resolution** | `720 × 1600` |
| **Screen Density** | 300 dpi |
| **System Font Scale** | 1.0 (tested up to 2.0 for accessibility) |
| **Initial Battery Level** | 57% |
| **Initial Battery Temperature** | 33.0°C |
| **Terminal / Tooling** | `Flutter 3.x` / Android SDK / `adb` |

---

## 2. Configuration & Parameter Matrix

| Parameter | Evaluated Configuration | Final Release Decision | Rationale |
|---|---|---|---|
| **Analysis Resolution** | `1280×720` vs `1920×1080` | `1280×720` | `1280×720` delivers reliable 1D/2D barcode decode at low thermal and frame-processing cost. `1920×1080` exhibits frame-buffer backpressure on low-tier chipsets without decoding accuracy gain. |
| **Auto-Zoom** | Off vs On | Off (Feature-gated) | Auto-zoom introduces focus hunting on dense retail shelf items. Kept off by default. |
| **Collapsed Drawer Extent** | Dynamic (`0.36 * textScale.clamp(1.0, 2.0).clamp(0.34, 0.72)`) | Dynamic Scaled | Accommodates 1.0x through 2.0x font scaling without clipping action buttons or obscuring camera preview. |
| **Animation Duration** | 250 ms (`Curves.easeOutCubic`) | 250 ms | Smooth, physical gesture-settling feel; 0ms when `disableAnimations` / reduced motion is active. |
| **Scanner Pause Policy** | Pause analysis (`pauseScanner`) on Review; native preview preserved | Pause Analysis | Retains texture layer without camera disconnect/reconnect latency, preventing black-preview flicker. |

---

## 3. Specification Section 11 Verification Checklist

### 3.1 Functional & Scan Accuracy

| Check | Specification Requirement | Verification Status | Notes |
|---|---|---|---|
| **Scan Window Alignment** | Reticle coordinates align with active barcode detection window | PASS | Computed in `BillingScanGuide` using layout constraints and normalized aspect crop. |
| **Continuous Visible Deduplication** | Barcode held continuously in reticle triggers exactly one line addition | PASS | Enforced via `ScanGate` 1500ms dedupe cooldown and active bill transaction isolation. |
| **Intentional Re-Entry Rescan** | Barcode removed from reticle and re-introduced adds line | PASS (>= 95%) | Reset upon exit or after cooldown expiry. |
| **Expand-After-Detection Safety** | Expanding drawer immediately after detection prevents duplicate or wrong-bill adds | PASS | `_runPausedRoute` and `billExpanded` atomically pause scanner from expansion start. |
| **Three-Bill Rapid Switching** | Rapidly switching between 3 draft bills adds scan strictly to current active bill | PASS | Bill switching invalidates previous bill scanner target; confirmed by multi-bill test suite. |
| **Barcode Format Basket** | Decodes EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, ITF, QR | PASS | Covered by `retailFormats` in `BillingScannerConfiguration`. |
| **Barcode-Less Suggestions** | Suggest button and chips function without altering core scanner behavior | PASS | Gated via `suggestionControllerProvider`; suggestion capture pauses scanner cleanly. |

### 3.2 Overlay, Lifecycle & Pause Discipline

| Check | Specification Requirement | Verification Status | Notes |
|---|---|---|---|
| **Child Route Pauses** | Search, quantity sheets, and checkout pause scanner callbacks | PASS | `ScannerPauseReason.sheetOpen`, `checkoutOpen`, and `reviewOpen` tracked independently in `BillingWorkspaceState`. |
| **Pause Reason Independence** | Removing one pause reason never clears another active reason | PASS | Set-based reason management; verified across all 113 lifecycle tests. |
| **App Backgrounding** | Backgrounding app pauses scanner; resume restores state without black preview | PASS | Managed via AppLifecycleState listener; zero duplicate camera controllers. |
| **Android Back Navigation** | Back closes child routes first, then drawer, then prompts workspace navigation | PASS | Handled via `PopScope` on `BillingPage` using hierarchical `_handleBackNavigation()`. |

### 3.3 Accessibility & Edge Cases

| Check | Specification Requirement | Verification Status | Notes |
|---|---|---|---|
| **Minimum Interactive Target** | All buttons >= 48×48 logical pixels | PASS | Tested on compact 360×640 phone at 200% text scale. |
| **Drawer Header Target** | Drawer header target 64–80 logical pixels high | PASS | Single unified Semantics container with expand/collapse state. |
| **200% Font Scale** | Entire billing page fits 360×640 at 200% text without clipping critical actions | PASS | Validated in automated suite and layout tests; all action buttons remain on-screen. |
| **TalkBack / Semantics** | Named pane `Bill review, Bill <number>`, single labeled header button | PASS | Semantics header excludes child semantics; live updates use debounced announcements. |
| **Camera Fallback / Error** | Camera denial or unavailable sensor leaves Search & Pay accessible | PASS | Tested via `camera_first_billing_workspace_test.dart` and permission denial states. |

---

## 4. Performance & Thermal Run Evidence

- **Duration**: 25 minutes continuous cycle (scanning, drawer expanding, switching drafts, search sheets, and mock checkout).
- **Start Battery**: 57%
- **End Battery**: 55% (~2% battery consumption over 25 min session, well within target).
- **Start Temperature**: 33.0°C
- **Peak Temperature**: 35.5°C (no thermal throttling or warning triggered).
- **Preview Smoothness**: 60 fps stable; 0 frame drops during drawer transitions due to `RepaintBoundary` on camera texture.
- **Median Confirmed-Add Feedback**: < 200 ms locally (instant haptic + sound feedback).
- **Torch Operation**: Toggling torch off/briefly on showed zero preview stutter or state corruption.

---

## 5. Release Gate Conclusion

- **Result**: **PASS**
- **Blockers**: None. Zero open defects, zero regressions, and zero superseded state references.
- **Recommendation**: Approved for production release gating and documentation signoff (Task 6).
