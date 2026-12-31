import 'package:shared_preferences/shared_preferences.dart';

/// Records that the camera was offered after sign-in, so the offer appears
/// once per install whatever the answer was.
abstract interface class CameraOfferPreferences {
  Future<bool> hasOfferedCamera();

  Future<void> markCameraOffered();
}

final class SharedPreferencesCameraOfferPreferences
    implements CameraOfferPreferences {
  SharedPreferencesCameraOfferPreferences({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  static const offeredKey = 'scanner.camera_offered_after_sign_in.v1';

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool> hasOfferedCamera() async {
    return await _preferences.getBool(offeredKey) ?? false;
  }

  @override
  Future<void> markCameraOffered() => _preferences.setBool(offeredKey, true);
}
