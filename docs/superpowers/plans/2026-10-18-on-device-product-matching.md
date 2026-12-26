# On-Device Product Matching Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Suggestions for barcode-less items run only when the cashier taps the suggest button, and are computed on the phone against the synced embedding cache, falling back to the backend only when local matching cannot run.

**Architecture:** A new `LocalFirstProductMatchRepository` implements the existing `ProductMatchRepository` interface. It tries a `LocalProductMatcher` (on-device embed + dot-product ranking over the `ProductEmbeddings` Drift table) and falls back to `RemoteProductMatchRepository` only when local matching reports it cannot run. `SuggestionController` is unchanged. The auto trigger is gated off behind a provider.

**Tech Stack:** Flutter, Riverpod, Drift, `image` package (already present), an ONNX runtime Flutter package (new), DINOv2-small ONNX (`dinov2-small-onnx-v1`, 384-dim).

**Spec:** `docs/superpowers/specs/2026-10-18-on-device-product-matching-design.md`. Backend reference: `store/backend/src/visual/embedder.py`, `store/backend/src/visual/matcher.py`.

## Global Constraints

- Model id `dinov2-small-onnx-v1`, dimension 384, output L2-normalised.
- Preprocess exactly: RGB, short edge to 256 (bicubic), centre-crop 224, /255, mean `[0.485, 0.456, 0.406]`, std `[0.229, 0.224, 0.225]`, CHW float32. Output `pooler_output` if present, else first token of first output.
- Local rank: only vectors with `modelId == bundledModelId`; active product with no barcode and no active selling option barcode; best score per product; keep scores `>= 0.5` (backend `MATCH_MIN_SCORE` default); top 5.
- An empty local result is a final answer and does not trigger the fallback.
- Any failure ends in "no suggestions". Billing never waits on or fails because of this.
- Run `graphify update .` after code changes (AGENTS.md).

## Review Focus

- Cache table empty or the store has no embeddings yet: fall back to remote, once.
- Cached `modelId` differs from the bundled model id: fall back, do not rank mixed models.
- Vector blob with the wrong length or non-finite values: skip that row, do not crash.
- Two taps in quick succession: controller already ignores the second; matcher must hold no shared mutable state.
- Model asset missing in a test or dev build: fall back, no crash.

---

### Task 1: Suggestions only on button tap

