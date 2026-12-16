import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    this.offlineDraftsEnabled = false,
  });

  final String apiBaseUrl;

  /// Whether billing drafts are local-first and synced with a device sequence.
  /// The constructor defaults to false so tests pick the mode explicitly.
  final bool offlineDraftsEnabled;

  /// Builds default to offline drafts: a draft a phone has claimed can only be
  /// checked out from that mode, so an online-only build blocks its payment.
  /// Pass --dart-define=OFFLINE_DRAFTS_ENABLED=false for online-only billing.
  static const bool offlineDraftsEnabledDefault = bool.fromEnvironment(
    'OFFLINE_DRAFTS_ENABLED',
    defaultValue: true,
  );

  /// Default configuration loaded from compile-time environment variables
  /// (--dart-define=API_BASE_URL=...).
  factory AppConfig.fromEnvironment() {
    const configuredUrl = String.fromEnvironment('API_BASE_URL');

    if (kReleaseMode) {
      if (configuredUrl.isEmpty) {
        throw StateError(
          'API_BASE_URL must be provided via --dart-define in release builds.',
        );
      }
      if (!configuredUrl.startsWith('https://')) {
        throw StateError(
          'API_BASE_URL must use HTTPS in release builds: $configuredUrl',
        );
      }
      return AppConfig(
        apiBaseUrl: configuredUrl,
        offlineDraftsEnabled: offlineDraftsEnabledDefault,
      );
    }

    // Debug and profile mode allow cleartext and default to LAN development host
    const defaultDebugUrl = 'http://192.168.29.254:8000';
    return AppConfig(
      apiBaseUrl: configuredUrl.isEmpty ? defaultDebugUrl : configuredUrl,
      offlineDraftsEnabled: offlineDraftsEnabledDefault,
    );
  }
}
