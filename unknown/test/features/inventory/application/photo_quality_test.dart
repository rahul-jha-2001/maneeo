import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unknown/features/inventory/application/photo_quality.dart';

Uint8List _jpg(img.Image image) =>
    Uint8List.fromList(img.encodeJpg(image, quality: 95));

img.Image _checkerboard(int size, int cell) {
  final image = img.Image(width: size, height: size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final on = ((x ~/ cell) + (y ~/ cell)).isEven;
      image.setPixelRgb(x, y, on ? 230 : 40, on ? 230 : 40, on ? 230 : 40);
    }
  }
  return image;
}

void main() {
  test('sharp, well-lit photo is acceptable', () {
    final result = assessPhoto(_jpg(_checkerboard(400, 8)));
    expect(result.isAcceptable, isTrue);
  });

  test('flat grey photo is flagged blurry', () {
    final flat = img.Image(width: 400, height: 400)
      ..clear(img.ColorRgb8(128, 128, 128));
    expect(assessPhoto(_jpg(flat)).issues, contains(PhotoIssue.blurry));
  });

  test('very dark photo is flagged too dark', () {
    final dark = _checkerboard(400, 8);
    for (final p in dark) {
      p
        ..r = p.r ~/ 10
        ..g = p.g ~/ 10
        ..b = p.b ~/ 10;
    }
    expect(assessPhoto(_jpg(dark)).issues, contains(PhotoIssue.tooDark));
  });

  test('undecodable bytes are reported as blurry, not thrown', () {
    expect(
      assessPhoto(Uint8List.fromList([1, 2, 3])).issues,
      contains(PhotoIssue.blurry),
    );
  });

  test('prepare shrinks to 1024 on the long edge as JPEG', () {
    final big = img.Image(width: 3000, height: 2000)
      ..clear(img.ColorRgb8(10, 200, 10));
    final out = img.decodeJpg(preparePhotoForUpload(_jpg(big)))!;
    expect(out.width, 1024);
    expect(out.height, lessThan(1024));
  });

  test('very bright photo is flagged too bright, not too dark', () {
    final bright = _checkerboard(400, 8);
    for (final p in bright) {
      p
        ..r = 250
        ..g = 250
        ..b = 250;
    }
    final issues = assessPhoto(_jpg(bright)).issues;
    expect(issues, contains(PhotoIssue.tooBright));
    expect(issues, isNot(contains(PhotoIssue.tooDark)));
  });

  test('prepare shrinks portrait to 1024 high', () {
    final tall = img.Image(width: 2000, height: 3000)
      ..clear(img.ColorRgb8(10, 200, 10));
    final out = img.decodeJpg(preparePhotoForUpload(_jpg(tall)))!;
    expect(out.height, 1024);
    expect(out.width, lessThan(1024));
  });
}
