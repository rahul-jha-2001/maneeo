import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/data/auth_gateway.dart';
import 'package:unknown/features/auth/domain/store_type.dart';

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
      'transitions to SessionNeedsProfile on 422 display_name_required',
      () async {
        final authGateway = FakeAuthGateway(
          initialUid: 'uid-123',
          initialPhone: '+919977636633',
        );

        final apiClient = FakeApiClient(
          postHandler: (path, body, key) async {
            if (path == '/api/v1/auth/bootstrap' && (body as Map).isEmpty) {
              throw const DisplayNameRequiredException();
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
        expect(state, isA<SessionNeedsProfile>());
        final needsProfile = state as SessionNeedsProfile;
        expect(needsProfile.phoneNumber, '+919977636633');
      },
    );

    test('submitProfile transitions to SessionNeedsStoreAction when no stores exist', () async {
      final authGateway = FakeAuthGateway(
        initialUid: 'uid-123',
        initialPhone: '+919977636633',
      );

      final apiClient = FakeApiClient(
        postHandler: (path, body, key) async {
          if (path == '/api/v1/auth/bootstrap') {
            final b = body as Map<String, dynamic>;
            if (b.isEmpty) {
              throw const DisplayNameRequiredException();
            }
            if (b['display_name'] == 'Rahul Kumar') {
              return {
                'user': {
                  'id': 'user-1',
                  'firebase_uid': 'uid-123',
                  'phone_number': '+919977636633',
                  'display_name': 'Rahul Kumar',
                  'is_active': true,
                  'created_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                },
                'stores': [],
                'pending_access_requests': [],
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
        isA<SessionNeedsProfile>(),
      );

      await container
          .read(sessionControllerProvider.notifier)
          .submitProfile('Rahul Kumar');

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionNeedsStoreAction>());
      final needsAction = state as SessionNeedsStoreAction;
      expect(needsAction.user.displayName, 'Rahul Kumar');
    });

    test('createStore succeeds and transitions to SessionReady', () async {
      final authGateway = FakeAuthGateway(
        initialUid: 'uid-123',
        initialPhone: '+919977636633',
      );

      var storeCreated = false;

      final apiClient = FakeApiClient(
        postHandler: (path, body, key) async {
          if (path == '/api/v1/auth/bootstrap') {
            if (!storeCreated) {
              return {
                'user': {
                  'id': 'user-1',
                  'firebase_uid': 'uid-123',
                  'phone_number': '+919977636633',
                  'display_name': 'Rahul Kumar',
                  'is_active': true,
                  'created_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                },
                'stores': [],
                'pending_access_requests': [],
                'is_new_user': false,
              };
            } else {
              return {
                'user': {
                  'id': 'user-1',
                  'firebase_uid': 'uid-123',
                  'phone_number': '+919977636633',
                  'display_name': 'Rahul Kumar',
                  'is_active': true,
                  'created_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                },
                'stores': [
                  {
                    'store_id': 'store-1',
                    'store_name': 'Rahul Store',
                    'is_owner': true,
                    'roles': [],
                    'permissions': ['store.read', 'store.users.manage'],
                    'membership_status': 'active',
                    'membership_version': 1,
                    'created_at': DateTime.now().toIso8601String(),
                  },
                ],
                'pending_access_requests': [],
                'is_new_user': false,
              };
            }
          } else if (path == '/api/v1/stores') {
            storeCreated = true;
            return {
              'id': 'store-1',
              'name': 'Rahul Store',
              'currency_code': 'INR',
              'join_code': '7K3M9Q',
              'created_at': DateTime.now().toIso8601String(),
            };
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
        isA<SessionNeedsStoreAction>(),
      );

      await container
          .read(sessionControllerProvider.notifier)
          .createStore('Rahul Store', StoreType.kiranaGrocery);

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionReady>());
      final ready = state as SessionReady;
      expect(ready.selectedStore.storeName, 'Rahul Store');
      expect(ready.selectedStore.isOwner, isTrue);
      expect(ready.selectedStore.roleBadgeLabel, 'OWNER');
      expect(container.read(selectedStoreIdProvider), 'store-1');
    });

    test('createStore sends type and retains its key only for the same uncertain retry', () async {
      final calls = <({Map<String, dynamic> body, String key})>[];
      var attempts = 0;
      final apiClient = FakeApiClient(
        postHandler: (path, body, key) async {
          if (path == '/api/v1/auth/bootstrap') {
            return {
              'user': {
                'id': 'user-1',
                'firebase_uid': 'uid-123',
                'phone_number': '+919977636633',
                'display_name': 'Rahul Kumar',
                'is_active': true,
                'created_at': DateTime.now().toIso8601String(),
                'updated_at': DateTime.now().toIso8601String(),
              },
              'stores': [],
              'pending_access_requests': [],
              'is_new_user': false,
            };
          }
          if (path == '/api/v1/stores') {
            attempts += 1;
            calls.add((
              body: Map<String, dynamic>.from(body as Map),
              key: key!,
            ));
            throw const NetworkUnavailableException();
          }
          throw UnimplementedError();
        },
      );
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-123'),
          ),
          apiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final controller = container.read(sessionControllerProvider.notifier);

      await controller.createStore('  Rahul Store  ', StoreType.kiranaGrocery);
      await controller.createStore('Rahul Store', StoreType.kiranaGrocery);
      await controller.createStore('Rahul Store', StoreType.pharmacy);

      expect(attempts, 3);
      expect(calls.first.body, {
        'name': 'Rahul Store',
        'store_type': 'kirana_grocery',
      });
      expect(calls[1].key, calls.first.key);
      expect(calls[2].key, isNot(calls.first.key));
    });

    test('submitAccessRequest transitions to SessionPendingApproval', () async {
      final authGateway = FakeAuthGateway(
        initialUid: 'uid-staff',
        initialPhone: '+919800000002',
      );

      var requestSubmitted = false;

      final apiClient = FakeApiClient(
        postHandler: (path, body, key) async {
          if (path == '/api/v1/auth/bootstrap') {
            if (!requestSubmitted) {
              return {
                'user': {
                  'id': 'user-staff',
                  'firebase_uid': 'uid-staff',
                  'phone_number': '+919800000002',
                  'display_name': 'Staff User',
                  'is_active': true,
                  'created_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                },
                'stores': [],
                'pending_access_requests': [],
                'is_new_user': false,
              };
            } else {
              return {
                'user': {
                  'id': 'user-staff',
                  'firebase_uid': 'uid-staff',
                  'phone_number': '+919800000002',
                  'display_name': 'Staff User',
                  'is_active': true,
                  'created_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                },
                'stores': [],
                'pending_access_requests': [
                  {
                    'id': 'req-1',
                    'store_name': 'Rahul Store',
                    'status': 'pending',
                    'version': 1,
                    'requested_at': DateTime.now().toIso8601String(),
                  },
                ],
                'is_new_user': false,
              };
            }
          } else if (path == '/api/v1/store-access-requests') {
            requestSubmitted = true;
            return {
              'id': 'req-1',
              'store_name': 'Rahul Store',
              'status': 'pending',
              'version': 1,
              'requested_at': DateTime.now().toIso8601String(),
            };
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
        isA<SessionNeedsStoreAction>(),
      );

      await container
          .read(sessionControllerProvider.notifier)
          .submitAccessRequest('7K3M9Q');

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionPendingApproval>());
      final pending = state as SessionPendingApproval;
      expect(pending.pendingRequests.length, 1);
      expect(pending.pendingRequests.first.storeName, 'Rahul Store');
    });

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
                'display_name': 'Owner Person',
                'is_active': true,
                'created_at': DateTime.now().toIso8601String(),
                'updated_at': DateTime.now().toIso8601String(),
              },
              'stores': [
                {
                  'store_id': 'store-abc',
                  'store_name': 'Kirana Store',
                  'is_owner': true,
                  'roles': [],
                  'permissions': ['store.read', 'store.users.manage'],
                  'membership_status': 'active',
                  'membership_version': 1,
                  'created_at': DateTime.now().toIso8601String(),
                },
              ],
              'pending_access_requests': [],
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
              'display_name': 'Multi Member',
              'is_active': true,
              'created_at': DateTime.now().toIso8601String(),
              'updated_at': DateTime.now().toIso8601String(),
            },
            'stores': [
              {
                'store_id': 'store-1',
                'store_name': 'Store One',
                'is_owner': true,
                'roles': [],
                'permissions': ['store.read'],
                'membership_status': 'active',
                'membership_version': 1,
                'created_at': DateTime.now().toIso8601String(),
              },
              {
                'store_id': 'store-2',
                'store_name': 'Store Two',
                'is_owner': false,
                'roles': ['cashier'],
                'permissions': ['billing.read'],
                'membership_status': 'active',
                'membership_version': 1,
                'created_at': DateTime.now().toIso8601String(),
              },
            ],
            'pending_access_requests': [],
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
      expect(ready.selectedStore.roleBadgeLabel, 'CASHIER');
      expect(container.read(selectedStoreIdProvider), 'store-2');
    });
  });
}
