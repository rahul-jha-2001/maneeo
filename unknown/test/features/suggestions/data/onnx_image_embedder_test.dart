import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/suggestions/application/embedding_preprocess.dart';
import 'package:unknown/features/suggestions/data/image_embedder.dart';
import 'package:unknown/features/suggestions/data/onnx_image_embedder.dart';

const _fixtures = 'test/fixtures/embedding';
const _modelFile = 'assets/models/dinov2-small.onnx';

Uint8List _parityJpeg() => File('$_fixtures/parity.jpg').readAsBytesSync();

List<double>? _backendVector() {
  final file = File('$_fixtures/parity_expected.json');
  if (!file.existsSync()) return null;
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final vector = json['vector'] as List<dynamic>?;
  return vector?.map((v) => (v as num).toDouble()).toList();
}

/// Why the real model cannot run in this environment, or null when it can.
/// `flutter test` runs on the host VM, where the plugin's native ONNX Runtime
/// is not registered, so these tests only run on a device/integration target.
Future<String?> _realModelSkipReason() async {
  if (!File(_modelFile).existsSync()) {
    return '$_modelFile absent (run scripts/fetch_local_model.sh)';
  }
  if (_backendVector() == null) {
    return 'parity_expected.json has no backend "vector"';
  }
  try {
    await OnnxRuntime().getPlatformVersion();
  } on MissingPluginException {
    return 'native ONNX Runtime is not available on the flutter test host';
  }
  return null;
}

double _norm(List<double> v) =>
    math.sqrt(v.fold<double>(0, (sum, x) => sum + x * x));

double _cosine(List<double> a, List<double> b) {
  var dot = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
  }
  return dot / (_norm(a) * _norm(b));
}

/// Scripted stand-in for the native session.
class _FakeSession implements EmbeddingSession {
  _FakeSession(this.output, this.shape);
  final Float32List output;
  final List<int> shape;
  int runs = 0;
  Float32List? lastInput;

  @override
  Future<EmbeddingOutput> run(Float32List pixels) async {
    runs++;
    lastInput = pixels;
    return (data: output, shape: shape, isTokenSequence: shape.length == 3);
  }
}

