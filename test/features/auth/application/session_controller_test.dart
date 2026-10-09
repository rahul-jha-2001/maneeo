import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/data/auth_gateway.dart';

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({this.initialUid, this.initialPhone});

  final String? initialUid;
  final String? initialPhone;
  final StreamController<String?> _authStream =
      StreamController<String?>.broadcast();

  @override
  Stream<String?> get authStateChanges => _authStream.stream;

  @override
  String? get currentUid => initialUid;

  @override
  String? get currentPhoneNumber => initialPhone;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      'fake-id-token';

  @override
  Future<void> signInWithOtp({
    required String verificationId,
    required String smsCode,
  }) async {}

  @override
  Future<void> signOut() async {
    _authStream.add(null);
  }

  @override
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(AppException error) onVerificationFailed,
    required void Function(String verificationId) onCodeAutoRetrievalTimeout,
  }) async {}
}

class FakeApiClient extends Fake implements ApiClient {
  FakeApiClient({this.postHandler});

  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
  )?
  postHandler;

  @override
  Future<dynamic> post(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (postHandler != null) {
      return postHandler!(path, body, idempotencyKey);
    }
    throw UnimplementedError();
  }
}

void main() {
  group('SessionController', () {
    test(
      'transitions to SessionNeedsInitialStore on 422 initial_store_required',
      () async {
        final authGateway = FakeAuthGateway(
          initialUid: 'uid-123',
          initialPhone: '+919977636633',
        );

        final apiClient = FakeApiClient(
          postHandler: (path, body, key) async {
            if (path == '/api/v1/auth/bootstrap' && (body as Map).isEmpty) {
              throw const InitialStoreRequiredException();
            }
            throw UnimplementedError();
          },
        );

        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            apiClientProvider.overrideWithValue(apiClient),
          ],
        );
        addTearDown(container.dispose);

        // Trigger initialization
        container.read(sessionControllerProvider);
        await Future<void>.delayed(Duration.zero);

        final state = container.read(sessionControllerProvider);
        expect(state, isA<SessionNeedsInitialStore>());
        final needsStore = state as SessionNeedsInitialStore;
        expect(needsStore.phoneNumber, '+919977636633');
      },
    );

    test(
      'createInitialStore succeeds and transitions to SessionReady',
      () async {
        final authGateway = FakeAuthGateway(
          initialUid: 'uid-123',
          initialPhone: '+919977636633',
        );

        final apiClient = FakeApiClient(
          postHandler: (path, body, key) async {
            if (path == '/api/v1/auth/bootstrap') {
              final b = body as Map<String, dynamic>;
              if (b.isEmpty) {
                throw const InitialStoreRequiredException();
              }
              if (b['store_name'] == 'My Shop') {
                return {
                  'user': {
                    'id': 'user-1',
                    'firebase_uid': 'uid-123',
                    'phone_number': '+919977636633',
                    'is_active': true,
                    'created_at': DateTime.now().toIso8601String(),
                    'updated_at': DateTime.now().toIso8601String(),
                  },
                  'stores': [
                    {
                      'store_id': 'store-1',
                      'store_name': 'My Shop',
                      'role': 'owner',
                      'created_at': DateTime.now().toIso8601String(),
                    },
                  ],
                  'is_new_user': true,
                };
              }
            }
            throw UnimplementedError();
          },
        );

        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            apiClientProvider.overrideWithValue(apiClient),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await Future<void>.delayed(Duration.zero);

        expect(
          container.read(sessionControllerProvider),
          isA<SessionNeedsInitialStore>(),
        );

        await container
            .read(sessionControllerProvider.notifier)
            .createInitialStore('My Shop');

        final state = container.read(sessionControllerProvider);
        expect(state, isA<SessionReady>());
        final ready = state as SessionReady;
        expect(ready.selectedStore.storeName, 'My Shop');
        expect(ready.selectedStore.storeId, 'store-1');
        expect(container.read(selectedStoreIdProvider), 'store-1');
      },
    );

    test(
      'existing user with 1 store transitions directly to SessionReady',
      () async {
        final authGateway = FakeAuthGateway(
          initialUid: 'uid-existing',
          initialPhone: '+919876543210',
        );

        final apiClient = FakeApiClient(
          postHandler: (path, body, key) async {
            return {
              'user': {
                'id': 'user-existing',
                'firebase_uid': 'uid-existing',
                'phone_number': '+919876543210',
                'is_active': true,
                'created_at': DateTime.now().toIso8601String(),
                'updated_at': DateTime.now().toIso8601String(),
              },
              'stores': [
                {
                  'store_id': 'store-abc',
                  'store_name': 'Kirana Store',
                  'role': 'owner',
                  'created_at': DateTime.now().toIso8601String(),
                },
              ],
              'is_new_user': false,
            };
          },
        );

        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            apiClientProvider.overrideWithValue(apiClient),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await Future<void>.delayed(Duration.zero);

        final state = container.read(sessionControllerProvider);
        expect(state, isA<SessionReady>());
        final ready = state as SessionReady;
        expect(ready.selectedStore.storeId, 'store-abc');
        expect(ready.selectedStore.storeName, 'Kirana Store');
        expect(container.read(selectedStoreIdProvider), 'store-abc');
      },
    );

    test('existing user with multiple stores transitions to SessionNeedsStoreSelection then selectStore', () async {
      final authGateway = FakeAuthGateway(
        initialUid: 'uid-multi',
        initialPhone: '+919876543210',
      );

      final apiClient = FakeApiClient(
        postHandler: (path, body, key) async {
          return {
            'user': {
              'id': 'user-multi',
              'firebase_uid': 'uid-multi',
              'phone_number': '+919876543210',
              'is_active': true,
              'created_at': DateTime.now().toIso8601String(),
              'updated_at': DateTime.now().toIso8601String(),
            },
            'stores': [
              {
                'store_id': 'store-1',
                'store_name': 'Store One',
                'role': 'owner',
                'created_at': DateTime.now().toIso8601String(),
              },
              {
                'store_id': 'store-2',
                'store_name': 'Store Two',
                'role': 'manager',
                'created_at': DateTime.now().toIso8601String(),
              },
            ],
            'is_new_user': false,
          };
        },
      );

      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(authGateway),
          apiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(Duration.zero);

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionNeedsStoreSelection>());
      final needsSelection = state as SessionNeedsStoreSelection;
      expect(needsSelection.stores.length, 2);

      container.read(sessionControllerProvider.notifier).selectStore('store-2');

      final readyState = container.read(sessionControllerProvider);
      expect(readyState, isA<SessionReady>());
      final ready = readyState as SessionReady;
      expect(ready.selectedStore.storeId, 'store-2');
      expect(ready.selectedStore.storeName, 'Store Two');
      expect(container.read(selectedStoreIdProvider), 'store-2');
    });
  });
}
