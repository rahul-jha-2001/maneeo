# Suggestions for Items Without a Barcode in Billing (Visual Recognition, Sub-project C)

**Status:** Implemented on branch `feature/barcodeless-suggestions-billing`; verified on one device (see On-device result).
**Date:** 2026-10-15
**Scope:** Flutter billing workspace plus a small backend response change
**Depends on:** Sub-project B, `2026-10-14-product-image-embeddings-design.md` (merged)

## Purpose

When an item has no barcode, the cashier should reach the right product in fewer
taps than searching. The app shows the most likely barcode-less products as
one-tap chips. This is a showcase and a **non-blocking fallback**: billing works
exactly as it does today without it, and a failure shows nothing.

## Decisions made

| Decision | Choice | Reason |
|---|---|---|
| Suggestion source | `POST /api/v1/product-matches` (phase B) | Already built; acts as the verifier, so a false trigger only costs one request and returns nothing |
| Object finding | **Google ML Kit object detection** (class-agnostic: use the box, ignore its coarse labels) | On-device, free, no training; works per frame so it does not depend on camera motion |
| Why not a COCO detector | Loose goods are not COCO classes | Would often see nothing |
| Why not classical CV alone | Frame differencing and background subtraction assume a fixed camera; the phone is sometimes handheld | Unreliable in the mixed setup |
| Camera setup | Mixed (stand and handheld) | Must degrade safely |
| Tap on a chip | Reuse the existing search-add path (`_addProductFromSearch` -> `decideSale`) | Same quantity sheet, same bill-line command, no new billing concept |
| Failure behaviour | Show nothing; never block, delay or error in billing | Fallback only |

## Finding that shapes the design

The billing camera is owned by `mobile_scanner` 7.4.2. Verified in the plugin
source: it exposes no still capture and no frame stream; `BarcodeCapture.image`
is delivered only with a barcode detection (and only if `returnImage` is true).
"No barcode in view" is exactly when it provides nothing. A frame must come from
elsewhere, and only one component can own the camera at a time.

`mobile_scanner` is imported in exactly one file
(`features/scanner/presentation/barcode_scanner_view.dart`) and every caller
(billing, inventory scan page) consumes it through `scannerBuilder(onDetected)`
returning a `String`. Replacing the engine is therefore contained to one widget.

## Camera route (confirmed: A)

| Route | Description | Risk |
|---|---|---|
| **A. Staged (recommended)** | A **Suggest** button. Tapping pauses the barcode scanner briefly, takes one still, runs ML Kit object detection on that still, crops the object, calls the endpoint, shows chips, resumes scanning. | Barcode hot path untouched. One extra tap and a short camera handover. No auto-detect. |
| B. Replace the scanner | Move billing to the `camera` plugin with ML Kit barcode scanning and object detection on one live stream; enables auto-suggest. | Rewrites the scanning hot path; speed and accuracy must be re-validated on the owner's device (a low-end phone); collides with the open scanner-speed repairs. |

Decision: **A.** B only if the showcase proves its worth, behind a provider
switch that keeps the old widget, measured first, and after the scanner audit's
P0 busy-safe handoff repair lands.

## Spike result: ML Kit object detection (2026-10-15)

A throwaway screen (branch `spike/mlkit-object-detection`, not to be merged)
ran ML Kit object detection in stream mode on a Samsung SM-E066B, debug build,
back camera, most prominent object only. About 2.3 minutes, 819 frames, objects
held by hand and resting.

| Measure | Result |
|---|---|
| Frames with a box | 72% overall; 31 of 46 three-second windows at 60% or more |
| Empty scene | 0% (no false boxes while nothing was in view) |
| Box size | 9% to 59% of the frame |
| Time per frame | 10 to 30 ms early, 60 to 115 ms later, occasionally 170 to 250 ms (debug mode, phone warming) |
| Labels | Only the coarse "Home good"; useless, ignored by design |
| Errors | None |
| Owner's visual verdict | "Working fine" |

