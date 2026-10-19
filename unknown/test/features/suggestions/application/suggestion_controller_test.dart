import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/suggestions/application/object_cropper.dart';
import 'package:unknown/features/suggestions/application/suggestion_controller.dart';
import 'package:unknown/features/suggestions/application/suggestion_providers.dart';
import 'package:unknown/features/suggestions/data/product_match_repository.dart';
import 'package:unknown/features/suggestions/data/still_capture.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';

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

const _onion = ProductSuggestion(
  productId: 'p1',
  name: 'Loose Onion',
  score: 0.9,
);

ProviderContainer _container({
  bool enabled = true,
  required StillCapture capture,
  required ObjectCropper cropper,
  required ProductMatchRepository repo,
  Duration? timeout,
}) {
  final c = ProviderContainer(
    overrides: [
      if (timeout != null) suggestionTimeoutProvider.overrideWithValue(timeout),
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
  test(
    'success: pauses, captures, crops, matches, resumes once, shows chips',
    () async {
      var paused = 0, resumed = 0;
      final c = _container(
        capture: _Capture(_photo),
        cropper: _Cropper(),
        repo: _Repo(result: const [_onion]),
      );
      await c
          .read(suggestionControllerProvider.notifier)
          .suggest(
            pauseScanner: () => paused++,
            resumeScanner: () => resumed++,
          );
      final state = c.read(suggestionControllerProvider);
      expect(state.status, SuggestionStatus.ready);
      expect(state.suggestions.single.name, 'Loose Onion');
      expect((paused, resumed), (1, 1));
    },
  );

  test(
    'no photo taken: empty result, scanner resumed once, no request',
    () async {
      var resumed = 0;
      final repo = _Repo(result: const [_onion]);
      final c = _container(
        capture: _Capture(null),
        cropper: _Cropper(),
        repo: repo,
      );
      await c
          .read(suggestionControllerProvider.notifier)
          .suggest(pauseScanner: () {}, resumeScanner: () => resumed++);
      expect(
        c.read(suggestionControllerProvider).status,
        SuggestionStatus.empty,
      );
      expect(repo.calls, 0);
      expect(resumed, 1);
    },
  );

  test('crop failure is swallowed and the scanner is resumed once', () async {
    var resumed = 0;
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(throws: true),
      repo: _Repo(result: const [_onion]),
    );
    await c
        .read(suggestionControllerProvider.notifier)
        .suggest(pauseScanner: () {}, resumeScanner: () => resumed++);
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
    expect(resumed, 1);
  });

  test(
    'a failing or forbidden request shows nothing and resumes once',
    () async {
      var resumed = 0;
      final c = _container(
        capture: _Capture(_photo),
        cropper: _Cropper(),
        repo: _Repo(error: Exception('503 matching_unavailable')),
      );
      await c
          .read(suggestionControllerProvider.notifier)
          .suggest(pauseScanner: () {}, resumeScanner: () => resumed++);
      final state = c.read(suggestionControllerProvider);
      expect(state.status, SuggestionStatus.empty);
      expect(state.suggestions, isEmpty);
      expect(resumed, 1);
    },
  );

  test('an empty match list is "empty", not "ready"', () async {
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: _Repo(),
    );
    await c
        .read(suggestionControllerProvider.notifier)
        .suggest(pauseScanner: () {}, resumeScanner: () {});
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
  });

  test('a second tap while working is ignored', () async {
    final gate = Completer<void>();
    final capture = _Capture(_photo, gate: gate);
    var paused = 0;
    final c = _container(
      capture: capture,
      cropper: _Cropper(),
      repo: _Repo(result: const [_onion]),
    );
    final controller = c.read(suggestionControllerProvider.notifier);

    final first = controller.suggest(
      pauseScanner: () => paused++,
      resumeScanner: () {},
    );
    await Future<void>.delayed(Duration.zero);
    await controller.suggest(
      pauseScanner: () => paused++,
      resumeScanner: () {},
    );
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
    final c = _container(
      enabled: false,
      capture: capture,
      cropper: _Cropper(),
      repo: repo,
    );
    await c
        .read(suggestionControllerProvider.notifier)
        .suggest(pauseScanner: () => paused++, resumeScanner: () {});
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

  test(
    'a capture that never completes is cut off and the scanner is resumed once',
    () async {
      var paused = 0, resumed = 0;
      final c = _container(
        capture: _Capture(_photo, gate: Completer<void>()), // never completes
        cropper: _Cropper(),
        repo: _Repo(result: const [_onion]),
        timeout: const Duration(milliseconds: 100),
      );
      await c
          .read(suggestionControllerProvider.notifier)
          .suggest(pauseScanner: () => paused++, resumeScanner: () => resumed++)
          .timeout(const Duration(seconds: 3));

      final state = c.read(suggestionControllerProvider);
      expect(state.status, SuggestionStatus.empty);
      expect((paused, resumed), (1, 1));
    },
  );

  test('after a timeout a new suggestion can start', () async {
    final c = _container(
      capture: _Capture(_photo, gate: Completer<void>()),
      cropper: _Cropper(),
      repo: _Repo(result: const [_onion]),
      timeout: const Duration(milliseconds: 50),
    );
    final controller = c.read(suggestionControllerProvider.notifier);
    await controller
        .suggest(pauseScanner: () {}, resumeScanner: () {})
        .timeout(const Duration(seconds: 3));
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
    // status is not stuck on "working", so the next tap is accepted
    var paused = 0;
    final second = controller
        .suggest(pauseScanner: () => paused++, resumeScanner: () {})
        .timeout(const Duration(seconds: 3));
    await second;
    expect(paused, 1);
  });

  test(
    'suggestFrom uses the grabbed frame and never pauses anything',
    () async {
      final capture = _Capture(_photo);
      final c = _container(
        capture: capture,
        cropper: _Cropper(),
        repo: _Repo(result: const [_onion]),
      );
      await c
          .read(suggestionControllerProvider.notifier)
          .suggestFrom(() async => _photo);
      final state = c.read(suggestionControllerProvider);
      expect(state.status, SuggestionStatus.ready);
      expect(capture.calls, 0); // the still-capture plugin is not used
    },
  );

  test('suggestFrom with no frame is empty and sends no request', () async {
    final repo = _Repo(result: const [_onion]);
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: repo,
    );
    await c
        .read(suggestionControllerProvider.notifier)
        .suggestFrom(() async => null);
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.empty);
    expect(repo.calls, 0);
  });

  test('a result that arrives after clear is dropped', () async {
    final gate = Completer<Uint8List?>();
    final c = _container(
      capture: _Capture(_photo),
      cropper: _Cropper(),
      repo: _Repo(result: const [_onion]),
    );
    final controller = c.read(suggestionControllerProvider.notifier);
    final run = controller.suggestFrom(() => gate.future);
    await Future<void>.delayed(Duration.zero);
    controller.clear();
    gate.complete(_photo);
    await run;
    expect(c.read(suggestionControllerProvider).status, SuggestionStatus.idle);
  });

  group('suggestFrom pause hooks', () {
    ProviderContainer build({Duration? timeout, Completer<Uint8List?>? gate}) =>
        _container(
          capture: _Capture(_photo),
          cropper: _Cropper(),
          repo: _Repo(result: const [_onion]),
          timeout: timeout,
        );

    test('pauses once before the run and resumes once after', () async {
      final c = build();
      final log = <String>[];
      await c
          .read(suggestionControllerProvider.notifier)
          .suggestFrom(
            () async {
              log.add('grab');
              return _photo;
            },
            pauseScanner: () => log.add('pause'),
            resumeScanner: () => log.add('resume'),
          );
      expect(log, ['pause', 'grab', 'resume']);
    });

    test('resumes when the grab throws', () async {
      final c = build();
      var resumed = 0;
      await c
          .read(suggestionControllerProvider.notifier)
          .suggestFrom(
            () async => throw StateError('boom'),
            pauseScanner: () {},
            resumeScanner: () => resumed++,
          );
      expect(resumed, 1);
      expect(
        c.read(suggestionControllerProvider).status,
        SuggestionStatus.empty,
      );
    });

    test('resumes when the run times out', () async {
      final c = build(timeout: const Duration(milliseconds: 50));
      var resumed = 0;
      await c
          .read(suggestionControllerProvider.notifier)
          .suggestFrom(
            () => Completer<Uint8List?>().future,
            pauseScanner: () {},
            resumeScanner: () => resumed++,
          )
          .timeout(const Duration(seconds: 3));
      expect(resumed, 1);
    });

    test('a call while one is running neither pauses nor resumes', () async {
      final c = build();
      final controller = c.read(suggestionControllerProvider.notifier);
      final gate = Completer<Uint8List?>();
      var paused = 0;
      var resumed = 0;
      final first = controller.suggestFrom(
        () => gate.future,
        pauseScanner: () => paused++,
        resumeScanner: () => resumed++,
      );
      await Future<void>.delayed(Duration.zero);
      await controller.suggestFrom(
        () async => _photo,
        pauseScanner: () => paused++,
        resumeScanner: () => resumed++,
      );
      expect((paused, resumed), (1, 0));
      gate.complete(_photo);
      await first;
      expect((paused, resumed), (1, 1));
    });

    test('disabled suggestions never pause', () async {
      final c = _container(
        enabled: false,
        capture: _Capture(_photo),
        cropper: _Cropper(),
        repo: _Repo(),
      );
      var paused = 0;
      await c
          .read(suggestionControllerProvider.notifier)
          .suggestFrom(
            () async => _photo,
            pauseScanner: () => paused++,
            resumeScanner: () => paused++,
          );
      expect(paused, 0);
    });
  });
}
