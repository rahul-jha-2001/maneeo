import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:unknown/features/suggestions/data/product_match_repository.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';

/// The on-device matcher, as a function so tests can fake it
/// (`LocalProductMatcher.match` fits).
typedef LocalMatch = Future<List<ProductSuggestion>> Function(Uint8List jpeg);

/// Matches on the device first and falls back to [remote] exactly once when
/// the local side cannot run (it threw anything, or exceeded [localTimeout]).
/// A local result, even an empty one, is final. A remote failure propagates.
final class LocalFirstProductMatchRepository implements ProductMatchRepository {
  LocalFirstProductMatchRepository({
    required this.local,
    required this.remote,
    this.localTimeout = const Duration(seconds: 6),
  });

  final LocalMatch local;
  final ProductMatchRepository remote;
  final Duration localTimeout;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    final clock = Stopwatch()..start();
    try {
      final attempt = local(jpegBytes);
      // If the timeout abandons the attempt, a late failure must not surface
      // as an uncaught error.
      unawaited(attempt.then<void>((_) {}, onError: (Object _) {}));
      final found = await attempt.timeout(localTimeout);
      debugPrint(
        'SCAN match path=local matches=${found.length} '
        '${clock.elapsedMilliseconds}ms',
      );
      return found;
    } catch (error) {
      final localMs = clock.elapsedMilliseconds;
      final remoteClock = Stopwatch()..start();
      debugPrint(
        'SCAN match path=local-failed after ${localMs}ms '
        '(${error.runtimeType}: $error), falling back to backend',
      );
      try {
        final found = await remote.match(jpegBytes);
        debugPrint(
          'SCAN match path=remote matches=${found.length} '
          '${remoteClock.elapsedMilliseconds}ms',
        );
        return found;
      } catch (remoteError) {
        debugPrint(
          'SCAN match path=remote-failed after '
          '${remoteClock.elapsedMilliseconds}ms ($remoteError)',
        );
        rethrow;
      }
    }
  }
}