Reading: ML Kit reliably says "a prominent object is here and roughly where".
Stream-mode boxes flicker between frames, which does not matter because the
design needs one good box at the moment of the tap. The crop step is kept, with
the centre crosshair window as the fallback when no box is found. Not measured:
single still-image mode (what route A uses), a release build, and box accuracy
beyond the owner's visual judgement.

## On-device result (2026-10-15)

Run in debug mode on a Samsung SM-E066B against the dev backend over a USB tunnel,
suggestion flow on, with the model loaded.

| Check | Result |
|---|---|
| Suggest with a barcode-less item that has a stored photo | Chips appeared; tapping one added the product (owner: "works") |
| Backend log | 3 `product-matches` calls, all `200`; thumbnail fetch, product lookup and `POST /bills/{id}/lines` followed a chip tap; no errors |
| Scanner resumed after Suggest | Yes, per the owner |
| Barcode scan of a packaged item on the device | **Not visible in the log**; covered by the existing automated tests only |
| Time from tap to chips, camera handover time | **Not measured numerically** (the owner judged it acceptable); needs instrumentation if it matters |
| Switch off (`--dart-define=SUGGESTIONS_ENABLED=false`) on the device | Not run on the device; equivalence is covered by tests (no button, no chips, scanning adds a product) |

Placement note: the Suggest control is an icon at the bottom-right of the camera
panel. It was moved out of the action bar (three existing compact-layout tests
forbid an extra row) and out of the panel header (overflowed by 27 px at 360 px
width and 200% text).

## Backend change required

The match response currently returns only `product_id` and `score`. Chips need a
name and a thumbnail, and a Product to feed the add path. Add `name` and
`primary_image_id` to each match (cheap join in `match`), so the phone does not
fetch each product separately.

## Feature switch (requirement)

Both flows exist at once: the current barcode flow and the new suggestion flow.
One constant turns the new flow off so the app behaves exactly as it does today.

- `kBarcodelessSuggestionsEnabled` in `lib/core/config/feature_flags.dart`,
  default `true`, overridable at build time with
  `--dart-define=SUGGESTIONS_ENABLED=false`, and exposed to widgets through
  `suggestionsEnabledProvider` (overridable in tests).
- When it is `false`: no Suggest button, no chips, no camera plugin use, no ML
  Kit call, no network call. The billing widget tree and behaviour are the same
  as before this feature.
- Nothing in the existing barcode flow is modified to make this work; the new
  flow only adds to the action bar, the billing page and new files.

## Behaviour (route A)

1. The cashier taps **Suggest** (available when billing is editable and the
   user has `catalog.read`).
2. The scanner pauses (`ScannerPauseReason`), one still is captured, and the
   scanner resumes in a `finally` block whatever happens.
3. ML Kit finds the most prominent object; the still is cropped to its box
   (falling back to the centre crosshair window when nothing is found).
4. The crop is sent to the endpoint with a short timeout.
5. Up to 3 to 5 chips appear above the cart. Tapping one runs the existing add
   path. A barcode scan, bill switch, or a new Suggest clears the chips.
6. Empty result, timeout, `503` or any error: show nothing (a brief "No
   suggestion" hint at most).

## Open questions

- Camera handover cost: how long pausing `mobile_scanner`, taking a still with
  the `camera` plugin and resuming takes on the owner's phone, and whether the
  scanner resumes reliably. Measured in the first plan task; if it is too slow
  or flaky, fall back to the system camera through `image_picker`.
- Chip placement and count in the billing layout.
- Cool-down between Suggest taps.

## Non-goals

- Replacing the billing scanner (route B) in this phase.
- Automatic triggering without a button.
- Feedback capture for accepted and rejected suggestions.
- Telling apart sizes of one branded product.
- Any change to checkout, stock or bill-line semantics.

## Acceptance criteria

- With `kBarcodelessSuggestionsEnabled = false`, every existing billing and
  scanner test passes unchanged and the Suggest button and chips are absent.
- With the match endpoint unavailable, billing and barcode scanning behave
  exactly as before.
- Tapping a suggestion adds the product through the same path as search.
- Barcode scanning speed and accuracy are unchanged (measured before and after).
- A failed or empty suggestion never shows an error to the cashier.
