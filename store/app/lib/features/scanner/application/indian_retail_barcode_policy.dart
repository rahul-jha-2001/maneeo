/// Returns whether [rawBarcode] is an Indian GS1 retail GTIN accepted by the
/// camera scanners.
///
/// Camera scans are intentionally restricted to EAN-13 values allocated with
/// the GS1 India `890` prefix. Manual barcode entry follows its existing rules.
bool acceptsIndianRetailBarcode(String rawBarcode) {
  final barcode = rawBarcode.trim();
  if (barcode.length != 13 || !barcode.startsWith('890')) return false;

  var weightedSum = 0;
  for (var index = 0; index < barcode.length; index++) {
    final digit = barcode.codeUnitAt(index) - 0x30;
    if (digit < 0 || digit > 9) return false;
    weightedSum += digit * (index.isEven ? 1 : 3);
  }

  return weightedSum % 10 == 0;
}
