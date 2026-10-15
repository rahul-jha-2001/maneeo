# Barcode-less Suggestions: Improvement Backlog

**Status:** Open backlog. Written when phase C was merged (2026-10-15) so the
review findings and known limits survive outside the working notes.
**Feature:** `docs/inventory/specs/2026-10-15-barcodeless-suggestions-in-billing-design.md`

The first version is deliberately small: a manual Suggest icon, one still photo,
an ML Kit crop, the phase B match endpoint, and one-tap chips, behind
`kBarcodelessSuggestionsEnabled`. Everything below is known and not yet done.

## Hardening (found by the final review, deferred)

| # | Item | Why it matters | Likely fix |
|---|---|---|---|
| 1 | No sync point between `pauseScanner()` and opening the camera | Both plugins share one camera provider; works on the tested phone, otherwise an 8 s stall and no chips | Await the end of a frame plus a short delay before capturing |
| 2 | Store switch during Suggest resumes the scanner on a disposed notifier | Unhandled error and a possibly stuck state in a rare race | Resolve the workspace notifier from the `ProviderScope` container at resume time |
| 3 | Crop (decode, rotate, resize, encode) runs on the UI isolate | A few hundred ms of jank while the cashier waits | `Isolate.run` / `compute` |
| 4 | The captured photo file is never deleted | One image left in the cache per Suggest | Delete the file after reading its bytes |
| 5 | `catalog.read` is not checked for Suggest | Users without it pay for a capture, then get a 403 shown as empty | Hide or disable the icon without the permission |
| 6 | A barcode detected between pause and widget removal clears the chips mid-flight | Result silently dropped (billing unaffected) | Ignore detections while a suggestion is working |
| 7 | Native camera and ML Kit code ships even with the switch off | Several MB per ABI | Product decision: accept, or split a build flavour |
| 8 | iOS deployment target is 15.0; the ML Kit pods need 15.5; there is no Podfile | An iOS build fails at `pod install` | Raise the target to 15.5, handle `EXCLUDED_ARCHS` for Apple Silicon simulators |

## Tests still missing

- EXIF orientation handling in `ObjectCropper`.
- A chip whose product needs the quantity sheet (measured option).
- The flag compiled off on a real device (it is covered by tests only).

## Not measured

- Barcode scanning speed and accuracy before and after the feature (a spec
  acceptance criterion).
- Time from tapping Suggest to chips, and the camera handover time, as numbers.
  The owner judged both acceptable on one phone.
- Model quality on a catalogue with several similar-looking barcode-less items
  (the test store had one embedded product).
- `MATCH_MIN_SCORE` (0.5) has not been tuned on real items.

## Ideas that came up during the work

1. **Automatic suggestion (route B).** Replace the billing scanner with the
   `camera` plugin plus ML Kit for barcodes and objects on one live stream, so a
   suggestion appears with no tap. Highest risk: it rewrites the scanning hot
   path and collides with the scanner-speed audit. Do it only behind a provider
   switch that keeps the current widget, measure first, and after the audit's
   P0 busy-safe handoff repair.
2. **Better matching.** Index several crops of each stored photo (multi-crop),
   evaluate a second embedding model on the owner's own items, and tune the
   score threshold from real data. Look-alike packs of one brand line share a
   label and differ only in size; resolving that needs the selling-option step
   or text read from the pack.
3. **Feedback capture.** Record which chip was accepted or ignored, to measure
   quality before changing models or thresholds (listed in the roadmap).
4. **Interaction polish.** Chip placement and count, a cool-down between taps, a
   "no suggestion" hint, haptics on a hit, and showing the match score band.
5. **Related earlier backlog.** A detail-page thumbnail (phase A), removing the
   disabled legacy photo control from the product form, and a request-size limit
   on image uploads.