**Files:**
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart` (`_onObjectSteady` at ~728; add provider near `autoSuggestEnabledProvider` at ~111)
- Test: `store/app/test/features/billing/presentation/billing_page_test.dart`

**Interfaces:**
- Produces: `final autoSuggestOnObjectSteadyProvider = Provider<bool>((ref) => false);` in `billing_page.dart`.

- [ ] **Step 1: Write failing tests** in `billing_page_test.dart`, next to the existing auto-suggest tests (~1623, ~1755): `object steady does not start a suggestion by default` (auto single-camera on, fire the `onObjectSteady` callback, assert the fake match repository got 0 calls) and `object steady starts a suggestion when autoSuggestOnObjectSteadyProvider is true` (override to true, assert 1 call). Keep the existing tests that override the old behaviour passing by overriding the new provider to `true` there.
- [ ] **Step 2: Run** `cd app && flutter test test/features/billing/presentation/billing_page_test.dart` — Expected: the new default test FAILS.
- [ ] **Step 3: Add the provider; at the top of `_onObjectSteady`, `if (!ref.read(autoSuggestOnObjectSteadyProvider)) return;`.** The tap path `_suggest` is untouched.
- [ ] **Step 4: Run the same file** — Expected: PASS. Also confirm by reading `billing_page.dart` ~336-345 and the build that the Suggest button still renders in single-camera mode; if it hides there, show it (add a test `suggest button visible in single camera mode`).
- [ ] **Step 5: Commit** `feat(suggestions): only suggest on button tap`.

---

### Task 2: Dart preprocessing parity with the backend

**Files:**
- Create: `store/app/lib/features/suggestions/application/embedding_preprocess.dart`
- Create: `store/app/test/features/suggestions/application/embedding_preprocess_test.dart`
- Create: `store/app/test/fixtures/embedding/parity.jpg`, `store/app/test/fixtures/embedding/parity_expected.json`
- Create: `store/backend/scripts/make_embedding_parity_fixture.py`

**Interfaces:**
- Produces: `Float32List preprocessForEmbedding(Uint8List jpeg)` (length `3*224*224`, CHW) and `const kEmbeddingModelId = 'dinov2-small-onnx-v1'`, `const kEmbeddingDim = 384`.

- [ ] **Step 1: Write `make_embedding_parity_fixture.py`** that loads a fixed sample image (commit a small one as `parity.jpg`), calls `_preprocess` from `src/visual/embedder.py`, and writes `parity_expected.json` with `{"first": [first 32 floats], "mean": float, "sum": float}` of the flattened tensor, plus the full `embed()` vector as `"vector"` when `EMBEDDING_MODEL_PATH` is set (else omit it). Run: `cd backend && python scripts/make_embedding_parity_fixture.py`.
- [ ] **Step 2: Write failing tests**: `preprocess output has 3*224*224 values`; `preprocess matches backend tensor`: each of the 32 `first` values within `0.05` and `mean` within `0.01` (bicubic implementations differ slightly; tighten if achievable).
- [ ] **Step 3: Run** `flutter test test/features/suggestions/application/embedding_preprocess_test.dart` — Expected: FAIL (file missing).
- [ ] **Step 4: Implement `preprocessForEmbedding`** with the `image` package: `bakeOrientation`, resize with `Interpolation.cubic` so the short edge is 256 (keep `max(224, round(dim*scale))` like the backend), centre-crop 224, normalise to CHW. If the tolerance cannot be met, fix the resize, do not widen tolerances without recording why in the test.
- [ ] **Step 5: Run tests** — Expected: PASS. **Commit** `feat(suggestions): dart embedding preprocessing matching backend`.

---

### Task 3: On-device embedder (ONNX)

**Files:**
- Modify: `store/app/pubspec.yaml` (add the ONNX runtime package; add `assets/models/` to assets)
- Create: `store/app/lib/features/suggestions/data/image_embedder.dart`
- Create: `store/app/lib/features/suggestions/data/onnx_image_embedder.dart`
- Create: `store/app/scripts/fetch_local_model.sh` (copies `EMBEDDING_MODEL_PATH` to `store/app/assets/models/dinov2-small.onnx`)
- Modify: `app/.gitignore` (ignore the model file)
- Test: `store/app/test/features/suggestions/data/onnx_image_embedder_test.dart`

**Interfaces:**
- Consumes: `preprocessForEmbedding`, `kEmbeddingModelId`, `kEmbeddingDim` (Task 2).
- Produces:
  ```dart
  abstract interface class ImageEmbedder {
    String get modelId;
    Future<Float32List> embed(Uint8List jpeg); // L2-normalised, length 384
  }
  final class ModelUnavailableException implements Exception { const ModelUnavailableException(this.message); final String message; }
  final class OnnxImageEmbedder implements ImageEmbedder { OnnxImageEmbedder({String assetPath = 'assets/models/dinov2-small.onnx'}); }
  ```

- [ ] **Step 1: Pick the maintained ONNX runtime package for Flutter** (check pub.dev for Android+iOS support and license) and add it. Record the choice and the model size in the commit message. Run `scripts/fetch_local_model.sh` locally to place the model.
- [ ] **Step 2: Write failing tests**: `embed returns 384 unit-norm values` and `embed matches backend vector` (cosine to `parity_expected.json["vector"]` >= 0.98; both skipped with a clear reason when the asset or the fixture vector is absent); `embed throws ModelUnavailableException when the asset is missing` (runs everywhere).
- [ ] **Step 3: Run** `flutter test test/features/suggestions/data/onnx_image_embedder_test.dart` — Expected: FAIL.
- [ ] **Step 4: Implement `OnnxImageEmbedder`**: lazy-load the session once from the asset, run preprocessing and inference off the UI isolate, pick `pooler_output` else first token, L2-normalise, throw `ModelUnavailableException` when the asset cannot load. If the parity cosine is below the threshold, fix preprocessing (Task 2), not the threshold.
- [ ] **Step 5: Run tests; run one real-device or emulator smoke embed and record latency in the commit message.** **Commit** `feat(suggestions): bundle on-device image embedder`.

---

### Task 4: Local matcher over the embedding cache

**Files:**
- Create: `store/app/lib/features/suggestions/data/local_product_matcher.dart`
- Test: `store/app/test/features/suggestions/data/local_product_matcher_test.dart`

**Interfaces:**
- Consumes: `ImageEmbedder` (Task 3), `AppDatabase` tables `productEmbeddings`, `products`, `sellingOptions`, `syncMetadata`.
- Produces:
  ```dart
  final class LocalMatchUnavailable implements Exception { const LocalMatchUnavailable(this.reason); final String reason; }
  final class LocalProductMatcher {
    LocalProductMatcher({required AppDatabase database, required ImageEmbedder embedder, double minScore = 0.5, int k = 5});
    Future<List<ProductSuggestion>> match(Uint8List jpeg); // throws LocalMatchUnavailable
  }
  ```

- [ ] **Step 1: Write failing tests** with an in-memory Drift DB and a fake `ImageEmbedder`: `ranks by cosine and returns best score per product`; `excludes products with a barcode, with an active pack barcode, and inactive products`; `ignores vectors of another model id`; `drops scores below minScore and returns empty without throwing`; `returns at most 5`; `skips a vector of the wrong length`; `throws LocalMatchUnavailable when the table has no vectors for the bundled model id`; `throws LocalMatchUnavailable when the embedder throws ModelUnavailableException`.
- [ ] **Step 2: Run** `flutter test test/features/suggestions/data/local_product_matcher_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement `match`**: embed first (map any embedder failure to `LocalMatchUnavailable`), load candidate rows (join embeddings to products, filter active, no `products.barcode`, no active `sellingOptions.barcode`, `modelId` equal), unpack little-endian float32 from the blob, dot-product, best per product, filter, sort, take `k`. `ProductSuggestion.name` from `products.name`; `primaryImageId` is the winning vector's `imageId`.
- [ ] **Step 4: Run tests** — Expected: PASS. **Commit** `feat(suggestions): match photos against the local embedding cache`.

