import 'package:flutter/widgets.dart';

/// A language the app lists in its language picker.
///
/// [nativeName] is always shown in its own script so users can find their
/// language without reading English. [available] is true only once a complete,
/// reviewed ARB file ships for [locale].
class AppLanguage {
  const AppLanguage(
    this.locale,
    this.nativeName, {
    this.rtl = false,
    this.available = false,
  });

  final Locale locale;
  final String nativeName;
  final bool rtl;
  final bool available;
}

/// English plus the 22 scheduled languages of India (Constitution, Eighth
/// Schedule). Wave 1 is Hindi, Marathi, Gujarati, Tamil, Telugu, Kannada,
/// Malayalam, Bengali, Odia and Assamese; a language is marked available only once its ARB ships. Hindi and Odia are
/// machine-assisted drafts pending native-speaker review.
const appLanguages = <AppLanguage>[
  AppLanguage(Locale('en'), 'English', available: true),
  AppLanguage(Locale('hi'), 'हिन्दी', available: true),
  AppLanguage(Locale('mr'), 'मराठी'),
  AppLanguage(Locale('gu'), 'ગુજરાતી'),
  AppLanguage(Locale('ta'), 'தமிழ்'),
  AppLanguage(Locale('te'), 'తెలుగు'),
  AppLanguage(Locale('kn'), 'ಕನ್ನಡ'),
  AppLanguage(Locale('ml'), 'മലയാളം'),
  AppLanguage(Locale('bn'), 'বাংলা'),
  AppLanguage(Locale('or'), 'ଓଡ଼ିଆ', available: true),
  AppLanguage(Locale('as'), 'অসমীয়া'),
  AppLanguage(Locale('pa'), 'ਪੰਜਾਬੀ'),
  AppLanguage(Locale('ur'), 'اردو', rtl: true),
  AppLanguage(Locale('ne'), 'नेपाली'),
  AppLanguage(Locale('sa'), 'संस्कृतम्'),
  AppLanguage(Locale('kok'), 'कोंकणी'),
  AppLanguage(Locale('mai'), 'मैथिली'),
  AppLanguage(Locale('doi'), 'डोगरी'),
  AppLanguage(Locale('brx'), 'बड़ो'),
  AppLanguage(Locale('sd'), 'سنڌي', rtl: true),
  AppLanguage(Locale('ks'), 'کٲشُر', rtl: true),
  AppLanguage(Locale('mni'), 'ꯃꯩꯇꯩꯂꯣꯟ'),
  AppLanguage(Locale('sat'), 'ᱥᱟᱱᱛᱟᱲᱤ'),
];

/// Languages with a shipped translation. Drives `supportedLocales`.
List<Locale> get availableLocales => [
  for (final language in appLanguages)
    if (language.available) language.locale,
];
