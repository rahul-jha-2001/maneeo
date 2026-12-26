import 'dart:ui';

import 'package:mobile_scanner/mobile_scanner.dart';

const billingScannerFormats = <BarcodeFormat>[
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
];

MobileScannerController createBillingScannerController({
  bool autoZoom = false,
}) {
  return MobileScannerController(
    autoStart: true,
    cameraResolution: const Size(1280, 720),
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 250,
    returnImage: false,
    autoZoom: autoZoom,
    formats: billingScannerFormats,
  );
}
