import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const kEmbeddingModelId = 'dinov2-small-onnx-v1';
const kEmbeddingDim = 384;

const _resizeEdge = 256;
const _crop = 224;
const _mean = [0.485, 0.456, 0.406];
const _std = [0.229, 0.224, 0.225];

/// Mirrors backend `_preprocess` in src/visual/embedder.py: RGB, resize so the
/// short edge is 256 (bicubic), centre-crop 224, scale to 0..1, ImageNet
/// normalise, CHW float32.
Float32List preprocessForEmbedding(Uint8List jpeg) {
  final decoded = img.decodeImage(jpeg);
  if (decoded == null) {
    throw const FormatException('cannot decode image');
  }
  final oriented = img.bakeOrientation(decoded);
  final scale = _resizeEdge / math.min(oriented.width, oriented.height);
  final newW = math.max(_crop, (oriented.width * scale).round());
  final newH = math.max(_crop, (oriented.height * scale).round());
  final src = oriented.convert(numChannels: 3, format: img.Format.uint8);
  final bytes = _resizeCropBicubic(
    src.getBytes(order: img.ChannelOrder.rgb),
    src.width,
    src.height,
    newW,
    newH,
  );

  const plane = _crop * _crop;
  final out = Float32List(3 * plane);
  final scaleC = [
    1 / (255.0 * _std[0]),
    1 / (255.0 * _std[1]),
    1 / (255.0 * _std[2]),
  ];
  final biasC = [-_mean[0] / _std[0], -_mean[1] / _std[1], -_mean[2] / _std[2]];
  var at = 0;
  for (var p = 0; p < plane; p++) {
    out[p] = bytes[at] * scaleC[0] + biasC[0];
    out[plane + p] = bytes[at + 1] * scaleC[1] + biasC[1];
    out[2 * plane + p] = bytes[at + 2] * scaleC[2] + biasC[2];
    at += 3;
  }
  return out;
}

/// Pillow-compatible bicubic (a = -0.5, support widened when downscaling,
/// 8-bit rounding between the horizontal and vertical passes). Only the centre
/// 224x224 window of the resized image is computed. Returns packed RGB.
Uint8List _resizeCropBicubic(
  Uint8List src,
  int inW,
  int inH,
  int outW,
  int outH,
) {
  final left = (outW - _crop) ~/ 2;
  final top = (outH - _crop) ~/ 2;
  final hx = _Weights(inW, outW, left, _crop);
  final vy = _Weights(inH, outH, top, _crop);

  // Horizontal pass, only for source rows the vertical pass needs.
  final rowMin = vy.starts.reduce(math.min);
  final rowMax = vy.starts.indexed
      .map((e) => e.$2 + vy.counts[e.$1])
      .reduce(math.max);
  final rows = rowMax - rowMin;
  final mid = Uint8List(rows * _crop * 3);
  for (var r = 0; r < rows; r++) {
    final rowBase = (rowMin + r) * inW * 3;
    var o = r * _crop * 3;
    for (var x = 0; x < _crop; x++) {
      final start = hx.starts[x];
      final n = hx.counts[x];
      final wBase = x * hx.stride;
      var r0 = 0.0, g0 = 0.0, b0 = 0.0;
      for (var k = 0; k < n; k++) {
        final w = hx.weights[wBase + k];
        final i = rowBase + (start + k) * 3;
        r0 += src[i] * w;
        g0 += src[i + 1] * w;
        b0 += src[i + 2] * w;
      }
      mid[o++] = _clamp8(r0);
      mid[o++] = _clamp8(g0);
      mid[o++] = _clamp8(b0);
    }
  }

  final out = Uint8List(_crop * _crop * 3);
  for (var y = 0; y < _crop; y++) {
    final start = vy.starts[y] - rowMin;
    final n = vy.counts[y];
    final wBase = y * vy.stride;
    for (var x = 0; x < _crop * 3; x++) {
      var acc = 0.0;
      for (var k = 0; k < n; k++) {
        acc += mid[(start + k) * _crop * 3 + x] * vy.weights[wBase + k];
      }
      out[y * _crop * 3 + x] = _clamp8(acc);
    }
  }
  return out;
}

int _clamp8(double v) {
  final r = (v + 0.5).floor();
  return r < 0 ? 0 : (r > 255 ? 255 : r);
}

double _bicubic(double x) {
  const a = -0.5;
  x = x.abs();
  if (x < 1.0) return ((a + 2.0) * x - (a + 3.0)) * x * x + 1;
  if (x < 2.0) return (((x - 5) * x + 8) * x - 4) * a;
  return 0;
}

/// Per-output-index source window and normalised weights for one axis, for
/// output indices [offset, offset + length).
class _Weights {
  _Weights(int inSize, int outSize, int offset, int length)
    : starts = Int32List(length),
      counts = Int32List(length) {
    final scale = inSize / outSize;
    final filterScale = math.max(scale, 1.0);
    final support = 2.0 * filterScale;
    stride = support.ceil() * 2 + 1;
    weights = Float64List(length * stride);
    for (var i = 0; i < length; i++) {
      final center = (i + offset + 0.5) * scale;
      final xmin = math.max((center - support + 0.5).truncate(), 0);
      final xmax = math.min((center + support + 0.5).truncate(), inSize);
      final n = xmax - xmin;
      var total = 0.0;
      for (var k = 0; k < n; k++) {
        final w = _bicubic((k + xmin - center + 0.5) / filterScale);
        weights[i * stride + k] = w;
        total += w;
      }
      if (total != 0) {
        for (var k = 0; k < n; k++) {
          weights[i * stride + k] /= total;
        }
      }
      starts[i] = xmin;
      counts[i] = n;
    }
  }

  final Int32List starts;
  final Int32List counts;
  late final int stride;
  late final Float64List weights;
}
