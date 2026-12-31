import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/app.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/push/push_messages.dart';
import 'package:maneeo/features/push/push_providers.dart';
import 'package:maneeo/features/push/push_token_registrar.dart';
import 'package:maneeo/features/scanner/application/sign_in_camera_offer.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/scanner/data/camera_offer_preferences.dart';
import 'package:maneeo/features/scanner/data/camera_permission.dart';

final _events = <String>[];

class _Tokens implements PushTokenSource {
  _Tokens(this.answer);

  final Completer<bool> answer;

  @override
  // The token never arrives: the camera offer must not wait for it.
  Future<String?> token() => Completer<String?>().future;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Future<bool> requestPermission() {
    _events.add('notifications');
    return answer.future;
  }
}

class _Messages implements PushMessageSource {
  @override
  Future<Map<String, dynamic>?> initialMessage() async => null;
  @override
  Stream<Map<String, dynamic>> get onOpened => const Stream.empty();
  @override
  Stream<Map<String, dynamic>> get onForeground => const Stream.empty();
}

class _Disclosure implements CameraDisclosurePreferences {
  bool acknowledged = false;
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => acknowledged;
  @override
  Future<void> markCameraDisclosureAcknowledged() async => acknowledged = true;
}

class _Offers implements CameraOfferPreferences {
  bool offered = false;
  @override
  Future<bool> hasOfferedCamera() async => offered;
  @override
  Future<void> markCameraOffered() async => offered = true;
}

class _Permission implements CameraPermission {
  @override
  Future<bool> isGranted() async => false;
  @override
  Future<bool> request() async {
    _events.add('camera');
    return true;
  }
}

SessionController Function() _session(Set<String> permissions) {
  return () => _Session(permissions);
}

class _Session extends SessionController {
  _Session(this.permissions);

  final Set<String> permissions;

  @override
  SessionState build() {
    final store = StoreMembershipSummary(
      storeId: 's1',
      storeName: 'Shop',
      isOwner: false,
      roles: const {},
      permissions: permissions,
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    );
    return SessionReady(
      user: UserProfile(
        id: 'u1',
        firebaseUid: 'fb1',
        phoneNumber: '+919876543210',
        displayName: 'Cashier',
        isActive: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      selectedStore: store,
      allStores: [store],
    );
  }
}

Future<(_Disclosure, _Offers)> _pumpShell(
  WidgetTester tester, {
  required Set<String> permissions,
  Completer<bool>? notificationAnswer,
}) async {
  final disclosure = _Disclosure();
  final offers = _Offers();
  final answer = notificationAnswer ?? (Completer<bool>()..complete(true));
  final container = ProviderContainer(
    overrides: [
      pushTokenSourceProvider.overrideWithValue(_Tokens(answer)),
      pushMessageSourceProvider.overrideWithValue(_Messages()),
      sessionControllerProvider.overrideWith(_session(permissions)),
      cameraDisclosurePreferencesProvider.overrideWithValue(disclosure),
      cameraOfferPreferencesProvider.overrideWithValue(offers),
      cameraPermissionProvider.overrideWithValue(_Permission()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ManeeoApp()),
  );
  await tester.pumpAndSettle();
  return (disclosure, offers);
}

void main() {
  setUp(_events.clear);

  testWidgets(
    'after sign-in a cashier is offered the camera, after notifications',
    (tester) async {
      final answer = Completer<bool>();
      final (disclosure, offers) = await _pumpShell(
        tester,
        permissions: const {'billing.read'},
        notificationAnswer: answer,
      );

      // The notification prompt is still open: no camera dialog on top of it.
      expect(find.byType(AlertDialog), findsNothing);

      answer.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text('Allow camera'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(_events, ['notifications', 'camera']);
      expect(disclosure.acknowledged, isTrue);
      expect(offers.offered, isTrue);
    },
  );

  testWidgets('Not now closes the offer without the system prompt', (
    tester,
  ) async {
    final (disclosure, offers) = await _pumpShell(
      tester,
      permissions: const {'billing.read'},
    );

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(_events, ['notifications']);
    expect(disclosure.acknowledged, isFalse);
    expect(offers.offered, isTrue);
  });

  testWidgets('someone who cannot bill is not offered the camera', (
    tester,
  ) async {
    await _pumpShell(tester, permissions: const {});

    expect(find.byType(AlertDialog), findsNothing);
    expect(_events, ['notifications']);
  });
}
