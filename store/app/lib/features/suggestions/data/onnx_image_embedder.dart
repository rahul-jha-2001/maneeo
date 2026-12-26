import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

import '../application/embedding_preprocess.dart';
import 'image_embedder.dart';

const kDefaultEmbeddingModelAsset = 'assets/models/dinov2-small.onnx';

/// The selected model output, flattened row-major.
typedef EmbeddingOutput = ({
  Float32List data,
  List<int> shape,
  bool isTokenSequence,
});

/// One loaded model. Seam over the native runtime so output handling can be
/// tested where the native library is absent (the `flutter test` host).
@visibleForTesting
abstract interface class EmbeddingSession {
  /// Runs the model on a CHW `[1, 3, 224, 224]` tensor.
  Future<EmbeddingOutput> run(Float32List pixels);
}

typedef EmbeddingSessionOpener = Future<EmbeddingSession> Function(
  String assetPath,
);

/// DINOv2-small via ONNX Runtime, matching backend `OnnxEmbedder`
/// (src/visual/embedder.py): `pooler_output` if the model has it, else the
/// first token of the first output; L2-normalised; length 384.
///
/// Threading: preprocessing (JPEG decode + resize, CPU heavy) runs in a
/// short-lived isolate via [Isolate.run]. The ONNX session lives on the native
/// side of `flutter_onnxruntime`, which runs inference on a background task
/// queue (Android/iOS), so the UI isolate only awaits it. Native sessions are
/// not sendable across isolates, and the plugin's own async API already keeps
/// inference off the UI thread, so no long-lived worker isolate is needed.
///
/// The session is opened lazily on the first [embed], once: concurrent first
/// calls share one load. A failed load is remembered for this instance's
/// lifetime, so later calls fail fast (the caller falls back to the backend)
/// instead of re-reading 88 MB on every tap.
///
/// [embed] throws:
/// - [ModelUnavailableException]: asset not bundled/unreadable, or the ONNX
///   runtime/session could not be created (including no native runtime).
/// - [EmbeddingFailedException]: inference failed, or the output is not a
///   finite, non-zero 384-d vector.
/// - Image errors from [preprocessForEmbedding], unchanged: typically
///   [FormatException] (undecodable), and for corrupt-but-recognised data
///   `ImageException` (package:image), [RangeError] or [UnsupportedError].
final class OnnxImageEmbedder implements ImageEmbedder {
  OnnxImageEmbedder({
    this._assetPath = kDefaultEmbeddingModelAsset,
    @visibleForTesting EmbeddingSessionOpener? openSession,
  }) : _openSession = openSession ?? _OrtEmbeddingSession.open;

  final String _assetPath;
  final EmbeddingSessionOpener _openSession;
  Future<EmbeddingSession>? _session;
  Future<void>? _warmUp;

  @override
  String get modelId => kEmbeddingModelId;

  /// Single-flight: the whole warm-up runs once per instance. It shares the
  /// lazy session load with [embed], so an [embed] arriving meanwhile awaits
  /// only the load (never the dummy inference) and proceeds as soon as the
  /// session is ready. A failed load stays remembered exactly as for [embed];
  /// a failed dummy inference poisons nothing.
  @override
  Future<void> warmUp() => _warmUp ??= _runWarmUp();

  Future<void> _runWarmUp() async {
    try {
      final clock = Stopwatch()..start();
      final session = await (_session ??= _load());
      final loadMs = clock.elapsedMilliseconds;
      // Zeros in the real input layout (CHW); the output is ignored.
      await session.run(Float32List(3 * 224 * 224));
      debugPrint(
        'SCAN warmup ok load=${loadMs}ms '
        'prime=${clock.elapsedMilliseconds - loadMs}ms',
      );
    } on Object catch (e) {
      debugPrint('SCAN warmup failed: $e');
    }
  }

  @override
  Future<Float32List> embed(Uint8List jpeg) async {
    // Decode while the (first-call) session load is in flight.
    // `..ignore()` attaches a handler now: the decode can fail while the cold
    // load is still pending, and an error on a future with no listener yet is
    // reported to the zone as uncaught. The error still reaches the caller via
    // the `await pixels` below.
    final clock = Stopwatch()..start();
    final cold = _session == null;
    int? preprocessMs;
    final pixels = _preprocessOffUiIsolate(jpeg).then((value) {
      preprocessMs = clock.elapsedMilliseconds;
      return value;
    })..ignore();
    final session = await (_session ??= _load());
    final sessionReadyMs = clock.elapsedMilliseconds;
    final input = await pixels;

    final inferClock = Stopwatch()..start();
    final EmbeddingOutput output;
    try {
      output = await session.run(input);
    } on Object catch (e) {
      throw EmbeddingFailedException('inference failed: $e');
    }
    final inferMs = inferClock.elapsedMilliseconds;
    final vector = _normalisedEmbedding(output);
    debugPrint(
      'SCAN embed cold=$cold sessionReady=${sessionReadyMs}ms '
      'preprocess=${preprocessMs}ms infer=${inferMs}ms '
      'total=${clock.elapsedMilliseconds}ms',
    );
    return vector;
  }

