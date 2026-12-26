# Barcode-less Suggestions in Billing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a **Suggest** button to billing that photographs the item, finds and crops it with ML Kit, asks the phase B endpoint for likely barcode-less products, and shows them as one-tap chips, behind a single switch that restores today's behaviour when off.

**Architecture:** A new `features/suggestions` area holds the still capture (`camera` plugin), the object cropper (ML Kit behind a `BoxFinder` function), a match repository and a small Riverpod controller. The billing page only gains a button, a chips row and a call to its existing `_addProductFromSearch`. A compile-time constant gates every new code path.

**Tech Stack:** Flutter, Riverpod 3, `camera`, `google_mlkit_object_detection`, `image`, `mobile_scanner` (unchanged); FastAPI backend (one small response change).

**Spec:** `docs/inventory/specs/2026-10-15-barcodeless-suggestions-in-billing-design.md` (read it first)

## Global Constraints

- **Feature switch:** `kBarcodelessSuggestionsEnabled` in `store/app/lib/core/config/feature_flags.dart`, default `true`, overridable with `--dart-define=SUGGESTIONS_ENABLED=false`, exposed as `suggestionsEnabledProvider`. When `false`: no Suggest button, no chips, no camera plugin call, no ML Kit call, no network call, and the billing widget tree is the same as before.
- **The barcode flow is not modified:** `BarcodeScannerView`, `ScanGate`, `acceptDetection`, `resolveBarcode` and the unknown-barcode sheet must not change behaviour.
- **Billing never depends on suggestions:** any error, timeout, `503` or empty result shows no chips and no error to the cashier; the scanner is always resumed exactly once.
- Suggestions are enabled only when the scanner status is `ready` and the user can update the bill; Suggest is disabled while a search, quantity sheet or scan is in flight.
- A chip tap adds the product through `_addProductFromSearch` (same path as search): no new bill-line command.
- Match request timeout: **8 seconds**; still capture timeout: **8 seconds** per step.
- Chips: at most **5**, each showing the product name and its primary photo thumbnail when it has one.
- Crop: pad the ML Kit box by **10%**; when no usable box is found (none, error, or under 2% of the image) crop the centre **60%**; downscale to at most **1280 px** on the long edge; upright (EXIF baked) JPEG.
- Backend: `name` and `primary_image_id` added to each match; no other API change. Style: ruff line length 100, mypy strict.
- Tests that touch the backend database use a test database: `DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_embeddings` (never `retail_db`; the suite now refuses non-test names). `unset PYTHONPATH` before `.venv/bin/pytest`.
- Flutter SDK is `/home/rahul/some-shit/.tooling/flutter/bin/flutter` (not on PATH). Run the app on a device with `flutter run`, do not build APKs.

## Review Focus

- **Switch off must equal today.** With the flag `false` the Suggest button and chips are absent and no suggestion dependency is touched. (Task 5 tests)
- **The scanner must always resume, exactly once**, whether capture returns nothing, the crop throws, the request times out, or it succeeds. (Task 4 tests)
- **Double tap on Suggest** must not start two captures. (Task 4 test)
- **A chip whose product no longer exists or is inactive** (`getById` returns null) must not crash and must clear the chips. (Task 5 test)
- **Chips from one bill must not appear on another bill** after switching. (Task 5 test)
- **A barcode scanned while chips are showing** clears them. (Task 5 test)
- **User without permission** (match returns `403`) behaves as "no suggestions". (Task 2 test)

## File Structure

| File | Responsibility |
|---|---|
| `store/backend/src/visual/matcher.py` (modify) | `Match` gains `name`, `primary_image_id` |
| `store/backend/src/visual/schemas.py`, `router.py` (modify) | Response items carry them |
| `store/app/lib/core/config/feature_flags.dart` (create) | The switch |
| `store/app/lib/features/suggestions/domain/product_suggestion.dart` (create) | `ProductSuggestion` |
| `store/app/lib/features/suggestions/data/product_match_repository.dart` (create) | Interface + remote implementation |
| `store/app/lib/features/suggestions/data/still_capture.dart` (create) | `StillCapture` + `CameraStillCapture` |
| `store/app/lib/features/suggestions/data/mlkit_box_finder.dart` (create) | ML Kit adapter (`BoxFinder`) |
| `store/app/lib/features/suggestions/application/object_cropper.dart` (create) | Bake, find box, pad, crop, fallback |
| `store/app/lib/features/suggestions/application/suggestion_providers.dart` (create) | Providers |
| `store/app/lib/features/suggestions/application/suggestion_controller.dart` (create) | State and the suggest flow |
| `store/app/lib/features/billing/presentation/workspace/suggestion_chips.dart` (create) | Chips row |
| `store/app/lib/features/billing/presentation/workspace/billing_action_bar.dart` (modify) | Suggest button |
| `store/app/lib/features/billing/presentation/billing_page.dart` (modify) | Wiring |
| `store/app/lib/features/billing/application/billing_workspace_state.dart` (modify) | `ScannerPauseReason.suggestionCapture` |
| `store/app/pubspec.yaml` (modify) | `camera`, `google_mlkit_object_detection` |

---

### Task 1: Backend returns name and primary photo with each match

**Files:**
- Modify: `store/backend/src/visual/matcher.py`, `store/backend/src/visual/schemas.py`, `store/backend/src/visual/router.py`
- Test: `store/backend/tests/test_visual_matcher.py`, `store/backend/tests/test_product_matches_api.py`

**Interfaces:**
- Produces: `Match(product_id: uuid.UUID, score: float, name: str = "", primary_image_id: uuid.UUID | None = None)`; response items `{ "product_id", "name", "primary_image_id", "score" }`.

- [ ] **Step 1: Write the failing tests**

Append to `store/backend/tests/test_visual_matcher.py`:

```python
@pytest.mark.asyncio
async def test_match_results_carry_name_and_primary_image_id() -> None:
    async with _store_ctx() as (client, store_id, headers):
        embedder = FakeEmbedder()
        pid, _ = await create_product(client, headers, "Loose Onion")
        await upload_photo(client, headers, pid, jpeg(RED))
        await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid))
        primary = await _first_image_id(pid)
        async with async_session_factory() as s:
            results = await match(s, embedder, store_id, jpeg(RED), k=5, min_score=0.0)
        assert [(m.name, m.primary_image_id) for m in results] == [("Loose Onion", primary)]
```

In `store/backend/tests/test_product_matches_api.py`, inside `test_upload_of_barcodeless_product_is_embedded_and_matchable`, after `body = res.json()` add:

