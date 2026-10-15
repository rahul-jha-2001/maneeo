import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/config/feature_flags.dart';

void main() {
  test('suggestions are enabled by default; a build flag can switch them off', () {
    // The compile-time default is true. Running with
    // --dart-define=SUGGESTIONS_ENABLED=false flips it. This pins the default.
    expect(kBarcodelessSuggestionsEnabled, isTrue);
  });
}
