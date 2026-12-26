import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';

/// The retail symbologies the single-camera scanner reads: the same set as the
/// `mobile_scanner` scanner (`billingScannerFormats`), in ML Kit's names
/// (`itf` covers ITF-14). Restricting formats makes each ML Kit call cheaper
/// than `BarcodeFormat.all`.
const singleCameraBarcodeFormats = <BarcodeFormat>[
  BarcodeFormat.ean13,
  BarcodeFormat.ean8,
  BarcodeFormat.upca,
  BarcodeFormat.upce,
  BarcodeFormat.code128,
  BarcodeFormat.code39,
  BarcodeFormat.itf,
  BarcodeFormat.codabar,
  BarcodeFormat.qrCode,
  BarcodeFormat.dataMatrix,
];
