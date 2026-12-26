import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:image/image.dart' as img;

/// Finds the main object in an image file and returns its box in image pixels,
/// or null when there is none.
typedef BoxFinder = Future<Rect?> Function(String imagePath);

/// Straightens a photo, finds the object with [findBox], and crops to it.
///
/// Never throws: when decoding fails the input is returned; when no usable box
/// is found the centre [fallbackFraction] of the image is used.
class ObjectCropper {
  ObjectCropper({
    required this.findBox,
    this.maxEdge = 1280,
    this.padding = 0.10,
    this.fallbackFraction = 0.6,
    this.minBoxArea = 0.02,
    this.tempDir,
  });

  final BoxFinder findBox;
  final int maxEdge;
  final double padding;
  final double fallbackFraction;
  final double minBoxArea;
  final Directory? tempDir;

  Future<Uint8List> crop(Uint8List jpeg) async {
    try {
      final clock = Stopwatch()..start();
      final decoded = img.decodeImage(jpeg);
      final decodeMs = clock.elapsedMilliseconds;
      if (decoded == null) return jpeg;
      // Already upright (no EXIF rotation) and small enough: ML Kit can read
      // the original bytes, so the 1280 px JPEG re-encode is skipped.
      // The decoder applies the rotation itself and clears the tag, so the
      // orientation has to be read from the original bytes.
      // 0 means "unspecified" and is what this phone's camera writes.
      final passThrough =
          (img.decodeJpgExif(jpeg)?.imageIfd.orientation ?? 1) <= 1 &&
          math.max(decoded.width, decoded.height) <= maxEdge;
      var image = img.bakeOrientation(decoded);
      final orientMs = clock.elapsedMilliseconds - decodeMs;
      final longEdge = math.max(image.width, image.height);
      if (longEdge > maxEdge) {
        image = image.width >= image.height
            ? img.copyResize(image, width: maxEdge)
            : img.copyResize(image, height: maxEdge);
      }
      final resizeMs = clock.elapsedMilliseconds - decodeMs - orientMs;
      final upright = passThrough
          ? jpeg
          : Uint8List.fromList(img.encodeJpg(image, quality: 90));
      final encode1Ms =
          clock.elapsedMilliseconds - decodeMs - orientMs - resizeMs;

      final found = await _find(upright);
      final box = found.box;
      final findMs = clock.elapsedMilliseconds;
      final area = image.width * image.height;
      final Rect rect;
      if (box != null && (box.width * box.height) >= minBoxArea * area) {
        rect = _padded(box, image.width, image.height);
      } else {
        rect = _centre(image.width, image.height);
      }

      final cropped = img.copyCrop(
        image,
        x: rect.left.round(),
        y: rect.top.round(),
        width: math.max(1, rect.width.round()),
        height: math.max(1, rect.height.round()),
      );
      final result = Uint8List.fromList(img.encodeJpg(cropped, quality: 88));
      final totalMs = clock.elapsedMilliseconds;
      debugPrint(
        'SCAN crop pass=$passThrough decode=${decodeMs}ms orient=${orientMs}ms '
        'resize=${resizeMs}ms encode1=${encode1Ms}ms '
        'write=${found.writeMs}ms mlkit=${found.mlkitMs}ms '
        'cropEncode=${totalMs - findMs}ms total=${totalMs}ms',
      );
      return result;
    } on Object {
      return jpeg;
    }
  }

  Future<({Rect? box, int writeMs, int mlkitMs})> _find(
    Uint8List upright,
  ) async {
    File? file;
    var writeMs = 0;
    var mlkitMs = 0;
    try {
      final clock = Stopwatch()..start();
      final dir = tempDir ?? Directory.systemTemp;
      file = File(
        '${dir.path}/suggest_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(upright, flush: true);
      writeMs = clock.elapsedMilliseconds;
      final box = await findBox(file.path);
      mlkitMs = clock.elapsedMilliseconds - writeMs;
      return (box: box, writeMs: writeMs, mlkitMs: mlkitMs);
    } on Object {
      return (box: null, writeMs: writeMs, mlkitMs: mlkitMs);
    } finally {
      try {
        if (file != null && file.existsSync()) file.deleteSync();
      } on Object {
        // best effort cleanup
      }
    }
  }

  Rect _padded(Rect box, int width, int height) {
    final dx = box.width * padding;
    final dy = box.height * padding;
    return Rect.fromLTRB(
      math.max(0.0, box.left - dx),
      math.max(0.0, box.top - dy),
      math.min(width.toDouble(), box.right + dx),
      math.min(height.toDouble(), box.bottom + dy),
    );
  }

  Rect _centre(int width, int height) {
    final w = width * fallbackFraction;
    final h = height * fallbackFraction;
    return Rect.fromLTWH((width - w) / 2, (height - h) / 2, w, h);
  }
}
