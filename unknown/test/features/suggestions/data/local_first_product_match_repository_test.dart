import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/suggestions/data/local_first_product_match_repository.dart';
import 'package:unknown/features/suggestions/data/local_product_matcher.dart';
import 'package:unknown/features/suggestions/data/product_match_repository.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';

const _local = ProductSuggestion(productId: 'l', name: 'Local', score: 0.9);
const _remote = ProductSuggestion(productId: 'r', name: 'Remote', score: 0.8);

class _FakeRemote implements ProductMatchRepository {
  _FakeRemote({this.error});
  final Object? error;
  int calls = 0;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    calls++;
    if (error != null) throw error!;
    return [_remote];
  }
}

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  test('returns local matches and never calls remote', () async {
    final remote = _FakeRemote();
    final repo = LocalFirstProductMatchRepository(
      local: (_) async => [_local],
      remote: remote,
    );
    expect(await repo.match(bytes), [_local]);
    expect(remote.calls, 0);
  });

  test('empty local result is returned and remote is not called', () async {
    final remote = _FakeRemote();
    final repo = LocalFirstProductMatchRepository(
      local: (_) async => const [],
      remote: remote,
    );
    expect(await repo.match(bytes), isEmpty);
    expect(remote.calls, 0);
  });

  test(
    'calls remote exactly once when local throws LocalMatchUnavailable',
    () async {
      final remote = _FakeRemote();
      final repo = LocalFirstProductMatchRepository(
        local: (_) async => throw const LocalMatchUnavailable('no cache'),
        remote: remote,
      );
      expect(await repo.match(bytes), [_remote]);
      expect(remote.calls, 1);
    },
  );

  test('calls remote once when local throws an unexpected error', () async {
    for (final error in <Object>[
      StateError('x'),
      const FormatException('y'),
      RangeError('z'),
    ]) {
      final remote = _FakeRemote();
      final repo = LocalFirstProductMatchRepository(
        local: (_) async => throw error,
        remote: remote,
      );
      expect(await repo.match(bytes), [_remote]);
      expect(remote.calls, 1);
    }
  });

  test(
    'propagates a remote failure so the controller shows no suggestions',
    () async {
      final remote = _FakeRemote(error: StateError('offline'));
      final repo = LocalFirstProductMatchRepository(
        local: (_) async => throw const LocalMatchUnavailable('no cache'),
        remote: remote,
      );
      await expectLater(repo.match(bytes), throwsStateError);
      expect(remote.calls, 1);
    },
  );

  test(
    'local timeout falls back to remote once with no uncaught error',
    () async {
      final uncaught = <Object>[];
      final remote = _FakeRemote();
      List<ProductSuggestion>? result;
      await runZonedGuarded(() async {
        final slow = Completer<List<ProductSuggestion>>();
        final repo = LocalFirstProductMatchRepository(
          local: (_) => slow.future,
          remote: remote,
          localTimeout: const Duration(milliseconds: 20),
        );
        result = await repo.match(bytes);
        // The abandoned attempt now fails late.
        slow.completeError(StateError('late'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }, (e, _) => uncaught.add(e));
      expect(result, [_remote]);
      expect(remote.calls, 1);
      expect(uncaught, isEmpty);
    },
  );
}
