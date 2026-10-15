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
      final results = await _findSuggestions().timeout(
        ref.read(suggestionTimeoutProvider),
      );
      state = results.isEmpty
          ? const SuggestionState(status: SuggestionStatus.empty)
          : SuggestionState(
              status: SuggestionStatus.ready,
              suggestions: results,
            );
    } on Object {
      state = const SuggestionState(status: SuggestionStatus.empty);
    } finally {
      resumeScanner();
    }
  }

  Future<List<ProductSuggestion>> _findSuggestions() async {
    final still = await ref.read(stillCaptureProvider).capture();
    if (still == null) return const [];
    final cropped = await ref.read(objectCropperProvider).crop(still);
    return ref.read(productMatchRepositoryProvider).match(cropped);
  }

  void clear() => state = const SuggestionState();
}

final suggestionControllerProvider =
    NotifierProvider<SuggestionController, SuggestionState>(
      SuggestionController.new,
    );
