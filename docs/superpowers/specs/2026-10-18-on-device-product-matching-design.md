# On-device product matching, button-triggered

**Date:** 2026-10-18
**Status:** Approved in conversation (assumptions confirmed by the owner)
**Builds on:** `docs/inventory/specs/2026-10-14-product-image-embeddings-design.md` (backend matcher), `docs/sync/specs/2026-10-17-device-data-sync-design.md` (embedding cache on device)

## Intent

Suggestions for barcode-less items currently fire on their own when the scanner
sees an object sit in the aim window, and every suggestion is a network call to
`POST /api/v1/product-matches`. The owner wants two changes:

1. **Only on tap.** The suggestion lookup runs only when the cashier presses the
   suggest button.
2. **Match on the phone.** The photo is embedded on the device and compared with
   the embedding cache that sync already stores locally. The backend is a
   fallback, not the first choice.

Suggestions stay a convenience. Billing never waits on, requires or fails because
of this feature, and the cashier always picks; nothing is added automatically.

## Goals

- No lookup (local or remote) starts without a button tap.
- A tap produces up to 5 suggestions from the local cache with no network call
  when the cache and model are usable.
- When local matching cannot run, the existing backend call is used instead,
  with the same timeout and the same "failure means no suggestions" behaviour.
- A vector made on the phone is comparable with vectors made by the backend.

## Non-goals

- Changing the backend matcher, the `/product-matches` contract, or sync.
- Embedding stored product photos on the phone. Stored vectors keep coming from
  the backend through sync.
- A vector database or approximate search. Exact dot-product scoring over the
  cached vectors, as the backend does.
- Auto-adding a suggestion to a bill.
- Deleting the auto-trigger code.

## Anti-goals

- A suggestion lookup that blocks scanning, billing or the UI thread.
- Ranking against vectors from a different model.
- Showing an error to the cashier when matching fails. Failure is "no suggestions".

## Decisions (owner-confirmed)

| Topic | Decision |
|---|---|
| Trigger | Button only. `_onObjectSteady` stops starting suggestions. |
| Model | The backend model, `dinov2-small-onnx-v1`, 384 dimensions, shipped inside the app. |
| Local matching | Embed on device, score against `ProductEmbeddings`, return the top 5. |
| Fallback | If local matching cannot run, call `/product-matches` as today. |

## Decisions made by me (builder-facing, change if wrong)

- **Auto trigger:** keep the code, set `autoSuggestEnabledProvider` to off by
  default, so the change is a flag flip and not a deletion.
- **Inference runtime:** an on-device ONNX runtime Flutter package is added
  (none exists in `pubspec.yaml`). Pick the maintained option at plan time.
- **Preprocessing:** reproduce `store/backend/src/visual/embedder.py` exactly: RGB,
  resize so the short edge is 256 (bicubic), centre-crop 224, scale to 0..1,
  normalise with mean `[0.485, 0.456, 0.406]` and std `[0.229, 0.224, 0.225]`,
  CHW float32, then L2-normalise the output. Output is `pooler_output` when the
  model has it, otherwise the first token of the first output.
- **Candidate pool, locally:** vectors whose `modelId` equals the bundled model
  id and whose product is active and has no active barcode, best score per
  product, minimum score equal to the backend `MATCH_MIN_SCORE`.
- **Model file:** a bundled asset, loaded lazily on first tap and then kept in
  memory. Inference runs off the UI isolate.

## Behaviour

On tap:

1. Capture a still and crop it (existing `StillCapture` and `ObjectCropper`).
2. Try local: model loads, the cache has vectors for this store and bundled
   model id, embed succeeds, score and rank. Return the matches, even if empty
   after the minimum score. An empty local result is a real answer; it does not
   trigger the fallback.
3. Fall back to the backend call only when local could not run: no cached
   vectors, cached model id differs from the bundled model id, model asset
   missing or failed to load, or embedding threw.
4. Any failure or timeout of the fallback is "no suggestions".

The existing controller rules stay: one run at a time, epoch drop for results
that finish after `clear()`, scanner resumed exactly once, outer timeout.

## Parity check (required)

A unit/integration check that the Dart embedder and the backend embedder agree:
embed the same fixture image in Dart and compare with a vector produced by the
backend embedder (stored as a fixture). Cosine similarity must be at or above a
threshold set at plan time (expected very close to 1). If the Dart resize cannot
reach it, the fix is in the Dart preprocessing, not in lowering the threshold
unexamined.

## Testing

- Button-only: object-steady no longer starts a suggestion; the button does.
- Local matcher: ranking, best score per product, excludes barcoded, inactive
  and other-model vectors, minimum score, empty result does not fall back.
- Fallback: each "cannot run" case calls the remote repository once; success
  does not call it.
- Embedder parity against the backend fixture.
- Failure handling: every failure ends in the empty state and the scanner
  resumes.

## Left to the builder

Runtime package choice, how the model asset is packaged and its size budget,
the isolate arrangement, the parity threshold, and where the local matcher
lives relative to `ProductMatchRepository` (a composite repository that tries
local then remote is the obvious shape).