```python
        first = body["matches"][0]
        assert first["name"] == "Loose Onion"
        assert first["primary_image_id"] is not None
```

- [ ] **Step 2: Run to verify failure**

Run: `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_embeddings .venv/bin/pytest tests/test_visual_matcher.py::test_match_results_carry_name_and_primary_image_id tests/test_product_matches_api.py -q`
Expected: FAIL (`AttributeError: 'Match' object has no attribute 'name'` and a `KeyError: 'name'`).

- [ ] **Step 3: Implement**

In `store/backend/src/visual/matcher.py` change the dataclass:

```python
@dataclass(frozen=True)
class Match:
    product_id: uuid.UUID
    score: float
    name: str = ""
    primary_image_id: uuid.UUID | None = None
```

In `match()` replace the row query's select list and the tail of the function:

```python
    rows = (
        await db.execute(
            select(ProductImage.product_id, Product.name, ProductImage.embedding)
            .join(
                Product,
                and_(
                    Product.id == ProductImage.product_id,
                    Product.store_id == ProductImage.store_id,
                ),
            )
            .where(
                ProductImage.store_id == store_id,
                Product.is_active.is_(True),
                ProductImage.embedding.is_not(None),
                ProductImage.embedding_model == embedder.model_id,
                ~_has_active_barcode(Product.id, Product.store_id),
            )
        )
    ).all()

    best: dict[uuid.UUID, float] = {}
    names: dict[uuid.UUID, str] = {}
    for product_id, name, raw in rows:
        if raw is None:
            continue
        vector = unpack_vector(bytes(raw))
        if vector.shape[0] != query.shape[0]:
            continue
        score = float(np.dot(query, vector))
        names[product_id] = name
        if score > best.get(product_id, -2.0):
            best[product_id] = score

    ranked = sorted(best.items(), key=lambda item: item[1], reverse=True)
    top = [(p, s) for p, s in ranked if s >= min_score][:k]
    if not top:
        return []
    primary_rows = (
        await db.execute(
            select(ProductImage.product_id, ProductImage.id).where(
                ProductImage.store_id == store_id,
                ProductImage.product_id.in_([p for p, _ in top]),
                ProductImage.position == 0,
            )
        )
    ).all()
    primary = {product_id: image_id for product_id, image_id in primary_rows}
    return [
        Match(product_id=p, score=s, name=names[p], primary_image_id=primary.get(p))
        for p, s in top
    ]
```

In `store/backend/src/visual/schemas.py`:

```python
class ProductMatchItem(BaseModel):
    product_id: uuid.UUID
    name: str
    primary_image_id: uuid.UUID | None = None
    score: float
```

In `store/backend/src/visual/router.py` build the items with the new fields:

```python
        matches=[
            ProductMatchItem(
                product_id=m.product_id,
                name=m.name,
                primary_image_id=m.primary_image_id,
                score=m.score,
            )
            for m in results
        ],
```

- [ ] **Step 4: Run to verify pass, lint, commit**

Run the same pytest command, then the whole backend suite once with the same `DATABASE_URL`; then `.venv/bin/ruff check src tests && .venv/bin/ruff format --check src tests && .venv/bin/mypy src`.
Expected: PASS, clean.

```bash
git add store/backend/src/visual store/backend/tests/test_visual_matcher.py store/backend/tests/test_product_matches_api.py
git commit -m "feat(visual): matches carry product name and primary photo id"
```

---

### Task 2: Feature switch, suggestion model and match repository

**Files:**
- Create: `store/app/lib/core/config/feature_flags.dart`, `store/app/lib/features/suggestions/domain/product_suggestion.dart`, `store/app/lib/features/suggestions/data/product_match_repository.dart`
- Test: `store/app/test/features/suggestions/data/product_match_repository_test.dart`, `store/app/test/core/config/feature_flags_test.dart`

**Interfaces:**
- Produces:

```dart
const bool kBarcodelessSuggestionsEnabled;           // feature_flags.dart
final class ProductSuggestion { productId, name, primaryImageId (String?), score (double); fromJson }
abstract interface class ProductMatchRepository { Future<List<ProductSuggestion>> match(Uint8List jpegBytes); }
final class RemoteProductMatchRepository implements ProductMatchRepository {
  RemoteProductMatchRepository({required ApiClient apiClient, Duration timeout = const Duration(seconds: 8)});
}
```

- [ ] **Step 1: Write the failing tests**

Create `store/app/test/core/config/feature_flags_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/config/feature_flags.dart';

void main() {
  test('suggestions are enabled by default and a build flag can switch them off', () {
    // The default compile-time value is true; --dart-define=SUGGESTIONS_ENABLED=false
    // flips it. This test documents and pins the default.
    expect(kBarcodelessSuggestionsEnabled, isTrue);
  });
}
```

Create `store/app/test/features/suggestions/data/product_match_repository_test.dart` (copy the `ApiClient` + `MockClient` construction helper from `test/core/network/api_client_multipart_test.dart`):

```dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/errors/app_exception.dart';
import 'package:app/core/network/api_client.dart';
import 'package:app/features/suggestions/data/product_match_repository.dart';

RemoteProductMatchRepository _repo(
  MockClient mock, {
  Duration timeout = const Duration(seconds: 8),
}) => RemoteProductMatchRepository(
  apiClient: ApiClient(
    config: const AppConfig(apiBaseUrl: 'http://test'),
    tokenProvider: ({bool forceRefresh = false}) async => 'tok',
    storeIdProvider: () => 'store-1',
    httpClient: mock,
  ),
  timeout: timeout,
);

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  test('posts the image to /api/v1/product-matches and parses suggestions', () async {
    late http.BaseRequest seen;
    final mock = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode({
          'model_id': 'm',
          'matches': [
            {'product_id': 'p1', 'name': 'Loose Onion', 'primary_image_id': 'i1', 'score': 0.91},
            {'product_id': 'p2', 'name': 'Potato', 'primary_image_id': null, 'score': 0.62},
          ],
        }),
        200,
      );
    });
    final result = await _repo(mock).match(bytes);
    expect(seen.method, 'POST');
    expect(seen.url.path, '/api/v1/product-matches');
    expect(result.map((s) => s.name), ['Loose Onion', 'Potato']);
    expect(result.first.primaryImageId, 'i1');
    expect(result.last.primaryImageId, isNull);
    expect(result.first.score, closeTo(0.91, 1e-9));
  });

  test('an empty match list is an empty result', () async {
    final mock = MockClient(
      (_) async => http.Response(jsonEncode({'model_id': 'm', 'matches': []}), 200),
    );
    expect(await _repo(mock).match(bytes), isEmpty);
  });

  test('403 surfaces as an AppException for the caller to swallow', () async {
    final mock = MockClient(
      (_) async => http.Response(
        jsonEncode({'error': {'code': 'permission_denied', 'message': 'no'}}),
        403,
      ),
    );
    expect(() => _repo(mock).match(bytes), throwsA(isA<AppException>()));
  });

  test('a slow server times out instead of hanging', () async {
    final mock = MockClient((_) async {
      await Future<void>.delayed(const Duration(seconds: 2));
      return http.Response(jsonEncode({'matches': []}), 200);
    });
    expect(
      () => _repo(mock, timeout: const Duration(milliseconds: 100)).match(bytes),
      throwsA(isA<Exception>()),
    );
  });
}
```

