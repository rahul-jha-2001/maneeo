import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/config/feature_flags.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/suggestions/application/object_cropper.dart';
import 'package:unknown/features/suggestions/data/image_embedder.dart';
import 'package:unknown/features/suggestions/data/local_first_product_match_repository.dart';
import 'package:unknown/features/suggestions/data/local_product_matcher.dart';
import 'package:unknown/features/suggestions/data/mlkit_box_finder.dart';
import 'package:unknown/features/suggestions/data/onnx_image_embedder.dart';
import 'package:unknown/features/suggestions/data/product_match_repository.dart';
import 'package:unknown/features/suggestions/data/still_capture.dart';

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

/// One embedder for the app lifetime: the ONNX session is created lazily and
/// reused, so the model is not reloaded per tap.
final imageEmbedderProvider = Provider<ImageEmbedder>(
  (ref) => OnnxImageEmbedder(),
);

final localProductMatcherProvider = Provider<LocalProductMatcher>(
  (ref) => LocalProductMatcher(
    database: ref.watch(appDatabaseProvider),
    embedder: ref.watch(imageEmbedderProvider),
    selectedStoreId: () => ref.read(selectedStoreIdProvider),
  ),
);

final productMatchRepositoryProvider = Provider<ProductMatchRepository>(
  (ref) => LocalFirstProductMatchRepository(
    local: ref.watch(localProductMatcherProvider).match,
    remote: RemoteProductMatchRepository(
      apiClient: ref.watch(apiClientProvider),
    ),
  ),
);

/// Upper bound for one whole suggestion (capture, crop and request). A camera or
/// plugin that never answers must not leave the scanner paused.
final suggestionTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 25),
);
