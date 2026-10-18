import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/config/feature_flags.dart';

void main() {
  test('suggestions are enabled by default; a build flag can switch them off', () {
    // The compile-time default is true. Running with
    // --dart-define=SUGGESTIONS_ENABLED=false flips it. This pins the default.
    expect(kBarcodelessSuggestionsEnabled, isTrue);
  });

  test('SCANNER_RESOLUTION parses low, medium and high', () {
    expect(parseScannerResolution('low'), ScannerResolution.low);
    expect(parseScannerResolution('medium'), ScannerResolution.medium);
    expect(parseScannerResolution('high'), ScannerResolution.high);
    expect(parseScannerResolution(' Medium '), ScannerResolution.medium);
  });

  test('an unknown SCANNER_RESOLUTION falls back to high', () {
    expect(parseScannerResolution('ultra'), ScannerResolution.high);
    expect(parseScannerResolution(''), ScannerResolution.high);
    expect(kScannerResolution, ScannerResolution.high);
  });
}