- [ ] **Step 2: Run to verify failure**

Run: `cd app && /home/rahul/some-shit/.tooling/flutter/bin/flutter test test/core/config test/features/suggestions/data`
Expected: FAIL (files do not exist).

- [ ] **Step 3: Implement**

Create `store/app/lib/core/config/feature_flags.dart`:

```dart
/// Master switch for barcode-less product suggestions in billing.
///
/// `false` makes billing behave exactly as it did before the feature: no Suggest
/// button, no chips, no camera plugin use, no ML Kit call and no network call.
/// Override at build or run time with `--dart-define=SUGGESTIONS_ENABLED=false`.
const bool kBarcodelessSuggestionsEnabled = bool.fromEnvironment(
  'SUGGESTIONS_ENABLED',
  defaultValue: true,
);
```

Create `store/app/lib/features/suggestions/domain/product_suggestion.dart`:

```dart
final class ProductSuggestion {
  const ProductSuggestion({
    required this.productId,
    required this.name,
    required this.score,
    this.primaryImageId,
  });

  final String productId;
  final String name;
  final String? primaryImageId;
  final double score;

  factory ProductSuggestion.fromJson(Map<String, dynamic> json) {
    return ProductSuggestion(
      productId: json['product_id'] as String,
      name: json['name'] as String,
      primaryImageId: json['primary_image_id'] as String?,
      score: (json['score'] as num).toDouble(),
    );
  }
}
```

Create `store/app/lib/features/suggestions/data/product_match_repository.dart`:

```dart
import 'dart:typed_data';

import 'package:app/core/network/api_client.dart';
import 'package:app/features/suggestions/domain/product_suggestion.dart';

abstract interface class ProductMatchRepository {
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes);
}

final class RemoteProductMatchRepository implements ProductMatchRepository {
  RemoteProductMatchRepository({
    required this.apiClient,
    this.timeout = const Duration(seconds: 8),
  });

  final ApiClient apiClient;
  final Duration timeout;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    final json = await apiClient
        .postMultipart(
          '/api/v1/product-matches',
          fieldName: 'file',
          bytes: jpegBytes,
          filename: 'item.jpg',
        )
        .timeout(timeout);
    final matches = (json as Map<String, dynamic>)['matches'] as List<dynamic>;
    return matches
        .map((m) => ProductSuggestion.fromJson(m as Map<String, dynamic>))
        .toList();
  }
}
```

- [ ] **Step 4: Run to verify pass, analyze, commit**

Run: `cd app && FLUTTER=/home/rahul/some-shit/.tooling/flutter/bin/flutter; $FLUTTER test test/core/config test/features/suggestions/data && $FLUTTER analyze lib/core/config lib/features/suggestions test/core/config test/features/suggestions`
Expected: PASS, no issues.

```bash
git add store/app/lib/core/config store/app/lib/features/suggestions store/app/test/core/config store/app/test/features/suggestions
git commit -m "feat(suggestions): feature switch, suggestion model and match repository"
```

---

### Task 3: Still capture and object cropper

**Files:**
- Modify: `store/app/pubspec.yaml`
- Create: `store/app/lib/features/suggestions/data/still_capture.dart`, `store/app/lib/features/suggestions/data/mlkit_box_finder.dart`, `store/app/lib/features/suggestions/application/object_cropper.dart`
- Test: `store/app/test/features/suggestions/application/object_cropper_test.dart`

**Interfaces:**
- Produces:

```dart
abstract interface class StillCapture { Future<Uint8List?> capture(); }     // null = nothing captured
final class CameraStillCapture implements StillCapture { CameraStillCapture({Duration timeout}); }
typedef BoxFinder = Future<Rect?> Function(String imagePath);               // box in image pixels
Future<Rect?> mlKitFindBox(String imagePath);
final class ObjectCropper {
  ObjectCropper({required BoxFinder findBox, int maxEdge = 1280, double padding = 0.10,
                 double fallbackFraction = 0.6, double minBoxArea = 0.02, Directory? tempDir});
  Future<Uint8List> crop(Uint8List jpeg);                                   // never throws
}
```

- [ ] **Step 1: Add the dependencies**

```bash
cd app && /home/rahul/some-shit/.tooling/flutter/bin/flutter pub add camera google_mlkit_object_detection
```
Expected: both added; `image` and `path_provider` are already dependencies.

- [ ] **Step 2: Write the failing tests**

Create `store/app/test/features/suggestions/application/object_cropper_test.dart`:

```dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:app/features/suggestions/application/object_cropper.dart';

Uint8List _jpeg(int w, int h) {
  final image = img.Image(width: w, height: h)..clear(img.ColorRgb8(90, 140, 60));
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

({int w, int h}) _size(Uint8List bytes) {
  final d = img.decodeJpg(bytes)!;
  return (w: d.width, h: d.height);
}

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('cropper_test'));
  tearDown(() => temp.deleteSync(recursive: true));

  ObjectCropper cropper(BoxFinder find) =>
      ObjectCropper(findBox: find, tempDir: temp);

  test('crops to the padded box when a box is found', () async {
    final result = await cropper(
      (_) async => const Rect.fromLTWH(100, 100, 200, 100),
    ).crop(_jpeg(800, 600));
    // 200x100 box padded by 10% of each side: 240x120.
    final s = _size(result);
    expect(s.w, closeTo(240, 3));
    expect(s.h, closeTo(120, 3));
  });

  test('padding never leaves the image', () async {
    final result = await cropper(
      (_) async => const Rect.fromLTWH(0, 0, 790, 590),
    ).crop(_jpeg(800, 600));
    final s = _size(result);
    expect(s.w, lessThanOrEqualTo(800));
    expect(s.h, lessThanOrEqualTo(600));
  });

  test('falls back to the centre 60 percent when no box is found', () async {
    final result = await cropper((_) async => null).crop(_jpeg(800, 600));
    final s = _size(result);
    expect(s.w, closeTo(480, 3));
    expect(s.h, closeTo(360, 3));
  });

  test('falls back when the finder throws', () async {
    final result = await cropper(
      (_) async => throw StateError('mlkit failed'),
    ).crop(_jpeg(800, 600));
    expect(_size(result).w, closeTo(480, 3));
  });

  test('falls back when the box is a speck (under 2 percent of the image)', () async {
    final result = await cropper(
      (_) async => const Rect.fromLTWH(10, 10, 20, 20),
    ).crop(_jpeg(800, 600));
    expect(_size(result).w, closeTo(480, 3));
  });

  test('downscales to at most 1280 on the long edge before cropping', () async {
    final result = await cropper((_) async => null).crop(_jpeg(3000, 2000));
    final s = _size(result);
    // centre 60 percent of the 1280x853 image
    expect(s.w, closeTo(768, 4));
    expect(s.w, lessThanOrEqualTo(1280));
  });

  test('undecodable bytes are returned unchanged and nothing throws', () async {
    final junk = Uint8List.fromList([1, 2, 3, 4]);
    expect(await cropper((_) async => null).crop(junk), junk);
  });

  test('the temporary file is removed after the finder runs', () async {
    String? seenPath;
    await cropper((path) async {
      seenPath = path;
      expect(File(path).existsSync(), isTrue);
      return null;
    }).crop(_jpeg(400, 300));
    expect(File(seenPath!).existsSync(), isFalse);
  });
}
```

- [ ] **Step 3: Run to verify failure**

Run: `cd app && /home/rahul/some-shit/.tooling/flutter/bin/flutter test test/features/suggestions/application/object_cropper_test.dart`
Expected: FAIL (`object_cropper.dart` does not exist).

- [ ] **Step 4: Implement the cropper**

Create `store/app/lib/features/suggestions/application/object_cropper.dart`:

```dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

/// Finds the main object in an image file and returns its box in image pixels,
/// or null when there is none.
typedef BoxFinder = Future<Rect?> Function(String imagePath);

/// Straightens a photo, finds the object with [findBox], and crops to it.
///
/// Never throws: when decoding fails the input is returned; when no usable box
/// is found the centre [fallbackFraction] of the image is used.
final class ObjectCropper {
  ObjectCropper({
    required this.findBox,
    this.maxEdge = 1280,
    this.padding = 0.10,
    this.fallbackFraction = 0.6,
    this.minBoxArea = 0.02,
    Directory? tempDir,
  }) : _tempDir = tempDir;

  final BoxFinder findBox;
  final int maxEdge;
  final double padding;
  final double fallbackFraction;
  final double minBoxArea;
  final Directory? _tempDir;

  Future<Uint8List> crop(Uint8List jpeg) async {
    try {
      final decoded = img.decodeImage(jpeg);
      if (decoded == null) return jpeg;
      var image = img.bakeOrientation(decoded);
      final longEdge = math.max(image.width, image.height);
      if (longEdge > maxEdge) {
        image = image.width >= image.height
            ? img.copyResize(image, width: maxEdge)
            : img.copyResize(image, height: maxEdge);
      }
      final upright = Uint8List.fromList(img.encodeJpg(image, quality: 90));

      final box = await _find(upright);
      final area = image.width * image.height;
      final usable =
          box != null && (box.width * box.height) >= minBoxArea * area;
      final rect = usable
          ? _padded(box, image.width, image.height)
          : _centre(image.width, image.height);

      final cropped = img.copyCrop(
        image,
        x: rect.left.round(),
        y: rect.top.round(),
        width: math.max(1, rect.width.round()),
        height: math.max(1, rect.height.round()),
      );
      return Uint8List.fromList(img.encodeJpg(cropped, quality: 88));
    } on Object {
      return jpeg;
    }
  }

  Future<Rect?> _find(Uint8List upright) async {
    File? file;
    try {
      final dir = _tempDir ?? Directory.systemTemp;
      file = File(
        '${dir.path}/suggest_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(upright, flush: true);
      return await findBox(file.path);
    } on Object {
      return null;
    } finally {
      try {
        if (file != null && file.existsSync()) file.deleteSync();
      } on Object {
        // best effort cleanup
      }
    }
  }

  Rect _padded(Rect box, int width, int height) {
    final dx = box.width * padding;
    final dy = box.height * padding;
    final left = math.max(0.0, box.left - dx);
    final top = math.max(0.0, box.top - dy);
    final right = math.min(width.toDouble(), box.right + dx);
    final bottom = math.min(height.toDouble(), box.bottom + dy);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  Rect _centre(int width, int height) {
    final w = width * fallbackFraction;
    final h = height * fallbackFraction;
    return Rect.fromLTWH((width - w) / 2, (height - h) / 2, w, h);
  }
}
```

- [ ] **Step 5: Implement the two device adapters**

Create `store/app/lib/features/suggestions/data/mlkit_box_finder.dart`:

```dart
import 'dart:ui';

import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';

/// ML Kit's most prominent object in an image file, or null. Labels are ignored.
Future<Rect?> mlKitFindBox(String imagePath) async {
  final detector = ObjectDetector(
    options: ObjectDetectorOptions(
      mode: DetectionMode.single,
      classifyObjects: false,
      multipleObjects: false,
    ),
  );
  try {
    final objects = await detector.processImage(InputImage.fromFilePath(imagePath));
    if (objects.isEmpty) return null;
    return objects.first.boundingBox;
  } finally {
    await detector.close();
  }
}
```

Create `store/app/lib/features/suggestions/data/still_capture.dart`:

```dart
import 'dart:typed_data';

import 'package:camera/camera.dart';

abstract interface class StillCapture {
  /// One still photo from the back camera, or null when none could be taken.
  Future<Uint8List?> capture();
}

/// Opens the camera, takes one photo and releases the camera again. The caller
/// must have released the camera first (the billing scanner is paused).
final class CameraStillCapture implements StillCapture {
  CameraStillCapture({this.timeout = const Duration(seconds: 8)});

  final Duration timeout;

  @override
  Future<Uint8List?> capture() async {
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return null;
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await controller.initialize().timeout(timeout);
      final shot = await controller.takePicture().timeout(timeout);
      return await shot.readAsBytes();
    } on Object {
      return null;
    } finally {
      try {
        await controller?.dispose();
      } on Object {
        // releasing is best effort
      }
    }
  }
}
```

