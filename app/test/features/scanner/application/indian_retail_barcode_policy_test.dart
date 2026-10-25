import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/scanner/application/indian_retail_barcode_policy.dart';

void main() {
  group('acceptsIndianRetailBarcode', () {
    test('accepts a 13-digit 890 GTIN with the correct check digit', () {
      expect(acceptsIndianRetailBarcode('8901234567890'), isTrue);
    });

    test('rejects a non-890 GTIN even when its check digit is valid', () {
      expect(acceptsIndianRetailBarcode('4006381333931'), isFalse);
    });

    test('rejects an 890 GTIN when its check digit is wrong', () {
      expect(acceptsIndianRetailBarcode('8901234567891'), isFalse);
    });

    test('rejects other lengths and non-numeric values', () {
      expect(acceptsIndianRetailBarcode('89012345'), isFalse);
      expect(acceptsIndianRetailBarcode('89012345678901'), isFalse);
      expect(acceptsIndianRetailBarcode('890123456789A'), isFalse);
    });
  });
}
