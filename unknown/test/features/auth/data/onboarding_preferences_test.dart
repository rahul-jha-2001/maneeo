import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unknown/features/auth/data/onboarding_preferences.dart';

class _MemoryPreferences implements SharedPreferencesAsync {
  final values = <String, bool>{};

  @override
  Future<bool?> getBool(String key) async => values[key];

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('missing welcome key is treated as not seen', () async {
    final preferences = SharedPreferencesOnboardingPreferences(
      preferences: _MemoryPreferences(),
    );

    expect(await preferences.hasSeenWelcome(), isFalse);
  });

  test('marking welcome persists the seen state', () async {
    final storage = _MemoryPreferences();
    final preferences = SharedPreferencesOnboardingPreferences(
      preferences: storage,
    );

    await preferences.markWelcomeSeen();

    expect(await preferences.hasSeenWelcome(), isTrue);
  });
}