- [ ] **Step 6: Run to verify pass, analyze, commit**

Run: `cd app && FLUTTER=/home/rahul/some-shit/.tooling/flutter/bin/flutter; $FLUTTER test test/features/suggestions && $FLUTTER analyze lib/features/suggestions test/features/suggestions`
Expected: PASS, no issues. The two device adapters have no unit test; they are exercised on the phone in Task 6.

```bash
git add store/app/pubspec.yaml store/app/pubspec.lock store/app/lib/features/suggestions store/app/test/features/suggestions
git commit -m "feat(suggestions): still capture and ML Kit object cropper"
```

---

### Task 4: Providers and the suggestion controller

**Files:**
- Create: `store/app/lib/features/suggestions/application/suggestion_providers.dart`, `store/app/lib/features/suggestions/application/suggestion_controller.dart`
- Test: `store/app/test/features/suggestions/application/suggestion_controller_test.dart`

**Interfaces:**
- Consumes: `kBarcodelessSuggestionsEnabled`, `ProductMatchRepository`, `StillCapture`, `ObjectCropper`, `mlKitFindBox`, `apiClientProvider` (from `core/providers/repository_providers.dart`).
- Produces:

```dart
final suggestionsEnabledProvider = Provider<bool>(...);
final stillCaptureProvider = Provider<StillCapture>(...);
final objectCropperProvider = Provider<ObjectCropper>(...);
final productMatchRepositoryProvider = Provider<ProductMatchRepository>(...);

enum SuggestionStatus { idle, working, ready, empty }
final class SuggestionState { SuggestionStatus status; List<ProductSuggestion> suggestions; }
class SuggestionController extends Notifier<SuggestionState> {
  Future<void> suggest({required void Function() pauseScanner, required void Function() resumeScanner});
  void clear();
}
final suggestionControllerProvider = NotifierProvider<SuggestionController, SuggestionState>(...);
```

- [ ] **Step 1: Write the failing tests**

Create `store/app/test/features/suggestions/application/suggestion_controller_test.dart`:

```dart
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/suggestions/application/object_cropper.dart';
import 'package:app/features/suggestions/application/suggestion_controller.dart';
import 'package:app/features/suggestions/application/suggestion_providers.dart';
import 'package:app/features/suggestions/data/product_match_repository.dart';
import 'package:app/features/suggestions/data/still_capture.dart';
import 'package:app/features/suggestions/domain/product_suggestion.dart';

class _Capture implements StillCapture {
  _Capture(this.result, {this.gate});
  final Uint8List? result;
  final Completer<void>? gate;
  int calls = 0;

  @override
  Future<Uint8List?> capture() async {
    calls++;
    if (gate != null) await gate!.future;
    return result;
  }
}

class _Cropper extends ObjectCropper {
  _Cropper({this.throws = false}) : super(findBox: _noBox);
  final bool throws;
  int calls = 0;

  static Future<Rect?> _noBox(String _) async => null;

  @override
  Future<Uint8List> crop(Uint8List jpeg) async {
    calls++;
    if (throws) throw StateError('crop failed');
    return jpeg;
  }
}

class _Repo implements ProductMatchRepository {
  _Repo({this.result = const [], this.error});
  final List<ProductSuggestion> result;
  final Object? error;
  int calls = 0;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    calls++;
    if (error != null) throw error!;
    return result;
  }
}

const _onion = ProductSuggestion(productId: 'p1', name: 'Loose Onion', score: 0.9);

ProviderContainer _container({
  bool enabled = true,
  required StillCapture capture,
  required ObjectCropper cropper,
  required ProductMatchRepository repo,
}) {
  final c = ProviderContainer(
    overrides: [
      suggestionsEnabledProvider.overrideWithValue(enabled),
      stillCaptureProvider.overrideWithValue(capture),
      objectCropperProvider.overrideWithValue(cropper),
      productMatchRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

final _photo = Uint8List.fromList([1, 2, 3]);

void main() {
  test('success: pauses, captures, crops, matches, resumes once, shows chips', () async {
    var paused = 0, resumed = 0;
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: _Repo(result: const [_onion]),
    );
    await c.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () => paused++,
      resumeScanner: () => resumed++,
    );
    final state = c.read(suggestionControllerProvider);
    expect(state.status, SuggestionStatus.ready);
    expect(state.suggestions.single.name, 'Loose Onion');
    expect((paused, resumed), (1, 1));
  });

  test('no photo taken: empty result, scanner still resumed once, no request', () async {
    var resumed = 0;
    final repo = _Repo(result: const [_onion]);
    final c = _container(capture: _Capture(null), cropper: _Cropper(), repo: repo);
    await c.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () {},
      resumeScanner: () => resumed++,
    );
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
    expect(repo.calls, 0);
    expect(resumed, 1);
  });

  test('crop failure is swallowed and the scanner is resumed once', () async {
    var resumed = 0;
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(throws: true),
      repo: _Repo(result: const [_onion]),
    );
    await c.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () {},
      resumeScanner: () => resumed++,
    );
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
    expect(resumed, 1);
  });

  test('a failing or forbidden request shows nothing and resumes once', () async {
    var resumed = 0;
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: _Repo(error: Exception('503 matching_unavailable')),
    );
    await c.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () {},
      resumeScanner: () => resumed++,
    );
    final state = c.read(suggestionControllerProvider);
    expect(state.status, SuggestionStatus.empty);
    expect(state.suggestions, isEmpty);
    expect(resumed, 1);
  });

  test('an empty match list is "empty", not "ready"', () async {
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: _Repo(),
    );
    await c.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () {},
      resumeScanner: () {},
    );
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
  });

  test('a second tap while working is ignored', () async {
    final gate = Completer<void>();
    final capture = _Capture(_photo, gate: gate);
    var paused = 0;
    final c = _container(capture: capture, cropper: _Cropper(), repo: _Repo(result: const [_onion]));
    final controller = c.read(suggestionControllerProvider.notifier);

    final first = controller.suggest(pauseScanner: () => paused++, resumeScanner: () {});
    await Future<void>.delayed(Duration.zero);
    await controller.suggest(pauseScanner: () => paused++, resumeScanner: () {});
    expect(capture.calls, 1);
    expect(paused, 1);

    gate.complete();
    await first;
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.ready);
  });

  test('switched off: nothing is called at all', () async {
    var paused = 0;
    final capture = _Capture(_photo);
    final repo = _Repo(result: const [_onion]);
    final c = _container(enabled: false, capture: capture, cropper: _Cropper(), repo: repo);
    await c.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () => paused++,
      resumeScanner: () {},
    );
    expect(paused, 0);
    expect(capture.calls, 0);
    expect(repo.calls, 0);
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.idle);
  });

  test('clear returns to idle with no chips', () async {
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: _Repo(result: const [_onion]),
    );
    final controller = c.read(suggestionControllerProvider.notifier);
    await controller.suggest(pauseScanner: () {}, resumeScanner: () {});
    controller.clear();
    final state = c.read(suggestionControllerProvider);
    expect(state.status, SuggestionStatus.idle);
    expect(state.suggestions, isEmpty);
  });
}
```

