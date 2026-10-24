import 'package:shared_preferences/shared_preferences.dart';

abstract interface class OnboardingPreferences {
  Future<bool> hasSeenWelcome();

  Future<void> markWelcomeSeen();
}

final class SharedPreferencesOnboardingPreferences
    implements OnboardingPreferences {
  SharedPreferencesOnboardingPreferences({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  static const welcomeSeenKey = 'onboarding.welcome_seen.v1';

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool> hasSeenWelcome() async {
    return await _preferences.getBool(welcomeSeenKey) ?? false;
  }

  @override
  Future<void> markWelcomeSeen() {
    return _preferences.setBool(welcomeSeenKey, true);
  }
}
