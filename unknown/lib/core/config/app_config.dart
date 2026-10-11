import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig({required this.apiBaseUrl});

  final String apiBaseUrl;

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
      return const AppConfig(apiBaseUrl: configuredUrl);
    }

    // Debug and profile mode allow cleartext and default to LAN development host
    const defaultDebugUrl = 'http://192.168.29.254:8000';
    return AppConfig(
      apiBaseUrl: configuredUrl.isEmpty ? defaultDebugUrl : configuredUrl,
    );
  }
}
