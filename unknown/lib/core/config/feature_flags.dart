/// Master switch for barcode-less product suggestions in billing.
///
/// `false` makes billing behave exactly as it did before the feature: no Suggest
/// button, no chips, no camera plugin use, no ML Kit call and no network call.
/// Override at build or run time with `--dart-define=SUGGESTIONS_ENABLED=false`.
const bool kBarcodelessSuggestionsEnabled = bool.fromEnvironment(
  'SUGGESTIONS_ENABLED',
  defaultValue: true,
);
