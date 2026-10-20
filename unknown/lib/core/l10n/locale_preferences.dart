import 'package:shared_preferences/shared_preferences.dart';

abstract interface class LocalePreferences {
  /// The saved language code, or null when the user never chose one.
  Future<String?> readLanguageCode();

  Future<void> saveLanguageCode(String? code);
}

final class SharedPreferencesLocalePreferences implements LocalePreferences {
  SharedPreferencesLocalePreferences({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  static const languageCodeKey = 'app.language_code.v1';

  final SharedPreferencesAsync _preferences;

  @override
  Future<String?> readLanguageCode() => _preferences.getString(languageCodeKey);

  @override
  Future<void> saveLanguageCode(String? code) {
    return code == null
        ? _preferences.remove(languageCodeKey)
        : _preferences.setString(languageCodeKey, code);
  }
}
