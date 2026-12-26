/// Master switch for barcode-less product suggestions in billing.
///
/// `false` makes billing behave exactly as it did before the feature: no Suggest
/// button, no chips, no camera plugin use, no ML Kit call and no network call.
/// Override at build or run time with `--dart-define=SUGGESTIONS_ENABLED=false`.
const bool kBarcodelessSuggestionsEnabled = bool.fromEnvironment(
  'SUGGESTIONS_ENABLED',
  defaultValue: true,
);

/// Second switch: scan barcodes and detect barcode-less items on one camera
/// stream, and suggest products automatically. Needs
/// [kBarcodelessSuggestionsEnabled]. Single-camera scanning is the production
/// default so manual suggestions can capture a still without stopping and
/// restarting the scanner. Restore the legacy `mobile_scanner` path with
/// `--dart-define=SINGLE_CAMERA_SCANNER=false`.
const bool kSingleCameraScannerEnabled = bool.fromEnvironment(
  'SINGLE_CAMERA_SCANNER',
  defaultValue: true,
);

/// Camera resolution levels for the single-camera scanner.
enum ScannerResolution { low, medium, high }

/// Parses a `SCANNER_RESOLUTION` value; anything unknown falls back to
/// [ScannerResolution.high], the long-standing behaviour.
ScannerResolution parseScannerResolution(String value) {
  switch (value.trim().toLowerCase()) {
    case 'low':
      return ScannerResolution.low;
    case 'medium':
      return ScannerResolution.medium;
    default:
      return ScannerResolution.high;
  }
}

/// Opt-in experiment: camera resolution of the single-camera scanner.
/// `--dart-define=SCANNER_RESOLUTION=low|medium|high` (default `high`, which is
/// the current behaviour). `medium` lowers CPU because each frame is smaller,
/// but it must be checked on the phone for small-barcode reads before it is
/// made the default.
final ScannerResolution kScannerResolution = parseScannerResolution(
  const String.fromEnvironment('SCANNER_RESOLUTION', defaultValue: 'high'),
);
