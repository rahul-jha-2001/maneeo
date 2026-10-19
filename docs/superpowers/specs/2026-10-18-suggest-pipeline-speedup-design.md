# Suggest pipeline speed-up (photo to suggestions on the phone)

**Date:** 2026-10-18
**Status:** Approved in conversation; stages B-D are gated on the measurements in stage A
**Builds on:** `2026-10-18-on-device-product-matching-design.md` (local matching, merged on this branch), `2026-10-18-on-device-matching-warmup` (model warm-up, committed)
**Platform:** Android only (owner: "No iOS needed"). Test device: Samsung Galaxy A06 (SM_E066B), a low-end phone.

## Intent

A Suggest tap on a barcode-less item takes about 2.3 to 3.3 s in a debug build, measured on the phone with `SCAN timing` logs (warm model, single-camera scanner, all taps matched locally):

| Stage | Debug build |
|---|---|
| Photo (`takePicture`) | 570-860 ms |
| Crop (`ObjectCropper`, Dart, main thread) | 470-790 ms |
| Preprocess (decode + resize in an isolate) | 100-770 ms |
| Inference (ONNX Runtime, native) | 800-1400 ms (425 ms once, with the scanner paused) |
| Rank | ~30 ms |

Two further problems: the crop runs on the UI isolate and froze the screen ("Skipped 105 frames"), and the JPEG is decoded and encoded several times (decode, resize, encode, ML Kit, decode, crop, encode, then decode again in preprocessing).

Goal: a warm tap that feels immediate, with no UI freeze, without making matches worse or unreliable.

## Goals and targets (measured in a PROFILE build, which compiles Dart ahead of time like release)

- Warm tap, tap to chips: **at most 1.5 s** median on the Galaxy A06. If stage A shows this is already met in profile mode, stages B-D shrink or stop.
- **No UI-thread freeze** during a suggestion: no frame gap above ~100 ms attributable to the suggest work (check `Skipped N frames` in logcat).
- Phone-vs-backend embedding agreement does not get worse than today (cosine ~0.998 against the backend vector for the fixture image; the PNG fixture tests stay at 1e-5).
- A failure anywhere still ends in the backend fallback or "no suggestions". Billing never waits on this.

## Non-goals and anti-goals

- No change to the model, to the stored vectors, to the sync, or to the backend.
- No quantised or smaller model in this work (it would make phone and backend vectors incomparable).
- Anti-goal: faster but wrong, such as a different crop or resize that quietly lowers match quality.
- Anti-goal: native code or lower-resolution input added without evidence it is needed.

## Stages

### A. Measure first (cheap)
1. **Profile-build baseline** of the current code: the `SCAN` timing lines on the phone.
2. **Analysis pause:** while a suggestion runs in single-camera mode, pause only the scanner's frame analysis (barcode and object detection), keep the camera preview running. Re-measure inference. Hypothesis: the live analysis competes with the model (inference was 425 ms with the scanner paused, 800-1400 ms with it running).
3. Decide B-D from the numbers.

### B. Fix the pipeline in Dart (no native code)
- **Decode once**, do all pixel work (orientation, crop, Pillow-style resize, normalise) in a background isolate. No JPEG re-encoding on the happy path.
- Give ML Kit the original capture (file path) instead of re-encoding a 1280 px copy; map its box back to the decoded image.
- Produce the 224x224 CHW float tensor directly from the crop. Encode a cropped JPEG only when the backend fallback needs one.
- The embedder gains an entry point that takes a prepared tensor; `embed(jpeg)` stays for fallback and tests.
- Keep the parity guarantee: the same Pillow-style bicubic resize already tested against the PNG fixtures.

### C. C++ for the pixel work, only if B misses the target
One native function `prepare(jpeg bytes, crop box) -> float[3*224*224]` on libjpeg-turbo, called through Dart FFI and built with CMake from the Android Gradle build (Android only, so no hooks or iOS packaging needed). Benefit: the same decoder family as the backend's Pillow, which should close the small average bias in vectors that comes from Dart's JPEG decoder. Safety net: the existing PNG and JPEG parity fixtures. Needs its own design and review before building.

### D. Photo from the preview frame, only if the photo step is still the largest cost
Replace `takePicture` (570-860 ms) with the latest preview frame (YUV, lower resolution). Needs care: colour conversion, orientation, ML Kit input format, and a match-quality check at the lower resolution. Needs its own design and an on-device quality check before it ships.

## Decisions made by me (change if wrong)
- Measure in a profile build, not release: a release build refuses plain-HTTP backends (the app requires `https://` in release), and the dev backend is HTTP over `adb reverse`.
- Stage B comes before any native code, because most of the cost is redundant decode and encode round trips, which is algorithmic, not a language problem.
- Stages C and D are separate designs, not part of the first plan.

## Left to the builder
Exact isolate arrangement and message passing, the shape of the prepared-input type, how the ML Kit box is mapped back, test fixtures, and the exact logging.
