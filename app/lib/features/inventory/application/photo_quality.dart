import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

enum PhotoIssue { blurry, tooDark, tooBright }

final class PhotoAssessment {
  const PhotoAssessment(this.issues);

  final Set<PhotoIssue> issues;

  bool get isAcceptable => issues.isEmpty;
}

const _analysisEdge = 256;
const _blurVarianceThreshold = 60.0;
const _darkMean = 45.0;
const _brightMean = 225.0;
const _uploadEdge = 1024;

PhotoAssessment assessPhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const PhotoAssessment({PhotoIssue.blurry});

  final small = decoded.width >= decoded.height
      ? img.copyResize(decoded, width: _analysisEdge)
      : img.copyResize(decoded, height: _analysisEdge);
  final gray = img.grayscale(small);
  final w = gray.width;
  final h = gray.height;

  double lum(int x, int y) => gray.getPixel(x, y).r.toDouble();

  var sum = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      sum += lum(x, y);
    }
  }
  final mean = sum / (w * h);

  // Variance of the Laplacian: low variance means few edges, i.e. blur.
  var lapSum = 0.0;
  var lapSqSum = 0.0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final v =
          4 * lum(x, y) -
          lum(x - 1, y) -
          lum(x + 1, y) -
          lum(x, y - 1) -
          lum(x, y + 1);
      lapSum += v;
      lapSqSum += v * v;
      n++;
    }
  }
  final lapMean = lapSum / n;
  final variance = lapSqSum / n - lapMean * lapMean;

  return PhotoAssessment({
    if (variance < _blurVarianceThreshold) PhotoIssue.blurry,
    if (mean < _darkMean) PhotoIssue.tooDark,
    if (mean > _brightMean) PhotoIssue.tooBright,
  });
}

Uint8List preparePhotoForUpload(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  final oriented = img.bakeOrientation(decoded);
  final longEdge = math.max(oriented.width, oriented.height);
  final resized = longEdge <= _uploadEdge
      ? oriented
      : (oriented.width >= oriented.height
            ? img.copyResize(oriented, width: _uploadEdge)
            : img.copyResize(oriented, height: _uploadEdge));
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}
