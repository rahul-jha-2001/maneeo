import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/l10n/app_localizations.dart';

Map<String, dynamic> _arb(String locale) =>
    jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> _messageKeys(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

Set<String> _placeholders(String message) =>
    RegExp(r'\{(\w+)\}').allMatches(message).map((m) => m.group(1)!).toSet();

void main() {
  final english = _arb('en');

  for (final locale in ['hi', 'or']) {
    group('$locale translation', () {
      final arb = _arb(locale);

      test('translates every English message and nothing else', () {
        expect(_messageKeys(arb), _messageKeys(english));
      });

      test('keeps every placeholder from the English message', () {
        for (final key in _messageKeys(english)) {
          expect(
            _placeholders(arb[key] as String),
            _placeholders(english[key] as String),
            reason: key,
          );
        }
      });

      test('is registered with the generated localizations', () {
        expect(
          AppLocalizations.supportedLocales.map((l) => l.languageCode),
          contains(locale),
        );
      });
    });
  }

  for (final entry in {'hi': 'भाषा', 'or': 'ଭାଷା'}.entries) {
    testWidgets('an app in ${entry.key} shows the translated strings', (
      tester,
    ) async {
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(entry.key),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (context) {
              captured = context;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(captured.l10n.languageTitle, entry.value);
      expect(
        captured.l10n.networkActionFailedApprove('Asha'),
        contains('Asha'),
      );
    });
  }
}
