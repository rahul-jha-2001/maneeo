import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/scanner/application/sign_in_camera_offer.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/scanner/data/camera_offer_preferences.dart';
import 'package:maneeo/features/scanner/data/camera_permission.dart';

class _Disclosure implements CameraDisclosurePreferences {
  bool acknowledged = false;
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => acknowledged;
  @override
  Future<void> markCameraDisclosureAcknowledged() async => acknowledged = true;
}

class _Offers implements CameraOfferPreferences {
  bool offered = false;
  bool fail = false;
  @override
  Future<bool> hasOfferedCamera() async {
    if (fail) throw StateError('storage unavailable');
    return offered;
  }

  @override
  Future<void> markCameraOffered() async => offered = true;
}

class _Permission implements CameraPermission {
  bool granted = false;
  int requests = 0;
  @override
  Future<bool> isGranted() async => granted;
  @override
  Future<bool> request() async {
    requests++;
    return granted = true;
  }
}

void main() {
  late _Disclosure disclosure;
  late _Offers offers;
  late _Permission permission;
  late SignInCameraOffer offer;

  setUp(() {
    disclosure = _Disclosure();
    offers = _Offers();
    permission = _Permission();
    offer = SignInCameraOffer(
      disclosure: disclosure,
      offers: offers,
      permission: permission,
    );
  });

  test('a new install is offered the camera', () async {
    expect(await offer.shouldOffer(), isTrue);
  });

  test(
    'Allow records the disclosure and shows the system prompt once',
    () async {
      expect(await offer.accept(), isTrue);
      expect(permission.requests, 1);
      expect(disclosure.acknowledged, isTrue);
      expect(await offer.shouldOffer(), isFalse);
    },
  );

  test(
    'Not now is not asked again and leaves the scanner disclosure',
    () async {
      await offer.decline();
      expect(await offer.shouldOffer(), isFalse);
      expect(disclosure.acknowledged, isFalse);
      expect(permission.requests, 0);
    },
  );

  test('someone who already saw the scanner disclosure is not asked', () async {
    disclosure.acknowledged = true;
    expect(await offer.shouldOffer(), isFalse);
  });

  test('an already allowed camera is not asked', () async {
    permission.granted = true;
    expect(await offer.shouldOffer(), isFalse);
  });

  test('unreadable storage means no offer', () async {
    offers.fail = true;
    expect(await offer.shouldOffer(), isFalse);
  });
}