- [ ] **Step 2: Run to verify failure**

Run: `cd app && /home/rahul/some-shit/.tooling/flutter/bin/flutter test test/features/suggestions/application/suggestion_controller_test.dart`
Expected: FAIL (files missing).

- [ ] **Step 3: Implement providers**

Create `store/app/lib/features/suggestions/application/suggestion_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/core/config/feature_flags.dart';
import 'package:app/core/providers/repository_providers.dart';
import 'package:app/features/suggestions/application/object_cropper.dart';
import 'package:app/features/suggestions/data/mlkit_box_finder.dart';
import 'package:app/features/suggestions/data/product_match_repository.dart';
import 'package:app/features/suggestions/data/still_capture.dart';

/// Whether the suggestion flow exists at all. Tests override this.
final suggestionsEnabledProvider = Provider<bool>(
  (ref) => kBarcodelessSuggestionsEnabled,
);

final stillCaptureProvider = Provider<StillCapture>(
  (ref) => CameraStillCapture(),
);

final objectCropperProvider = Provider<ObjectCropper>(
  (ref) => ObjectCropper(findBox: mlKitFindBox),
);

final productMatchRepositoryProvider = Provider<ProductMatchRepository>(
  (ref) => RemoteProductMatchRepository(apiClient: ref.watch(apiClientProvider)),
);
```

- [ ] **Step 4: Implement the controller**

Create `store/app/lib/features/suggestions/application/suggestion_controller.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/features/suggestions/application/suggestion_providers.dart';
import 'package:app/features/suggestions/domain/product_suggestion.dart';

enum SuggestionStatus { idle, working, ready, empty }

final class SuggestionState {
  const SuggestionState({
    this.status = SuggestionStatus.idle,
    this.suggestions = const [],
  });

  final SuggestionStatus status;
  final List<ProductSuggestion> suggestions;
}

class SuggestionController extends Notifier<SuggestionState> {
  @override
  SuggestionState build() => const SuggestionState();

  /// Photographs the item and fills [state] with likely products.
  ///
  /// The caller releases the camera in [pauseScanner] and gets it back in
  /// [resumeScanner]. Every failure becomes "no suggestions"; the scanner is
  /// always resumed exactly once. A call while one is running is ignored.
  Future<void> suggest({
    required void Function() pauseScanner,
    required void Function() resumeScanner,
  }) async {
    if (!ref.read(suggestionsEnabledProvider)) return;
    if (state.status == SuggestionStatus.working) return;

    state = const SuggestionState(status: SuggestionStatus.working);
    pauseScanner();
    try {
      final still = await ref.read(stillCaptureProvider).capture();
      if (still == null) {
        state = const SuggestionState(status: SuggestionStatus.empty);
        return;
      }
      final cropped = await ref.read(objectCropperProvider).crop(still);
      final results = await ref.read(productMatchRepositoryProvider).match(cropped);
      state = results.isEmpty
          ? const SuggestionState(status: SuggestionStatus.empty)
          : SuggestionState(status: SuggestionStatus.ready, suggestions: results);
    } on Object {
      state = const SuggestionState(status: SuggestionStatus.empty);
    } finally {
      resumeScanner();
    }
  }

  void clear() => state = const SuggestionState();
}

final suggestionControllerProvider =
    NotifierProvider<SuggestionController, SuggestionState>(
      SuggestionController.new,
    );
```

- [ ] **Step 5: Run to verify pass, analyze, commit**

Run: `cd app && FLUTTER=/home/rahul/some-shit/.tooling/flutter/bin/flutter; $FLUTTER test test/features/suggestions && $FLUTTER analyze lib/features/suggestions test/features/suggestions`
Expected: PASS, no issues.

```bash
git add store/app/lib/features/suggestions store/app/test/features/suggestions
git commit -m "feat(suggestions): suggestion controller and providers"
```

---

### Task 5: Billing UI, wiring and flag-off equivalence

**Files:**
- Create: `store/app/lib/features/billing/presentation/workspace/suggestion_chips.dart`
- Modify: `store/app/lib/features/billing/application/billing_workspace_state.dart` (enum), `store/app/lib/features/billing/presentation/workspace/billing_action_bar.dart`, `store/app/lib/features/billing/presentation/billing_page.dart`
- Test: `store/app/test/features/billing/presentation/billing_suggestions_test.dart` (create), `store/app/test/features/billing/presentation/billing_page_test.dart` (extend the `pumpBilling` helper only)

**Interfaces:**
- Consumes: `suggestionControllerProvider`, `suggestionsEnabledProvider` (Task 4), `ProductThumbnail` (`features/inventory/presentation/product_thumbnail.dart`: `ProductThumbnail({productId, imageId, fallback})`), `productRepositoryProvider.getById`, `_addProductFromSearch`.
- Produces: keys `suggestBillingItemKey`, `suggestionChipKey(productId)`; `BillingActionBar({..., VoidCallback? onSuggest, bool showSuggest = false})`; `ScannerPauseReason.suggestionCapture`.

- [ ] **Step 1: Extend the test helper**

In `store/app/test/features/billing/presentation/billing_page_test.dart`, change `pumpBilling` to accept extra overrides without changing existing callers: add the named parameter `List<Override> extraOverrides = const []` after `SessionState? sessionState,` and add `...extraOverrides,` as the last entry of the `ProviderScope(overrides: [...])` list. The existing tests are untouched.

- [ ] **Step 2: Write the failing tests**

Create `store/app/test/features/billing/presentation/billing_suggestions_test.dart`. Reuse the file's setup style: read the top of `billing_page_test.dart` (database, `DriftProductRepository`, `DriftBillingRepository`, how a product with selling options is created, `billingTestWidgets`, `pumpBilling`) and mirror it. Required cases, each with a full body:

