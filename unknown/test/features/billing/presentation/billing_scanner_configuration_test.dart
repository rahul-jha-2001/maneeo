import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_scanner_configuration.dart';

void main() {
  test('billing scanner uses the measured MVP configuration', () {
    final controller = createBillingScannerController();
    addTearDown(controller.dispose);

    expect(controller.cameraResolution, const Size(1280, 720));
    expect(controller.detectionSpeed, DetectionSpeed.normal);
    expect(controller.detectionTimeoutMs, 250);
    expect(controller.returnImage, isFalse);
    expect(controller.autoZoom, isFalse);
    expect(
      controller.formats,
      containsAll(<BarcodeFormat>[
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
        BarcodeFormat.code128,
        BarcodeFormat.code39,
        BarcodeFormat.itf14,
        BarcodeFormat.codabar,
        BarcodeFormat.qrCode,
        BarcodeFormat.dataMatrix,
      ]),
    );
  });

  test('billing scanner respects custom autoZoom flag', () {
    final controller = createBillingScannerController(autoZoom: true);
    addTearDown(controller.dispose);

    expect(controller.autoZoom, isTrue);
  });
}