Float32List _tokens(int tokens, int dim, double Function(int t, int d) f) {
  final out = Float32List(tokens * dim);
  for (var t = 0; t < tokens; t++) {
    for (var d = 0; d < dim; d++) {
      out[t * dim + d] = f(t, d);
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'embed throws ModelUnavailableException when the asset is missing',
    () async {
      final embedder = OnnxImageEmbedder(
        assetPath: 'assets/models/not-bundled.onnx',
      );
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<ModelUnavailableException>()),
      );
    },
  );

  test('embed returns 384 unit-norm values', () async {
    final skip = await _realModelSkipReason();
    if (skip != null) return markTestSkipped(skip);
    final vector = await OnnxImageEmbedder().embed(_parityJpeg());
    expect(vector.length, kEmbeddingDim);
    expect(_norm(vector), closeTo(1.0, 1e-4));
  });

  test('embed matches backend vector', () async {
    final skip = await _realModelSkipReason();
    if (skip != null) return markTestSkipped(skip);
    final vector = await OnnxImageEmbedder().embed(_parityJpeg());
    final cosine = _cosine(vector, _backendVector()!);
    // ignore: avoid_print
    print('on-device vs backend cosine for parity.jpg: $cosine');
    expect(cosine, greaterThanOrEqualTo(0.98));
  });

  group('output handling (scripted session)', () {
    test('modelId is the backend model id', () {
      expect(OnnxImageEmbedder().modelId, kEmbeddingModelId);
    });

    test('takes the first token, L2-normalised, from a token sequence', () async {
      // Token 0 is (3, 4, 0, ...) so the normalised CLS is (0.6, 0.8, 0, ...).
      final session = _FakeSession(
        _tokens(
          257,
          384,
          (t, d) => t == 0
              ? (d == 0
                    ? 3
                    : d == 1
                    ? 4
                    : 0)
              : 9,
        ),
        [1, 257, 384],
      );
      final embedder = OnnxImageEmbedder(openSession: (_) async => session);
      final vector = await embedder.embed(_parityJpeg());
      expect(vector.length, 384);
      expect(vector[0], closeTo(0.6, 1e-6));
      expect(vector[1], closeTo(0.8, 1e-6));
      expect(vector.skip(2).every((v) => v == 0), isTrue);
      expect(session.lastInput!.length, 3 * 224 * 224);
    });

    test('uses a pooled [1, 384] output as is', () async {
      final session = _FakeSession(Float32List(384)..fillRange(0, 384, 2), [
        1,
        384,
      ]);
      final embedder = OnnxImageEmbedder(openSession: (_) async => session);
      final vector = await embedder.embed(_parityJpeg());
      expect(_norm(vector), closeTo(1.0, 1e-6));
      expect(vector[0], closeTo(1 / math.sqrt(384), 1e-6));
    });

    test('rejects a vector of the wrong dimension', () async {
      final embedder = OnnxImageEmbedder(
        openSession: (_) async =>
            _FakeSession(_tokens(257, 768, (_, _) => 1), [1, 257, 768]),
      );
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<EmbeddingFailedException>()),
      );
    });

    test('rejects a zero-norm vector', () async {
      final embedder = OnnxImageEmbedder(
        openSession: (_) async =>
            _FakeSession(Float32List(257 * 384), [1, 257, 384]),
      );
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<EmbeddingFailedException>()),
      );
    });

    test('rejects non-finite values', () async {
      final embedder = OnnxImageEmbedder(
        openSession: (_) async => _FakeSession(
          Float32List(384)..fillRange(0, 384, double.nan),
          [1, 384],
        ),
      );
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<EmbeddingFailedException>()),
      );
    });

    test('wraps a failing inference as EmbeddingFailedException', () async {
      final embedder = OnnxImageEmbedder(
        openSession: (_) async => _ThrowingSession(),
      );
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<EmbeddingFailedException>()),
      );
    });

    test('lets an undecodable image fail with FormatException', () async {
      final session = _FakeSession(Float32List(384)..[0] = 1, [1, 384]);
      final embedder = OnnxImageEmbedder(openSession: (_) async => session);
      await expectLater(
        embedder.embed(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<FormatException>()),
      );
      expect(session.runs, 0);
    });

    test('a decode failure while the first session load is still pending '
        'reaches the caller without an uncaught zone error', () async {
      final session = _FakeSession(Float32List(384)..[0] = 1, [1, 384]);
      final embedder = OnnxImageEmbedder(
        openSession: (_) async {
          // Cold load: still pending long after the decode has failed.
          await Future<void>.delayed(const Duration(milliseconds: 500));
          return session;
        },
      );
      final zoneErrors = <Object>[];
      final outcome = Completer<Object?>();
      runZonedGuarded(() {
        embedder
            .embed(Uint8List.fromList([1, 2, 3, 4]))
            .then<void>(
              (_) => outcome.complete(null),
              onError: (Object e) => outcome.complete(e),
            );
      }, (error, _) => zoneErrors.add(error));
      expect(await outcome.future, isA<FormatException>());
      expect(zoneErrors, isEmpty);
      expect(session.runs, 0);
    });

    test(
      'opens the session once for concurrent first calls and reuses it',
      () async {
        var opens = 0;
        final gate = Completer<void>();
        final session = _FakeSession(Float32List(384)..[0] = 1, [1, 384]);
        final embedder = OnnxImageEmbedder(
          openSession: (_) async {
            opens++;
            await gate.future;
            return session;
          },
        );
        final first = embedder.embed(_parityJpeg());
        final second = embedder.embed(_parityJpeg());
        gate.complete();
        await Future.wait([first, second]);
        await embedder.embed(_parityJpeg());
        expect(opens, 1);
        expect(session.runs, 3);
      },
    );

    test('a failed load is remembered: later calls fail fast without '
        'reopening', () async {
      var opens = 0;
      final embedder = OnnxImageEmbedder(
        openSession: (_) async {
          opens++;
          throw const ModelUnavailableException('no session');
        },
      );
      for (var i = 0; i < 2; i++) {
        await expectLater(
          embedder.embed(_parityJpeg()),
          throwsA(isA<ModelUnavailableException>()),
        );
      }
      expect(opens, 1);
    });

    test(
      'an unexpected opener error surfaces as ModelUnavailableException',
      () async {
        final embedder = OnnxImageEmbedder(
          openSession: (_) async => throw StateError('native init failed'),
        );
        await expectLater(
          embedder.embed(_parityJpeg()),
          throwsA(isA<ModelUnavailableException>()),
        );
      },
    );
  });

  group('warmUp', () {
    EmbeddingSession okSession() => _FakeSession(
      _tokens(257, 384, (t, d) => d == 0 ? 3 : 4),
      [1, 257, 384],
    );

    test(
      'warmUp loads the session once and primes it with one dummy run',
      () async {
        final session = okSession() as _FakeSession;
        var opens = 0;
        final embedder = OnnxImageEmbedder(
          openSession: (_) async {
            opens++;
            return session;
          },
        );
        await embedder.warmUp();
        await embedder.warmUp();
        expect(opens, 1);
        expect(session.runs, 1);
        expect(session.lastInput!.length, 3 * 224 * 224);
        expect(session.lastInput!.every((v) => v == 0), isTrue);
      },
    );

    test('warmUp then embed opens the session once', () async {
      final session = okSession() as _FakeSession;
      var opens = 0;
      final embedder = OnnxImageEmbedder(
        openSession: (_) async {
          opens++;
          return session;
        },
      );
      await embedder.warmUp();
      final vector = await embedder.embed(_parityJpeg());
      expect(vector.length, 384);
      expect(opens, 1);
      expect(session.runs, 2);
    });

    test('warmUp never throws when the model is unavailable', () async {
      final embedder = OnnxImageEmbedder(
        openSession: (_) async => throw const ModelUnavailableException('no'),
      );
      await embedder.warmUp();
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<ModelUnavailableException>()),
      );
    });

    test('concurrent warmUp and embed share one load', () async {
      final session = okSession() as _FakeSession;
      var opens = 0;
      final gate = Completer<EmbeddingSession>();
      final embedder = OnnxImageEmbedder(
        openSession: (_) {
          opens++;
          return gate.future;
        },
      );
      final w1 = embedder.warmUp();
      final w2 = embedder.warmUp();
      final e = embedder.embed(_parityJpeg());
      gate.complete(session);
      await Future.wait([w1, w2, e]);
      expect(opens, 1);
      // One dummy run (single-flight) plus one real run.
      expect(session.runs, 2);
    });

    test('warmUp with a failing dummy inference does not throw and a later '
        'embed fails with its own error', () async {
      final embedder = OnnxImageEmbedder(
        openSession: (_) async => _ThrowingSession(),
      );
      await embedder.warmUp();
      await expectLater(
        embedder.embed(_parityJpeg()),
        throwsA(isA<EmbeddingFailedException>()),
      );
    });
  });
}

class _ThrowingSession implements EmbeddingSession {
  @override
  Future<EmbeddingOutput> run(Float32List pixels) async =>
      throw PlatformException(code: 'ORT_ERROR', message: 'run failed');
}
