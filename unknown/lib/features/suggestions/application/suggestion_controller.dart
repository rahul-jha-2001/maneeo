import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/features/suggestions/application/suggestion_providers.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';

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
  /// Bumped by [clear]; a result that finishes after a clear is dropped.
  int _epoch = 0;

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
    if (!_canStart()) return;
    pauseScanner();
    try {
      await _run(() => ref.read(stillCaptureProvider).capture());
    } finally {
      resumeScanner();
    }
  }

  /// Suggests from a frame taken off the live camera stream by [grab]. The
  /// camera stays with the scanner. When given, [pauseScanner] runs only if a
  /// run actually starts (to stop frame analysis competing for CPU) and
  /// [resumeScanner] runs exactly once when it ends, even on failure.
  Future<void> suggestFrom(
    Future<Uint8List?> Function() grab, {
    void Function()? pauseScanner,
    void Function()? resumeScanner,
  }) async {
    if (!_canStart()) return;
    pauseScanner?.call();
    try {
      await _run(grab);
    } finally {
      resumeScanner?.call();
    }
  }

  bool _canStart() =>
      ref.read(suggestionsEnabledProvider) &&
      state.status != SuggestionStatus.working;

  Future<void> _run(Future<Uint8List?> Function() grab) async {
    final epoch = _epoch;
    state = const SuggestionState(status: SuggestionStatus.working);
    SuggestionState result;
    try {
      final found = await _findSuggestions(grab)
          .timeout(ref.read(suggestionTimeoutProvider));
      result = found.isEmpty
          ? const SuggestionState(status: SuggestionStatus.empty)
          : SuggestionState(status: SuggestionStatus.ready, suggestions: found);
    } on Object catch (error) {
      debugPrint('SCAN suggestion failed: $error');
      result = const SuggestionState(status: SuggestionStatus.empty);
    }
    debugPrint(
      'SCAN suggestion result: ${result.status.name} '
      '${result.suggestions.length}',
    );
    if (epoch == _epoch) state = result;
  }

  Future<List<ProductSuggestion>> _findSuggestions(
    Future<Uint8List?> Function() grab,
  ) async {
    final clock = Stopwatch()..start();
    final still = await grab();
    final captureMs = clock.elapsedMilliseconds;
    if (still == null) return const [];
    final cropped = await ref.read(objectCropperProvider).crop(still);
    final cropMs = clock.elapsedMilliseconds - captureMs;
    final found = await ref.read(productMatchRepositoryProvider).match(cropped);
    debugPrint(
      'SCAN timing capture=${captureMs}ms crop=${cropMs}ms '
      'match=${clock.elapsedMilliseconds - captureMs - cropMs}ms '
      'total=${clock.elapsedMilliseconds}ms '
      'still=${still.length}B cropped=${cropped.length}B',
    );
    return found;
  }

  void clear() {
    _epoch++;
    state = const SuggestionState();
  }
}

final suggestionControllerProvider =
    NotifierProvider<SuggestionController, SuggestionState>(
      SuggestionController.new,
    );
