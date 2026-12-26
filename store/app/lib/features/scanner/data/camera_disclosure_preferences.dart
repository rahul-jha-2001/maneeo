import 'package:shared_preferences/shared_preferences.dart';

/// Records that the user has seen the in-app camera disclosure.
///
/// Google Play requires a prominent in-app disclosure — separate from the
/// privacy policy — that explains what sensitive data an app accesses and why,
/// *before* the app requests the runtime permission. This preference makes that
/// disclosure one-time rather than per-screen.
///
/// See `docs/compliance/2026-10-16-google-play-india-compliance.md`.
abstract interface class CameraDisclosurePreferences {
  Future<bool> hasAcknowledgedCameraDisclosure();

  Future<void> markCameraDisclosureAcknowledged();
}

final class SharedPreferencesCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  SharedPreferencesCameraDisclosurePreferences({
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();

  static const acknowledgedKey = 'scanner.camera_disclosure_acknowledged.v1';

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async {
    return await _preferences.getBool(acknowledgedKey) ?? false;
  }

  @override
  Future<void> markCameraDisclosureAcknowledged() {
    return _preferences.setBool(acknowledgedKey, true);
  }
}
