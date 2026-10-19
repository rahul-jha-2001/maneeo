# Billing Scanner Reliability and Counter-Speed Design

**Date:** 2026-10-19
**Status:** Proposed for owner review
**Builds on:** `docs/audits/2026-10-14-scanner-and-billing-speed-audit.md`, `docs/offline/specs/2026-10-18-offline-billing-architecture.md`, and the 2026-10-19 Graphify, technical-debt, review-agent, and Impeccable audits

## Intent

The Billing workspace must behave like a dependable counter tool: the camera
must recover after navigation or Android lifecycle changes, every distinct scan
must either be processed or deliberately rejected, local sales must start
synchronizing without waiting for a later lifecycle event, and camera failures
must tell the cashier what to do next.

This design pays down those defects in place. It does not replace the billing
workspace, rewrite the offline model, or change the backend draft protocol.

## Goals

- Returning from a child screen restores the scan/review state that existed
  before the route opened.
- Inactive, paused, hidden, detached, and resumed transitions cannot leave a
  preview that looks live while detection is stopped.
- Scanning resumes only after the active draft refresh and the native camera
  restart both succeed.
- A second distinct barcode received during one in-flight scan is retained once
  and processed next; repeated frames of either barcode remain deduplicated.
- Camera permission denial, restart failure, and general unavailability remain
  distinct, actionable states.
- Every committed local draft mutation schedules coalesced draft sync without
  blocking the local mutation.
- Checkout preflight drains ordered outbox work until the target bill has no
  outstanding operation, rather than pushing only one arbitrary batch.
- Camera disclosure accurately covers both on-device scanning and the existing
  remote product-match fallback.
- Scanner status changes are announced once to assistive technology, and every
  interactive camera control has a minimum 48 by 48 logical-pixel target.
- Performance work is driven by measurements and does not recreate the camera
  widget or interrupt an active preview.

## Non-goals

- Replacing Riverpod, Drift, `mobile_scanner`, `camera`, or ML Kit.
- Changing backend draft ordering, idempotency, or checkout contracts.
- Adding an unbounded barcode queue or background sync service.
- Automatically adding visual product suggestions to a bill.
- Redesigning the complete Billing visual system.
- Optimizing full-bill payloads before current local-first traces show they are
  still a material bottleneck.
- Supporting landscape Billing in this release. Billing is explicitly portrait
  while the scanner is visible; other screens retain their current behavior.

## Locked Decisions

### Route restoration

Before opening a Billing-owned sheet or child route, capture whether the bill
drawer was collapsed or expanded. The route acquires only its own pause lease.
On normal close or error, release that lease and restore the captured drawer
state. A route opened from scanning returns to scanning; a route opened from
review returns to review.

If a route is removed because the app backgrounded, its completion must not add
`billExpanded`. The background pause remains held until resume recovery
finishes. Checkout success may choose the next bill through the existing
checkout flow; checkout cancellation follows the same restoration rule as
other child routes.

### Native camera lifecycle

Both camera implementations share the same lifecycle policy:

1. `inactive`, `paused`, `hidden`, or `detached` disables analysis immediately.
2. A native camera owned by Billing is stopped on `inactive`, `paused`, or
   `hidden`; it is disposed when the widget/page is disposed or detached.
3. `resumed` keeps the `backgrounded` pause lease while the active draft is
   refreshed and the camera is restarted or recreated.
4. The lease is released only when both operations succeed and the page is
   still mounted, visible, and on the same lifecycle generation.
5. A late result from an earlier generation is discarded.
6. Restart failure becomes `CameraFailureKind.restartFailed`; it never leaves a
   silently non-scanning preview.

The external `MobileScannerController` must not rely on the plugin's internal
lifecycle observer because the plugin does not install that observer for an
externally supplied controller. `SingleCameraScanner` recreates its
`CameraController` after lifecycle loss rather than assuming an old stream can
be restarted.

### Scan intake

The scanner-to-billing callback becomes asynchronous. One scan may be in flight.
While it runs, the intake coordinator may retain one pending barcode only when
it is non-empty and distinct from both the active and already-pending barcode.
The pending barcode runs immediately after the active callback finishes if
analysis is still enabled. Additional distinct barcodes received while the
pending slot is occupied are dropped deliberately and counted in debug
telemetry; the queue never grows.

`ScanGate` remains responsible for same-code debounce and cool-off. Busy
admission happens before `ScanGate`, so a barcode rejected solely because the
billing mutation is busy is not accidentally locked out.

### Camera failures and recovery

The workspace stores `CameraFailure?`, not a boolean. The required kinds are:

| Kind | Cashier copy | Primary action |
|---|---|---|
| `permissionDenied` | Camera permission is off | Open settings |
| `restartFailed` | Camera did not restart | Try again |
| `unavailable` | Camera is unavailable | Try again |

Use `app_settings: ^9.0.1` and `AppSettings.openAppSettings()` for the Settings
action. Returning from Settings follows the normal resume recovery sequence.
Errors shown to cashiers must not include exception type names or `toString()`
payloads. A failure is presented once and cleared/updated by its recovery action.

### Privacy disclosure

The disclosure gates the shared Billing scanner slot, so it covers both
`BarcodeScannerView` and `SingleCameraScanner`. Its exact explanatory copy is:

