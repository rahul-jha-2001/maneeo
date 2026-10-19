# Billing Scanner Performance Verification

- **Date:** 2026-10-19
- **Task:** Task 10 of `docs/superpowers/plans/2026-10-19-billing-scanner-reliability.md` — Measure and bound Billing rebuild cost
- **Spec:** `docs/superpowers/specs/2026-10-19-billing-scanner-reliability-design.md` (Performance and file boundaries)
- **Revision under test (widget evidence):** `4794a483823f9c432979157df1ace309df7296ff` plus the uncommitted Task 10 test addition
- **Device evidence:** **NOT RUN — no Android device available in this environment** (see §3)

## 1. Decision Gate

Refactor the workspace **only if** any of the following is true:

1. UI or raster **p95 > 16.7 ms** on the target device in profile mode, or
2. any **jank frame appears after warm-up**, or
3. the **scanner widget rebuilds/reinitializes** (native controller disposed and
   recreated, or the keyed scanner element replaced) during the 30-scan run.

If none holds, record the baseline and do not perform speculative refactors.
Do not replace the keyed scanner element.

## 2. Widget-Level Evidence (what was actually observed)

A widget test was added to characterize scanner identity and element stability
across the scan state machine. It drives **30 cycles** of
`ready → lookingUp → adding → added → ready` (the visible `added` state is
`ScannerStatus.ready` carrying a `ScanConfirmation`) and asserts:

- exactly one `MobileScannerController` instance is supplied to the scanner
  builder across every rebuild — no disposal, no camera reinitialization;
- the keyed camera layer element (`billingCameraLayerKey`) is **not replaced**;
- the keyed scanner slot element (`billing-scanner-active`) is **not replaced**;
- each cycle walks `lookingUp` then `adding`, settles back to `ready`, and
  reaches the `added` confirmation state;
- all 30 scans commit a line (no lost work).

Test: `scanner identity survives workspace state churn` in
`unknown/test/features/billing/presentation/scanning_workspace_test.dart`.

Command (from the repository root):

```bash
export PATH="/home/rahul/some-shit/.tooling/flutter/bin:$PATH"
cd unknown
flutter test test/features/billing/presentation/scanning_workspace_test.dart
```

Observed result:

| Check | Result |
|---|---|
| Suite exit status | **PASS** |
| Tests in file | **20 passed, 0 failed** (19 pre-existing + the new identity test) |
| Scanner controller identity stable over 30 cycles | **PASS** |
| Keyed scanner element not replaced over 30 cycles | **PASS** |
| Reaches all four logical states each cycle | **PASS** |

**Gate outcome (widget level):** condition 3 is **not** tripped by the widget
test. Condition 3 could still be tripped on a real device by a native-level
disposal that the widget test cannot observe, which is why §3 remains open.

**Lib change:** none. Because the widget-level identity test passes, no
ConsumerWidget split or `.select` change was made. Refactoring a passing suite
would have been speculative.

**What this evidence does NOT prove:**

- It does **not** measure UI or raster frame times (conditions 1 and 2).
- It does **not** observe native camera start/stop or disposal inside the
  `mobile_scanner` / camera plugins; it observes the Dart-side controller
  identity handed to the scanner builder.
- It does **not** exercise the single-camera (`SingleCameraScanner`) path.
- It is **not** device or thermal evidence.

## 3. On-Device Profile-Mode Baseline — **NOT RUN** (pending device task)

No Android device or emulator is attached to this environment. `flutter devices`
reports only:

```
Linux (desktop) • linux  • linux-x64
Chrome (web)    • chrome • web-javascript
```

Profile-mode UI/raster frame timing, shader jank, heat, and battery behavior
cannot be produced without physical Android hardware. **No device measurement is
claimed as PASS anywhere in this document.** The numbers below are deliberately
left unpopulated; the procedure is the contract for the pending task.

### Pending device task — required captures

| Field | Required value | Status |
|---|---|---|
| Device model | e.g. Samsung Galaxy A06 `SM-E066B` (current target tier) | NOT RUN |
| Android version / API level | e.g. Android 16 / API 36 | NOT RUN |
| Build SHA | `git rev-parse HEAD` of the installed build | NOT RUN |
| UI frame p50 | ms | NOT RUN |
| UI frame p95 | ms | NOT RUN |
| Raster frame p50 | ms | NOT RUN |
| Raster frame p95 | ms | NOT RUN |
| Shader-compilation jank frames | count after warm-up | NOT RUN |
| Jank frames after warm-up | count (>0 fails the gate) | NOT RUN |
| Scanner widget build count | count over 30 scans | NOT RUN |
| Workspace build count | count over 30 scans | NOT RUN |
| Peak battery temperature | °C | NOT RUN |
| Battery delta over 30 scans | % of pack | NOT RUN |

### Pending device task — exact procedure

1. Connect the target Android device over USB with USB debugging enabled and
   authorize the host. Confirm with `flutter devices`.
2. Record provenance **before** installing:
   - `git rev-parse HEAD` (build SHA);
   - `adb shell getprop ro.product.model` (device model);
   - `adb shell getprop ro.build.version.release` and
     `adb shell getprop ro.build.version.sdk` (Android version / API level);
   - `flutter --version`.
3. Launch in profile mode (never debug — shader and frame numbers are invalid in
   debug): `cd unknown && flutter run --profile`.
4. Open a draft bill and perform ~5 throwaway scans to let shaders, the camera
   pipeline, and the model warm up, then reset the DevTools counters/window.
5. In Flutter DevTools, open **Performance**, enable the frame chart, and record
   UI and raster frame times (p50 and p95 in ms) together with the jank/shader
   counters.
6. Run **30 rapid distinct scans** (scan, then immediately present the next
   distinct barcode into the reticle, e.g. 30 different piece products) without
   closing Billing.
7. Record UI/raster p50 and p95, total jank frames after warm-up, and the scanner
   and workspace widget build counts over the 30 scans. Reuse the identity
   assertion in `scanner identity survives workspace state churn` as the
   device-side scaffold if you add a debug build counter to the scanner builder.
8. Capture thermal and battery state around the run:
   - before: `adb shell dumpsys battery` (level and `temperature`);
   - after 30 scans: `adb shell dumpsys battery` again for peak temperature and
     battery delta, plus `adb shell dumpsys batterystats --charged` if a
     per-app breakdown is needed.
9. Apply the §1 gate: refactor only if UI/raster p95 > 16.7 ms, any post-warm-up
   jank frame appears, or the scanner widget rebuilds/reinitializes. If a
   refactor is required, extract narrow `ConsumerWidget` boundaries for the
   camera overlay, recent-bill rail, and bill drawer that `.select` only their
   render inputs, and keep the existing scanner key and controller identity.
10. Re-run the same trace after any change and append the new raw numbers here.
    Do not convert an unrun scenario into a PASS.

## 4. Residual / Follow-up

- **Blocking:** §3 device baseline remains open. Task 12 (Android device
  verification in the plan's Task 11) must append the raw numbers before any
  physical-device readiness claim.
- **Not measured here:** single-camera (`SingleCameraScanner`) rebuild identity;
  a future identity test can mirror the mobile-scanner churn test through the
  `billingSingleCameraScannerBuilderProvider` seam.
- **Graph:** `graphify update .` is intentionally deferred to Task 11.
