import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/config/feature_flags.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/suggestions/application/object_cropper.dart';
import 'package:unknown/features/suggestions/data/mlkit_box_finder.dart';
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

final productMatchRepositoryProvider = Provider<ProductMatchRepository>(
  (ref) =>
      RemoteProductMatchRepository(apiClient: ref.watch(apiClientProvider)),
);

/// Upper bound for one whole suggestion (capture, crop and request). A camera or
/// plugin that never answers must not leave the scanner paused.
final suggestionTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 25),
);