> This app uses your camera to scan barcodes and product labels. Barcode
> scanning happens on your device. When you tap Suggest and on-device matching
> is unavailable, a cropped product image may be sent securely to your store
> service to find matches. The image is not added to your product catalog.

The disclosure remains before the system camera prompt and is remembered using
the existing preference store. The Suggest fallback remains tap-triggered.

### Local mutation synchronization

After `DraftOutboxStore.apply` commits and the local bill projection can be
read, `LocalFirstBillingRepository` invokes a non-blocking
`LocalMutationCommitted(billId)` callback. Provider wiring schedules
`DraftSyncController.synchronize(reason: DraftSyncReason.localMutation,
billId: billId)`. Sync failure never rolls back or fails the already committed
local mutation.

A local-mutation run pushes/pulls draft data only. It does not refresh catalog,
stock, images, or embeddings. Launch, resume, connectivity-restored, checkout,
and manual-retry runs retain the existing reference-data refresh behavior.

### Target-aware checkout sync

Normal background synchronization retains the maximum batch size of 100.
Checkout preflight repeatedly pushes ascending device-sequence batches until:

- the target bill has no outstanding operation, in which case it succeeds;
- transport or authorization fails;
- an operation becomes blocked/rejected/conflicted; or
- no progress is made between iterations.

Ordering remains global: operations preceding the target operation are pushed
first. The implementation must not reorder device sequence merely to prioritize
the bill. A hard maximum of 50 checkout batches prevents an infinite loop.

### Accessibility and counter UX

- The visible scan guide is the single `Semantics(liveRegion: true)` source for
  scanner status and confirmation; the duplicate header status is excluded from
  semantics.
- Expanded copy is `Scanner paused · Review mode`, not only `Review mode`.
- Focus returns to the control that opened a sheet or child route when that
  control still exists; otherwise it returns to the Billing scanner pane.
- The scanner surface has a named semantic container: `Billing scanner`.
- Suggest and every camera/header action has a 48 by 48 logical-pixel minimum.
- Existing 360 by 640 at 200% text-scale support remains a release gate.

### Performance and file boundaries

Create focused scanner application units rather than extending
`billing_page.dart` with more lifecycle state:

- `camera_failure.dart`: typed public failure model and cashier-facing copy.
- `camera_lifecycle_coordinator.dart`: serialized, generation-safe camera
  activation/deactivation independent of a camera plugin.
- `scan_intake_coordinator.dart`: one-active/one-pending asynchronous barcode
  admission.

`BillingPage` remains the route/workspace orchestrator. Camera plugin adapters
stay in their presentation widgets. Offline synchronization stays in the
existing offline application/data boundaries.

Before and after provider-selector work, record profile-mode build counts and
raster/UI frame timings for 30 rapid scans. Only split consumers when the trace
shows avoidable workspace rebuilds; do not replace the keyed scanner element.

## Failure Behavior

- If draft refresh fails on resume, keep scanning paused, retain cached bill
  contents, show one cashier-safe retry message, and allow manual recovery.
- If camera restart fails, keep scanning paused and show `Try again`.
- If a route throws, restore its pre-route scan/review state and surface the
  existing domain-safe error handling.
- If scan processing throws, release the intake slot and offer the pending scan;
  the coordinator must never remain permanently busy.
- If local mutation sync fails, keep the mutation and its `pending` status.
- If checkout sync makes no progress or exceeds 50 batches, fail preflight with
  the existing not-synchronized outcome and do not call remote checkout.
- If opening Settings fails, retain the permission-denied screen and show one
  non-technical message.

## Acceptance Criteria

1. Product search opened from collapsed scanning closes to collapsed scanning;
   the same route opened from expanded review closes to expanded review.
2. Backgrounding with an open route cannot leave `billExpanded` behind unless
   it existed before the route opened.
3. The real scanner adapter receives stop before background and start after
   resume refresh; single-camera mode disposes/recreates its native controller.
4. A failed restart renders an actionable failure instead of a non-scanning
   preview.
5. Barcode A followed rapidly by distinct barcode B produces two ordered
   billing callbacks; repeated A frames still produce one.
6. Permission denial offers Open settings; general/restart failures offer Try
   again.
7. Both camera implementations are behind the same accurate disclosure.
8. Every successful local draft command schedules one coalescible local-mutation
   sync signal after commit and returns without waiting for network completion.
9. Checkout succeeds when the target bill is behind more than 100 ordered
   operations, provided each batch succeeds; it never calls checkout while the
   target still has outstanding work.
10. TalkBack receives one announcement per status transition, route focus is
    restored, and all camera controls meet 48 by 48 logical pixels.
11. Existing Billing, scanner, offline, and accessibility tests pass; `flutter
    analyze` has no new warnings.
12. Android device verification covers child-route return, image picker,
    background/resume, permission changed in Settings, camera contention, five
    rapid lifecycle cycles, predictive back, 200% text, and TalkBack.

## Rollout

Land the work in independently revertible commits in this order: route-state
characterization, typed failure model, camera lifecycle ownership, scan intake,
privacy/recovery UX, local-mutation sync, checkout drain, accessibility, then
measured rebuild optimization. Keep the single-camera feature flag available as
a rollback control. Do not claim physical-device readiness until the device
matrix is recorded with model, Android version, build SHA, and outcome.

