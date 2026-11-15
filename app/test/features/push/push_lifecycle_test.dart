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

class _Tokens implements PushTokenSource {
  final refresh = StreamController<String>.broadcast();

  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get onTokenRefresh => refresh.stream;
  @override
  Future<bool> requestPermission() async => true;
}

class _Messages implements PushMessageSource {
  @override
  Future<Map<String, dynamic>?> initialMessage() async => null;
  @override
  Stream<Map<String, dynamic>> get onOpened => const Stream.empty();
  @override
  Stream<Map<String, dynamic>> get onForeground => const Stream.empty();
}

class _Session extends SessionController {
  @override
  SessionState build() {
    final store = StoreMembershipSummary(
      storeId: 's1',
      storeName: 'Shop',
      isOwner: true,
      roles: const {},
      permissions: const {'orders.read'},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    );
    return SessionReady(
      user: UserProfile(
        id: 'u1',
        firebaseUid: 'fb1',
        phoneNumber: '+919977636633',
        displayName: 'Owner',
        isActive: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      selectedStore: store,
      allStores: [store],
    );
  }
}

void main() {
  testWidgets('leaving the signed-in shell stops the token refresh listener', (
    tester,
  ) async {
    final tokens = _Tokens();
    final container = ProviderContainer(
      overrides: [
        pushTokenSourceProvider.overrideWithValue(tokens),
        pushMessageSourceProvider.overrideWithValue(_Messages()),
        sessionControllerProvider.overrideWith(_Session.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ManeeoApp()),
    );
    await tester.pumpAndSettle();
    expect(tokens.refresh.hasListener, isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SizedBox()),
    );
    await tester.pumpAndSettle();

    expect(tokens.refresh.hasListener, isFalse);
  });
}
