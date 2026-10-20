import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/l10n/app_languages.dart';
import 'package:unknown/core/l10n/language_picker.dart';
import 'package:unknown/core/l10n/locale_controller.dart';
import 'package:unknown/core/l10n/locale_preferences.dart';

class _FakeLocalePreferences implements LocalePreferences {
  String? stored;

  @override
  Future<String?> readLanguageCode() async => stored;

  @override
  Future<void> saveLanguageCode(String? code) async => stored = code;
}

const _languages = [
  AppLanguage(Locale('en'), 'English', available: true),
  AppLanguage(Locale('hi'), 'हिन्दी', available: true),
  AppLanguage(Locale('ta'), 'தமிழ்'),
];

Future<_FakeLocalePreferences> _pump(WidgetTester tester) async {
  final prefs = _FakeLocalePreferences();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localePreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    showLanguagePicker(context, languages: _languages),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return prefs;
}

void main() {
  testWidgets('lists each language in its own script', (tester) async {
    await _pump(tester);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('हिन्दी'), findsOneWidget);
    expect(find.text('தமிழ்'), findsOneWidget);
    expect(find.byKey(const ValueKey('language-device-default')), findsOne);
  });

  testWidgets('choosing an available language applies and saves it', (
    tester,
  ) async {
    final prefs = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('language-hi')));
    await tester.pumpAndSettle();

    expect(prefs.stored, 'hi');
    expect(find.text('हिन्दी'), findsNothing, reason: 'sheet closed');
  });

  testWidgets('a language without a translation is shown but not selectable', (
    tester,
  ) async {
    final prefs = await _pump(tester);
    expect(find.text('Coming soon'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('language-ta')));
    await tester.pumpAndSettle();

    expect(prefs.stored, isNull);
    expect(find.text('தமிழ்'), findsOneWidget, reason: 'sheet stays open');
  });

  testWidgets('phone language clears a saved choice', (tester) async {
    final prefs = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('language-hi')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('language-device-default')));
    await tester.pumpAndSettle();

    expect(prefs.stored, isNull);
  });

  testWidgets(
    'LanguageButton shows the current language and opens the picker',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localePreferencesProvider.overrideWithValue(
              _FakeLocalePreferences(),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: LanguageButton())),
        ),
      );
      expect(find.text('English'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('language-button')));
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);
    },
  );
}
