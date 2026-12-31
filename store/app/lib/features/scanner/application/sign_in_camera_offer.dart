import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/scanner/data/camera_offer_preferences.dart';
import 'package:maneeo/features/scanner/data/camera_permission.dart';

final cameraPermissionProvider = Provider<CameraPermission>((ref) {
  return const PluginCameraPermission();
});

final cameraOfferPreferencesProvider = Provider<CameraOfferPreferences>((ref) {
  return SharedPreferencesCameraOfferPreferences();
});

final signInCameraOfferProvider = Provider<SignInCameraOffer>((ref) {
  return SignInCameraOffer(
    disclosure: ref.watch(cameraDisclosurePreferencesProvider),
    offers: ref.watch(cameraOfferPreferencesProvider),
    permission: ref.watch(cameraPermissionProvider),
  );
});

/// Asks for the camera once, right after sign-in, so the first bill does not
/// stop at a system prompt.
///
/// The offer shows the same Play disclosure as the scanner and counts as
/// acknowledging it, so nobody sees the explanation twice. Someone who already
/// saw the disclosure, or whose camera is already allowed, is never asked here.
/// Any failure means no offer: the scanner still asks when it opens.
class SignInCameraOffer {
  SignInCameraOffer({
    required this._disclosure,
    required this._offers,
    required this._permission,
  });

  final CameraDisclosurePreferences _disclosure;
  final CameraOfferPreferences _offers;
  final CameraPermission _permission;

  Future<bool> shouldOffer() async {
    try {
      if (await _offers.hasOfferedCamera()) return false;
      if (await _disclosure.hasAcknowledgedCameraDisclosure()) return false;
      return !await _permission.isGranted();
    } catch (error) {
      debugPrint('Camera offer skipped: $error');
      return false;
    }
  }

  /// The user tapped Allow: record the disclosure, then show the system prompt.
  Future<bool> accept() async {
    try {
      await _offers.markCameraOffered();
      await _disclosure.markCameraDisclosureAcknowledged();
      return await _permission.request();
    } catch (error) {
      debugPrint('Camera offer failed: $error');
      return false;
    }
  }

  /// The user tapped Not now: the scanner explains and asks again later.
  Future<void> decline() async {
    try {
      await _offers.markCameraOffered();
    } catch (error) {
      debugPrint('Could not save camera offer: $error');
    }
  }
}
