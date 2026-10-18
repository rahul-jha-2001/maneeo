import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/suggestions/application/embedding_preprocess.dart';

void main() {
  final jpeg = File('test/fixtures/embedding/parity.jpg').readAsBytesSync();
  final expected =
      jsonDecode(File('test/fixtures/embedding/parity_expected.json').readAsStringSync())
          as Map<String, dynamic>;

  test('preprocess output has 3*224*224 values', () {
    expect(preprocessForEmbedding(jpeg).length, 3 * 224 * 224);
  });

  test('model constants match the backend', () {
    expect(kEmbeddingModelId, 'dinov2-small-onnx-v1');
    expect(kEmbeddingDim, 384);
  });

  test('preprocess matches backend tensor', () {
    final sw = Stopwatch()..start();
    final out = preprocessForEmbedding(jpeg);
    sw.stop();
    // ignore: avoid_print
    print('preprocess ms: ${sw.elapsedMilliseconds}');

    final first = (expected['first'] as List).cast<num>();
    var maxFirstDiff = 0.0;
    for (var i = 0; i < first.length; i++) {
      final d = (out[i] - first[i]).abs();
      if (d > maxFirstDiff) maxFirstDiff = d;
    }
    final mean = out.reduce((a, b) => a + b) / out.length;
    final meanDiff = (mean - (expected['mean'] as num)).abs();
    // ignore: avoid_print
    print('max first diff: $maxFirstDiff, mean diff: $meanDiff');

    expect(maxFirstDiff, lessThan(0.05));
    expect(meanDiff, lessThan(0.01));
  });
}
