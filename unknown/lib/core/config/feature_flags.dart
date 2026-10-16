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
/// [kBarcodelessSuggestionsEnabled]. `false` keeps the `mobile_scanner` widget
/// and the Suggest button exactly as they are.
/// Enable with `--dart-define=SINGLE_CAMERA_SCANNER=true`.
const bool kSingleCameraScannerEnabled = bool.fromEnvironment(
  'SINGLE_CAMERA_SCANNER',
  defaultValue: false,
);