---

### Task 5: Local-first repository with backend fallback, wired in

**Files:**
- Create: `store/app/lib/features/suggestions/data/local_first_product_match_repository.dart`
- Modify: `store/app/lib/features/suggestions/application/suggestion_providers.dart`
- Test: `store/app/test/features/suggestions/data/local_first_product_match_repository_test.dart`
- Test: `store/app/test/features/suggestions/application/suggestion_controller_test.dart` (adjust overrides if needed)

**Interfaces:**
- Consumes: `LocalProductMatcher`, `LocalMatchUnavailable` (Task 4), `ProductMatchRepository`, `RemoteProductMatchRepository`.
- Produces: `final class LocalFirstProductMatchRepository implements ProductMatchRepository { LocalFirstProductMatchRepository({required LocalProductMatcher local, required ProductMatchRepository remote}); }` and `localProductMatcherProvider`, `imageEmbedderProvider` in `suggestion_providers.dart`; `productMatchRepositoryProvider` now returns the local-first repository.

- [ ] **Step 1: Write failing tests** (fake local and fake remote): `returns local matches and never calls remote`; `empty local result is returned and remote is not called`; `calls remote exactly once when local throws LocalMatchUnavailable`; `propagates a remote failure so the controller shows no suggestions`; `calls remote once when local throws an unexpected error` (any local failure counts as "cannot run", per the spec's "embedding threw" case).
- [ ] **Step 2: Run** the new test file — Expected: FAIL.
- [ ] **Step 3: Implement the repository and wire the providers** (`AppDatabase` provider already exists in `repository_providers.dart`; use it). Keep `RemoteProductMatchRepository` unchanged and constructed as before.
- [ ] **Step 4: Run** `flutter test test/features/suggestions test/features/billing` — Expected: all PASS.
- [ ] **Step 5: Run `flutter analyze` (no new warnings) and `graphify update .`. Commit** `feat(suggestions): local-first matching with backend fallback`.

---

### Task 6: End-to-end check

- [ ] **Step 1:** On a device with synced embeddings, tap Suggest on a barcode-less item in airplane mode: suggestions appear with no network call. Record the latency.
- [ ] **Step 2:** With the model asset removed, tap Suggest online: results come from the backend (check backend logs for `/product-matches`).
- [ ] **Step 3:** Hold an item steady in single-camera mode without tapping: nothing starts.
- [ ] **Step 4:** Mark the result in the PR description, including the preprocessing parity numbers from Task 2 and model size/latency from Task 3.