  Future<EmbeddingSession> _load() async {
    try {
      return await _openSession(_assetPath);
    } on ModelUnavailableException {
      rethrow;
    } on Object catch (e) {
      throw ModelUnavailableException('cannot open $_assetPath: $e');
    }
  }
}

// Top level so the isolate closure captures only [jpeg] (a closure inside an
// instance method could capture `this`, which holds an unsendable Future).
Future<Float32List> _preprocessOffUiIsolate(Uint8List jpeg) =>
    Isolate.run(() => preprocessForEmbedding(jpeg));

/// Backend: `result[0, 0]` for a token sequence `[B, T, D]`, `result[0]` for
/// a pooled `[B, D]`. Both are the first D values of the flattened tensor.
Float32List _normalisedEmbedding(EmbeddingOutput output) {
  final shape = output.shape;
  final rankOk = output.isTokenSequence ? shape.length == 3 : shape.length == 2;
  if (!rankOk || shape.any((d) => d < 1)) {
    throw EmbeddingFailedException('unexpected output shape $shape');
  }
  final dim = shape.last;
  if (dim != kEmbeddingDim || output.data.length < dim) {
    throw EmbeddingFailedException(
      'expected a $kEmbeddingDim-d vector, got shape $shape',
    );
  }
  var sumSq = 0.0;
  for (var i = 0; i < dim; i++) {
    sumSq += output.data[i] * output.data[i];
  }
  final norm = math.sqrt(sumSq);
  if (norm == 0 || !norm.isFinite) {
    throw EmbeddingFailedException('unusable vector (norm $norm)');
  }
  final vector = Float32List(dim);
  for (var i = 0; i < dim; i++) {
    vector[i] = output.data[i] / norm;
  }
  return vector;
}

final class _OrtEmbeddingSession implements EmbeddingSession {
  _OrtEmbeddingSession(this._session, this._input, this._output);

  final OrtSession _session;
  final String _input;
  final String _output;

  static Future<EmbeddingSession> open(String assetPath) async {
    // Cheap existence check that needs no plugin, so a missing asset is a
    // clean ModelUnavailableException everywhere (including tests).
    // Wrapped in Future(): the bundle can return a cached SynchronousFuture,
    // and an exception thrown after awaiting one is reported to the zone as
    // uncaught as well as propagated.
    final manifest = await Future(
      () => AssetManifest.loadFromAssetBundle(rootBundle),
    );
    if (!manifest.listAssets().contains(assetPath)) {
      throw ModelUnavailableException('model asset $assetPath is not bundled');
    }

    // ONNX Runtime loads from a file path. The extracted copy is keyed by
    // model id, so an app update that ships a new model never reuses a stale
    // file (unlike the plugin's createSessionFromAsset, keyed by file name).
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/models/$kEmbeddingModelId.onnx');
    final wasCached = file.existsSync();
    if (!wasCached) await _extract(assetPath, file);

    OrtSession session;
    try {
      session = await _create(file.path);
    } on Object {
      if (!wasCached) rethrow;
      // A cached file can be damaged (partial eviction); re-extract once.
      await _extract(assetPath, file);
      session = await _create(file.path);
    }

    if (session.inputNames.isEmpty || session.outputNames.isEmpty) {
      await session.close();
      throw const ModelUnavailableException('model has no inputs or outputs');
    }
    final output = session.outputNames.contains('pooler_output')
        ? 'pooler_output'
        : session.outputNames.first;
    return _OrtEmbeddingSession(session, session.inputNames.first, output);
  }

  // CPU provider, as on the backend, so on-device vectors stay comparable.
  static Future<OrtSession> _create(String path) => OnnxRuntime().createSession(
    path,
    options: OrtSessionOptions(providers: [OrtProvider.CPU]),
  );

  /// Writes the asset atomically (temp file + rename) so an interrupted copy
  /// never leaves a truncated model at [destination]. The asset bytes are
  /// dropped as soon as they are written; only the native session keeps the
  /// model in memory.
  static Future<void> _extract(String assetPath, File destination) async {
    await destination.parent.create(recursive: true);
    final tmp = File('${destination.path}.tmp');
    {
      final data = await rootBundle.load(assetPath);
      await tmp.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    if (destination.existsSync()) await destination.delete();
    await tmp.rename(destination.path);
  }

  @override
  Future<EmbeddingOutput> run(Float32List pixels) async {
    final input = await OrtValue.fromList(pixels, const [1, 3, 224, 224]);
    try {
      final outputs = await _session.run({_input: input});
      try {
        final value = outputs[_output];
        if (value == null) {
          throw EmbeddingFailedException('model returned no "$_output"');
        }
        final raw = await value.asFlattenedList();
        final data = raw is Float32List
            ? raw
            : Float32List.fromList([
                for (final v in raw) (v as num).toDouble(),
              ]);
        return (
          data: data,
          shape: value.shape,
          isTokenSequence: _output != 'pooler_output',
        );
      } finally {
        // Release every native output (last_hidden_state is ~395 KB a call).
        await Future.wait(outputs.values.map((v) => v.dispose()));
      }
    } finally {
      await input.dispose();
    }
  }
}
