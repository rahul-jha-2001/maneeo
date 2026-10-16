import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/frame_geometry.dart';

void main() {
  test('a sideways sensor frame becomes portrait', () {
    expect(uprightSize(const Size(1280, 720), 90), const Size(720, 1280));
    expect(uprightSize(const Size(1280, 720), 270), const Size(720, 1280));
    expect(uprightSize(const Size(1280, 720), 0), const Size(1280, 720));
  });

  test('cover fit scales to fill and crops the overflow evenly', () {
    // 720x1280 portrait frame shown in a 360x400 widget: scale 0.5, so the
    // frame is 360x640 and 120 px is cropped from the top and the bottom.
    final mapped = mapToViewport(
      const Rect.fromLTWH(0, 0, 720, 1280),
      upright: const Size(720, 1280),
      viewport: const Size(360, 400),
    );
    expect(mapped, const Rect.fromLTRB(0, -120, 360, 520));
  });

  test(
    'a box in the middle of the frame stays in the middle of the widget',
    () {
      final mapped = mapToViewport(
        Rect.fromCenter(
          center: const Offset(360, 640),
          width: 100,
          height: 100,
        ),
        upright: const Size(720, 1280),
        viewport: const Size(360, 400),
      );
      expect(mapped.center, const Offset(180, 200));
    },
  );
}
