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

  group('objectInAim', () {
    const aim = Rect.fromLTWH(100, 100, 200, 100);

    test('centre inside the aim window counts', () {
      expect(objectInAim(const Rect.fromLTWH(150, 120, 40, 40), aim), isTrue);
    });

    test(
      'a big object covering the window counts even with its centre outside',
      () {
        expect(
          objectInAim(const Rect.fromLTWH(60, 100, 150, 300), aim),
          isTrue,
        );
      },
    );

    test('an object beside the window does not', () {
      expect(objectInAim(const Rect.fromLTWH(400, 100, 80, 80), aim), isFalse);
    });

    test('an object that only grazes the window does not', () {
      expect(
        objectInAim(const Rect.fromLTWH(290, 190, 100, 100), aim),
        isFalse,
      );
    });
  });
}
