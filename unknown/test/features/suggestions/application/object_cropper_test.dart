import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unknown/features/suggestions/application/object_cropper.dart';

Uint8List _jpeg(int w, int h) {
  final image = img.Image(width: w, height: h)
    ..clear(img.ColorRgb8(90, 140, 60));
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

({int w, int h}) _size(Uint8List bytes) {
  final d = img.decodeJpg(bytes)!;
  return (w: d.width, h: d.height);
}

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('cropper_test'));
  tearDown(() => temp.deleteSync(recursive: true));

  ObjectCropper cropper(BoxFinder find) =>
      ObjectCropper(findBox: find, tempDir: temp);

  test('crops to the padded box when a box is found', () async {
    final result = await cropper(
      (_) async => const Rect.fromLTWH(100, 100, 200, 100),
    ).crop(_jpeg(800, 600));
    // 200x100 box padded by 10% of each side: 240x120.
    final s = _size(result);
    expect(s.w, closeTo(240, 3));
    expect(s.h, closeTo(120, 3));
  });

  test('padding never leaves the image', () async {
    final result = await cropper(
      (_) async => const Rect.fromLTWH(0, 0, 790, 590),
    ).crop(_jpeg(800, 600));
    final s = _size(result);
    expect(s.w, lessThanOrEqualTo(800));
    expect(s.h, lessThanOrEqualTo(600));
  });

  test('falls back to the centre 60 percent when no box is found', () async {
    final result = await cropper((_) async => null).crop(_jpeg(800, 600));
    final s = _size(result);
    expect(s.w, closeTo(480, 3));
    expect(s.h, closeTo(360, 3));
  });

  test('falls back when the finder throws', () async {
    final result = await cropper((_) async => throw StateError('mlkit failed'))
        .crop(_jpeg(800, 600));
    expect(_size(result).w, closeTo(480, 3));
  });

  test(
    'falls back when the box is a speck (under 2 percent of the image)',
    () async {
      final result = await cropper(
        (_) async => const Rect.fromLTWH(10, 10, 20, 20),
      ).crop(_jpeg(800, 600));
      expect(_size(result).w, closeTo(480, 3));
    },
  );

  test('downscales to at most 1280 on the long edge before cropping', () async {
    final result = await cropper((_) async => null).crop(_jpeg(3000, 2000));
    final s = _size(result);
    // centre 60 percent of the 1280x853 image
    expect(s.w, closeTo(768, 4));
    expect(s.w, lessThanOrEqualTo(1280));
  });

  test('undecodable bytes are returned unchanged and nothing throws', () async {
    final junk = Uint8List.fromList([1, 2, 3, 4]);
    expect(await cropper((_) async => null).crop(junk), junk);
  });

  test('the temporary file is removed after the finder runs', () async {
    String? seenPath;
    await cropper((path) async {
      seenPath = path;
      expect(File(path).existsSync(), isTrue);
      return null;
    }).crop(_jpeg(400, 300));
    expect(File(seenPath!).existsSync(), isFalse);
  });
}
