import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/l10n/app_localizations.dart';

Map<String, dynamic> _arb(String locale) =>
    jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> _messageKeys(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

Set<String> _placeholders(String message) =>
    RegExp(r'\{(\w+)\}').allMatches(message).map((m) => m.group(1)!).toSet();

// Coexistence is English-only for this release. Verify generated fallback
// for these exact keys and keep the translation contract for every other key.
final _fallbacks = <String, String Function(AppLocalizations)>{
  'waTitle': (l) => l.waTitle,
  'waConnect': (l) => l.waConnect,
  'waReconnect': (l) => l.waReconnect,
  'waRefresh': (l) => l.waRefresh,
  'waDisconnect': (l) => l.waDisconnect,
  'waDisconnected': (l) => l.waDisconnected,
  'waActive': (l) => l.waActive,
  'waConnecting': (l) => l.waConnecting,
  'waAttention': (l) => l.waAttention,
  'waConfirm': (l) => l.waConfirm,
  'waHint': (l) => l.waHint,
  'waError': (l) => l.waError,
  'waPayment': (l) => l.waPayment,
  'waOpen': (l) => l.waOpen,
  'waDelivered': (l) => l.waDelivered,
  'waTest': (l) => l.waTest,
};

void main() {
  final english = _arb('en');

  final requiredKeys = _messageKeys(english)
      .difference(_fallbacks.keys.toSet());
  for (final locale in ['hi', 'or']) {
    group('$locale translation', () {
      final arb = _arb(locale);

      test('translates every required message and nothing else', () {
        expect(_messageKeys(arb), requiredKeys);
      });

      test('keeps every placeholder from the English message', () {
        for (final key in requiredKeys) {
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
      for (final fallback in _fallbacks.entries) {
        expect(
          fallback.value(captured.l10n),
          english[fallback.key],
          reason: fallback.key,
        );
      }
      expect(
        captured.l10n.networkActionFailedApprove('Asha'),
        contains('Asha'),
      );
    });
  }
}
