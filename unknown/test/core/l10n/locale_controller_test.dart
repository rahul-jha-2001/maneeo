import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/l10n/app_languages.dart';
import 'package:unknown/core/l10n/locale_controller.dart';
import 'package:unknown/core/l10n/locale_preferences.dart';

class _FakeLocalePreferences implements LocalePreferences {
  _FakeLocalePreferences({this.stored, this.failReads = false});

  String? stored;
  final bool failReads;

  @override
  Future<String?> readLanguageCode() async {
    if (failReads) throw StateError('storage unavailable');
    return stored;
  }

  @override
  Future<void> saveLanguageCode(String? code) async => stored = code;
}

ProviderContainer _container(_FakeLocalePreferences prefs) {
  final container = ProviderContainer(
    overrides: [localePreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('follows the device language until the user chooses one', () async {
    final container = _container(_FakeLocalePreferences());
    container.listen(localeControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(localeControllerProvider), isNull);
  });

  test('restores a saved Hindi choice', () async {
    final container = _container(_FakeLocalePreferences(stored: 'hi'));
    container.listen(localeControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(localeControllerProvider), const Locale('hi'));
  });

  test('restores a saved language that ships', () async {
    final container = _container(_FakeLocalePreferences(stored: 'en'));
    container.listen(localeControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(localeControllerProvider), const Locale('en'));
  });

  test('ignores a saved language that has no shipped translation', () async {
    final container = _container(_FakeLocalePreferences(stored: 'ta'));
    container.listen(localeControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(localeControllerProvider), isNull);
  });

  test('a storage failure never blocks the app', () async {
    final container = _container(_FakeLocalePreferences(failReads: true));
    container.listen(localeControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(localeControllerProvider), isNull);
  });

  test('select applies immediately and is saved', () async {
    final prefs = _FakeLocalePreferences();
    final container = _container(prefs);
    await container
        .read(localeControllerProvider.notifier)
        .select(const Locale('en'));
    expect(container.read(localeControllerProvider), const Locale('en'));
    expect(prefs.stored, 'en');
  });

  test('language list covers English plus the 22 scheduled languages', () {
    expect(appLanguages, hasLength(23));
    expect(
      appLanguages.map((l) => l.locale.languageCode).toSet(),
      hasLength(23),
    );
    expect(availableLocales, [
      const Locale('en'),
      const Locale('hi'),
      const Locale('or'),
    ]);
  });
}