```dart
// Fakes (define at file level)
class _FakeCapture implements StillCapture {
  _FakeCapture(this.bytes);
  final Uint8List? bytes;
  @override
  Future<Uint8List?> capture() async => bytes;
}

class _PassthroughCropper extends ObjectCropper {
  _PassthroughCropper() : super(findBox: (_) async => null);
  @override
  Future<Uint8List> crop(Uint8List jpeg) async => jpeg;
}

class _FakeMatches implements ProductMatchRepository {
  _FakeMatches(this.suggestions, {this.error});
  final List<ProductSuggestion> suggestions;
  final Object? error;
  @override
  Future<List<ProductSuggestion>> match(Uint8List bytes) async {
    if (error != null) throw error!;
    return suggestions;
  }
}
```

Tests (names are the contract):

1. `'flag off: no Suggest button and no chips, scanning still adds a product'` — pump with `suggestionsEnabledProvider.overrideWithValue(false)`; expect `find.byKey(suggestBillingItemKey)` findsNothing; emit a scan (existing `emitBillingScanKey`) for a known barcode and expect the line is added (copy the assertion from an existing scan test).
2. `'flag on: Suggest shows chips and tapping a chip adds the product to the bill'` — create a barcode-less product "Loose Onion" in `products`; override providers with `_FakeCapture(Uint8List.fromList([1]))`, `_PassthroughCropper`, `_FakeMatches([ProductSuggestion(productId: onion.id, name: 'Loose Onion', score: 0.9)])`; tap `suggestBillingItemKey`; `pumpAndSettle`; expect `find.text('Loose Onion')` inside the chips row; tap `suggestionChipKey(onion.id)`; handle the quantity sheet if the product is measured (use a fixed single-option product so it adds directly); expect the bill shows the product and the chips are gone.
3. `'a failing suggestion request shows no chips and scanning keeps working'` — `_FakeMatches([], error: Exception('503'))`; tap Suggest; expect no chips and no error text; emit a scan and expect it is accepted (scanner resumed).
4. `'a chip for a product that no longer exists does not crash and clears the chips'` — suggestion with an unknown product id; tap the chip; expect no exception, chips gone.
5. `'a barcode scan clears the chips'` — show chips, emit a scan, expect chips gone.
6. `'chips from one bill are not shown on another bill'` — show chips on bill A, create/switch to bill B (existing `createDraftKey`/recent bill bar helpers used in other tests), expect no chips; switch back and expect none either (they are cleared, not hidden).
7. `'Suggest is disabled while the scanner is not ready'` — start a scan that is still in flight (use a repository fake whose `resolveBarcode` awaits a completer, as other tests in the file do) and expect the Suggest button's `onPressed` is null.

- [ ] **Step 3: Run to verify failure**

Run: `cd app && /home/rahul/some-shit/.tooling/flutter/bin/flutter test test/features/billing/presentation/billing_suggestions_test.dart`
Expected: FAIL (`suggestBillingItemKey` undefined).

- [ ] **Step 4: Add the pause reason**

In `store/app/lib/features/billing/application/billing_workspace_state.dart` add `suggestionCapture,` to `enum ScannerPauseReason` (after `sheetOpen`). There are no exhaustive switches over it (verified by grep); if the analyzer reports one, add the minimal case.

- [ ] **Step 5: Create the chips widget**

Create `store/app/lib/features/billing/presentation/workspace/suggestion_chips.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:app/features/inventory/presentation/product_thumbnail.dart';
import 'package:app/features/suggestions/domain/product_suggestion.dart';

ValueKey<String> suggestionChipKey(String productId) =>
    ValueKey('suggestion-chip-$productId');

const suggestionChipsKey = ValueKey('suggestion-chips');

/// A single row of up to five likely products. Tapping one picks it.
class SuggestionChips extends StatelessWidget {
  const SuggestionChips({
    required this.suggestions,
    required this.onPick,
    required this.onDismiss,
    super.key,
  });

  final List<ProductSuggestion> suggestions;
  final ValueChanged<ProductSuggestion> onPick;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: suggestionChipsKey,
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: suggestions.length > 5 ? 5 : suggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final s = suggestions[index];
                  const fallback = Icon(Icons.inventory_2_outlined, size: 20);
                  return ActionChip(
                    key: suggestionChipKey(s.productId),
                    avatar: s.primaryImageId == null
                        ? fallback
                        : ClipOval(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: ProductThumbnail(
                                productId: s.productId,
                                imageId: s.primaryImageId!,
                                fallback: fallback,
                              ),
                            ),
                          ),
                    label: Text(s.name, overflow: TextOverflow.ellipsis),
                    onPressed: () => onPick(s),
                  );
                },
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss suggestions',
            icon: const Icon(Icons.close, size: 20),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 6: Add the Suggest button to the action bar**

In `store/app/lib/features/billing/presentation/workspace/billing_action_bar.dart`:

1. Add `const suggestBillingItemKey = ValueKey('suggest-billing-item');` next to the other keys.
2. Add constructor parameters `this.onSuggest,` and `this.showSuggest = false,` and the fields `final VoidCallback? onSuggest;` and `final bool showSuggest;`.
3. Read the rest of the file (it lays out `search` and `pay` side by side, or stacked when `stacked` is true). Build a `suggest` button next to `search`:

```dart
            final suggest = OutlinedButton.icon(
              key: suggestBillingItemKey,
              onPressed: onSuggest,
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('Suggest'),
            );
