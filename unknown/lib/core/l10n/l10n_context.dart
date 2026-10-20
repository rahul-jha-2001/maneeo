import 'package:flutter/widgets.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/l10n/app_localizations_en.dart';

extension AppLocalizationsContext on BuildContext {
  /// The localized strings for this context.
  ///
  /// Falls back to English when no localizations are installed above this
  /// context, so isolated widgets and tests still render.
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ?? AppLocalizationsEn();
}
