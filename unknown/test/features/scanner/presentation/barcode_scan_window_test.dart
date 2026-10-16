import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/presentation/barcode_scan_window.dart';

void main() {
  test('camera-first window is one large upper-camera detection region', () {
    const viewport = Size(360, 800);

    final window = calculateBarcodeScanWindow(
      viewport,
      layout: BarcodeScanWindowLayout.cameraFirst,
    );

    expect(window.width, closeTo(309.6, 0.01));
    expect(window.height, closeTo(179.568, 0.01));
    expect(window.top, closeTo(176, 0.01));
    expect(window.center.dx, viewport.width / 2);
  });

  test('camera-first window remains inside narrow screens', () {
    const viewport = Size(320, 640);

    final window = calculateBarcodeScanWindow(
      viewport,
      layout: BarcodeScanWindowLayout.cameraFirst,
    );

    expect(window.left, greaterThanOrEqualTo(16));
    expect(window.right, lessThanOrEqualTo(viewport.width - 16));
    expect(window.bottom, lessThan(viewport.height));
  });
}