```

Include `suggest` in the same group as `search` in both layouts, only when `showSuggest` is true. When `showSuggest` is false the widget tree must be identical to today's. If three buttons do not fit in the side-by-side layout, switch to the stacked layout when `showSuggest` is true. Verify no overflow at the compact test device size.

- [ ] **Step 7: Wire the billing page**

In `store/app/lib/features/billing/presentation/billing_page.dart`:

1. Imports: `suggestion_controller.dart`, `suggestion_providers.dart`, `suggestion_chips.dart`.
2. State: `String? _suggestionBillId;`.
3. In `build`, read `final suggestionsOn = ref.watch(suggestionsEnabledProvider);` and `final suggestions = ref.watch(suggestionControllerProvider);`.
4. Insert the chips row immediately above the `Expanded(child: BillCart(...))`, inside the `if (active != null) ...[` block:

```dart
            if (suggestionsOn &&
                suggestions.status == SuggestionStatus.ready &&
                _suggestionBillId == active.id)
              SuggestionChips(
                suggestions: suggestions.suggestions,
                onPick: (s) => _addSuggested(active, s),
                onDismiss: _clearSuggestions,
              ),
```

5. Pass to `BillingActionBar`:

```dart
                showSuggest: suggestionsOn,
                onSuggest: suggestionsOn &&
                        canUpdate &&
                        state.scannerStatus == ScannerStatus.ready &&
                        !_searching &&
                        !_promptingQuantity &&
                        suggestions.status != SuggestionStatus.working
                    ? () => _suggest(active)
                    : null,
```

6. Add the methods:

```dart
  Future<void> _suggest(Bill bill) async {
    if (!_canUpdate) return;
    final workspace = ref.read(billingWorkspaceControllerProvider.notifier);
    _suggestionBillId = bill.id;
    await ref.read(suggestionControllerProvider.notifier).suggest(
      pauseScanner: () => workspace.pauseScanner(ScannerPauseReason.suggestionCapture),
      resumeScanner: () => workspace.resumeScanner(ScannerPauseReason.suggestionCapture),
    );
  }

  void _clearSuggestions() {
    _suggestionBillId = null;
    ref.read(suggestionControllerProvider.notifier).clear();
  }

  Future<void> _addSuggested(Bill bill, ProductSuggestion suggestion) async {
    if (!_canUpdate) return;
    final product = await ref
        .read(productRepositoryProvider)
        .getById(suggestion.productId);
    _clearSuggestions();
    if (product == null || !product.isActive || !mounted) return;
    await _addProductFromSearch(bill, product);
  }
```

7. At the top of `_handleScan` add `_clearSuggestions();` so a scanned barcode clears chips. Add a `ref.listen` (or a check at the start of `build`) so that when `active?.id != _suggestionBillId` and chips exist they are cleared on the next frame: simplest is in `_suggest`/chips condition above (chips only render for `_suggestionBillId == active.id`), plus call `_clearSuggestions()` from the existing bill-switch handler (`activateBill` call sites: `onSelectBill`, `_startBill`).

- [ ] **Step 8: Run to verify pass**

Run: `cd app && FLUTTER=/home/rahul/some-shit/.tooling/flutter/bin/flutter; $FLUTTER test test/features/billing test/features/suggestions`
Expected: all PASS, including every existing billing test unchanged (they run with the flag on). If an existing test fails because of the extra button or layout, fix the production layout, not the test; with the flag off the tree must be identical.

- [ ] **Step 9: Whole app suite, analyze, commit**

Run: `cd app && $FLUTTER test && $FLUTTER analyze lib test`
Expected: PASS, no issues.

```bash
git add store/app/lib/features/billing store/app/lib/features/suggestions store/app/test/features/billing
git commit -m "feat(billing): Suggest button and chips behind a feature switch"
```

---

### Task 6: On-device check, switch-off check, and records

**Files:**
- Modify: `docs/inventory/specs/2026-10-15-barcodeless-suggestions-in-billing-design.md` (status and measured values)

- [ ] **Step 1: Run the backend for the check**

From `backend/` with your `.env` (Firebase settings as used for the earlier device test) and the model:

```bash
unset PYTHONPATH
EMBEDDING_MODEL_PATH=$PWD/models/dinov2-small.onnx .venv/bin/uvicorn src.main:app --host 0.0.0.0 --port 8001
adb reverse tcp:8001 tcp:8001
```

- [ ] **Step 2: Run the app in debug mode on the phone (flag on)**

```bash
cd app && /home/rahul/some-shit/.tooling/flutter/bin/flutter run -d R9ZY30C5Z5P --dart-define=API_BASE_URL=http://127.0.0.1:8001
```

Check, and write down the result of each:
1. Barcode scanning of a packaged item adds it exactly as before.
2. Tap **Suggest** with a barcode-less item that has a stored photo: chips appear; tapping one adds it.
3. Tap **Suggest** with nothing useful in view: no chips, no error, and scanning still works.
4. Time from tapping Suggest to chips appearing, and time until barcode scanning works again after Suggest (the camera handover), each over 5 tries. If the scanner ever fails to resume, stop and report it.

- [ ] **Step 3: Run with the switch off**

```bash
flutter run -d R9ZY30C5Z5P --dart-define=API_BASE_URL=http://127.0.0.1:8001 --dart-define=SUGGESTIONS_ENABLED=false
```

Expected: no Suggest button anywhere, and billing behaves exactly as before.

- [ ] **Step 4: Record the measurements**

Update the spec's status line to "Implemented" and add the measured handover time, time to chips, and the on/off check results under the "Spike result" section, then commit.

```bash
git add docs/inventory/specs/2026-10-15-barcodeless-suggestions-in-billing-design.md
git commit -m "docs(inventory): record on-device results for barcode-less suggestions"
```

---

## Self-Review

**Spec coverage**
- Suggest button, still capture, ML Kit crop with crosshair fallback, endpoint call, chips → Tasks 3, 4, 5.
- Chip tap reuses the search-add path → Task 5 (`_addSuggested` → `_addProductFromSearch`).
- Backend response change (`name`, `primary_image_id`) → Task 1.
- Failure shows nothing, scanner always resumed → Task 4 tests, Task 5 test 3.
- Feature switch with default on and `--dart-define` override; off equals today → Task 2 flag, Task 4 test, Task 5 tests 1 and Step 8, Task 6 Step 3.
- Barcode flow untouched → no task modifies `BarcodeScannerView`, `ScanGate`, `acceptDetection`.
- Open questions (handover cost) → Task 6 Step 2.4 measures it; the `image_picker` fallback is documented in the spec only if the handover proves unreliable.

**Placeholder scan:** Task 5 Step 2 gives the contract and the fakes in full and asks the implementer to mirror existing test setup for product and bill creation, because those helpers are private to `billing_page_test.dart` and were not read in full. The per-test assertions are specified.

**Type consistency:** `ProductSuggestion`, `ProductMatchRepository.match(Uint8List)`, `StillCapture.capture()`, `ObjectCropper.crop(Uint8List)`, `BoxFinder`, `SuggestionController.suggest(pauseScanner, resumeScanner)`, `suggestionsEnabledProvider`, `ScannerPauseReason.suggestionCapture` are used identically across Tasks 2 to 5.

**Open points for the reviewer**
1. The action bar's exact layout code was only partly read; Task 5 Step 6 states the rule (no change when the flag is off, stacked layout when three buttons do not fit).
2. `DetectionMode.single` and `InputImage.fromFilePath` come from `google_mlkit_object_detection` 0.17.x; the implementer must confirm the names against the installed version.
3. The centre-60% fallback is an assumption about where the item sits; Task 6 observes how often it is used.
