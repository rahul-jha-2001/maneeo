import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/app_languages.dart';
import 'package:unknown/core/l10n/locale_preferences.dart';

final localePreferencesProvider = Provider<LocalePreferences>((ref) {
  return SharedPreferencesLocalePreferences();
});

/// The language the user chose, or null to follow the device language.
///
/// Storage failures never block the app: it falls back to the device language.
class LocaleController extends Notifier<Locale?> {
  @override
  Locale? build() {
    _restore();
    return null;
  }

  Future<void> _restore() async {
    try {
      final code = await ref.read(localePreferencesProvider).readLanguageCode();
      final saved = _availableLocaleFor(code);
      if (saved != null) state = saved;
    } on Object {
      // Keep following the device language.
    }
  }

  Future<void> select(Locale? locale) async {
    state = locale;
    try {
      await ref
          .read(localePreferencesProvider)
          .saveLanguageCode(locale?.languageCode);
    } on Object {
      // The choice still applies for this session.
    }
  }

  static Locale? _availableLocaleFor(String? code) {
    if (code == null) return null;
    for (final locale in availableLocales) {
      if (locale.languageCode == code) return locale;
    }
    return null;
  }
}

final localeControllerProvider = NotifierProvider<LocaleController, Locale?>(
  LocaleController.new,
);
