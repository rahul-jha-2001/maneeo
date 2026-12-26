import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/data/auth_gateway.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/auth/domain/store_type.dart';
import 'package:maneeo/features/offline/data/offline_session_store.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/push/push_providers.dart';
import 'package:maneeo/features/push/push_token_registrar.dart';
import 'package:maneeo/features/sync/application/sync_controller.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:maneeo/features/sync/data/sync_cache.dart';
import 'package:maneeo/features/sync/data/sync_repository.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';
import 'package:maneeo/core/models/quantity.dart';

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

  int signOutCalls = 0;

  @override
  Future<void> signOut() async {
    signOutCalls++;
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

class _NoPushSource implements PushTokenSource {
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Future<bool> requestPermission() async => true;
}

/// An API client whose DELETE behaves as [onDelete] says.
class _DeleteApiClient extends Fake implements ApiClient {
  _DeleteApiClient(this.onDelete);
  final Future<dynamic> Function() onDelete;
  int deletes = 0;

  @override
  Future<dynamic> delete(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) {
    deletes++;
    return onDelete();
  }
}

/// Records the cache's metadata at the moment each snapshot is requested, so a
/// test can prove the previous store was cleared *before* the new store was
/// downloaded.
class _RecordingSyncRepository implements SyncRepository {
  _RecordingSyncRepository(this.cache);

  final SyncCache cache;
  SyncMetadataRow? metadataAtCatalogRequest;
  int manifestCalls = 0;
  int catalogCalls = 0;
  int stockCalls = 0;
  int embeddingsCalls = 0;

  @override
  Future<SyncManifest> getManifest({required String expectedStoreId}) async {
    manifestCalls++;
    return SyncManifest(
      storeId: expectedStoreId,
      catalogRevision: 1,
      stockRevision: 1,
      embeddingRevision: 1,
      embeddingModel: const SyncEmbeddingModel(
        id: 'm1',
        dimension: 2,
        encoding: EmbeddingEncoding.float32LeBase64,
      ),
      generatedAt: DateTime.utc(2026, 1, 1),
    );
  }

  @override
  Future<CatalogSnapshot> getCatalog({required String expectedStoreId}) async {
    catalogCalls++;
    metadataAtCatalogRequest = await cache.metadata();
    return CatalogSnapshot(
      storeId: expectedStoreId,
      revision: 1,
      products: [_catalogProduct('p-new')],
    );
  }

  @override
  Future<StockSnapshot> getStock({required String expectedStoreId}) async {
    stockCalls++;
    return StockSnapshot(
      storeId: expectedStoreId,
      revision: 1,
      items: [
        StockItem(
          productId: 'p-new',
          stockBaseQuantity: 7,
          productVersion: 1,
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
  }

  @override
  Future<EmbeddingSnapshot> getEmbeddings({
    required String expectedStoreId,
    int? expectedDimension,
  }) async {
    embeddingsCalls++;
    return EmbeddingSnapshot(
      storeId: expectedStoreId,
      revision: 1,
      modelId: 'm1',
      dimension: 2,
      encoding: EmbeddingEncoding.float32LeBase64,
      items: const [],
    );
  }
}

CatalogProduct _catalogProduct(String id) => CatalogProduct(
  id: id,
  name: 'Item',
  baseUnit: BaseUnit.piece,
  costPricePaise: 100,
  defaultSellingPricePaise: 200,
  sellingOptions: const [],
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
  version: 1,
  isActive: true,
);

final DateTime offlineBase = DateTime.utc(2026, 6, 1, 12);

OfflineAuthorization _cachedAuthorization({
  String firebaseUid = 'uid-1',
  String storeId = 'store-1',
  String membershipStatus = 'active',
  required DateTime validatedAt,
  required DateTime validUntil,
}) => OfflineAuthorization(
  user: UserProfile(
    id: 'user-1',
    firebaseUid: firebaseUid,
    phoneNumber: '+919876543210',
    displayName: 'Owner Person',
    isActive: true,
    createdAt: offlineBase,
    updatedAt: offlineBase,
  ),
  membership: StoreMembershipSummary(
    storeId: storeId,
    storeName: 'Cached Store',
    isOwner: true,
    roles: const {},
    permissions: const {'billing.create'},
    membershipStatus: membershipStatus,
    membershipVersion: 1,
    createdAt: offlineBase,
  ),
  validatedAt: validatedAt,
  validUntil: validUntil,
);

/// Lets the controller read the cached session, then bootstrap.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late AppDatabase cacheDb;

  setUp(() async {
    cacheDb = AppDatabase(NativeDatabase.memory());
    // Forces `beforeOpen`, which enables SQLite foreign-key enforcement.
    await cacheDb.customSelect('SELECT 1').get();
  });

  tearDown(() async {
    await cacheDb.close();
  });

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
            appDatabaseProvider.overrideWithValue(cacheDb),
            authGatewayProvider.overrideWithValue(authGateway),
            apiClientProvider.overrideWithValue(apiClient),
          ],
        );
        addTearDown(container.dispose);

        // Trigger initialization
        container.read(sessionControllerProvider);
        await _settle();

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
          appDatabaseProvider.overrideWithValue(cacheDb),
          authGatewayProvider.overrideWithValue(authGateway),
          apiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await _settle();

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
          appDatabaseProvider.overrideWithValue(cacheDb),
          authGatewayProvider.overrideWithValue(authGateway),
          apiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await _settle();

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
          appDatabaseProvider.overrideWithValue(cacheDb),
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-123'),
          ),
          apiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await _settle();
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
          appDatabaseProvider.overrideWithValue(cacheDb),
          authGatewayProvider.overrideWithValue(authGateway),
          apiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await _settle();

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
            appDatabaseProvider.overrideWithValue(cacheDb),
            authGatewayProvider.overrideWithValue(authGateway),
            apiClientProvider.overrideWithValue(apiClient),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await _settle();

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
          appDatabaseProvider.overrideWithValue(cacheDb),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await _settle();

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionNeedsStoreSelection>());
      final needsSelection = state as SessionNeedsStoreSelection;
      expect(needsSelection.stores.length, 2);

      await container
          .read(sessionControllerProvider.notifier)
          .selectStore('store-2');

      final readyState = container.read(sessionControllerProvider);
      expect(readyState, isA<SessionReady>());
      final ready = readyState as SessionReady;
      expect(ready.selectedStore.storeId, 'store-2');
      expect(ready.selectedStore.storeName, 'Store Two');
      expect(ready.selectedStore.roleBadgeLabel, 'CASHIER');
      expect(container.read(selectedStoreIdProvider), 'store-2');
    });
  });

  group('Device cache lifecycle', () {
    FakeApiClient bootstrapWith({required List<Map<String, dynamic>> stores}) {
      return FakeApiClient(
        postHandler: (path, body, key) async {
          if (path == '/api/v1/auth/bootstrap') {
            return {
              'user': {
                'id': 'user-1',
                'firebase_uid': 'uid-1',
                'phone_number': '+919876543210',
                'display_name': 'Owner Person',
                'is_active': true,
                'created_at': DateTime.now().toIso8601String(),
                'updated_at': DateTime.now().toIso8601String(),
              },
              'stores': stores,
              'pending_access_requests': [],
              'is_new_user': false,
            };
          }
          throw UnimplementedError();
        },
      );
    }

    Map<String, dynamic> store(String id, String name) => {
      'store_id': id,
      'store_name': name,
      'is_owner': true,
      'roles': const <String>[],
      'permissions': ['store.read', 'billing.read'],
      'membership_status': 'active',
      'membership_version': 1,
      'created_at': DateTime.now().toIso8601String(),
    };

    test('selecting a different store clears the cache before the new store downloads', () async {
      final cache = SyncCache(cacheDb);
      await cache.applyCatalog(
        CatalogSnapshot(
          storeId: 'store-1',
          revision: 3,
          products: [_catalogProduct('p-old')],
        ),
        'store-1',
      );

      final authGateway = FakeAuthGateway(initialUid: 'uid-1');
      final apiClient = bootstrapWith(
        stores: [store('store-1', 'One'), store('store-2', 'Two')],
      );
      final repo = _RecordingSyncRepository(cache);

      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(authGateway),
          apiClientProvider.overrideWithValue(apiClient),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(sessionControllerProvider.notifier);
      await _settle();
      // The device holds store-1, so a restart reopens it without asking.
      final reopened = container.read(sessionControllerProvider);
      expect(reopened, isA<SessionReady>());
      expect((reopened as SessionReady).selectedStore.storeId, 'store-1');

      await controller.selectStore('store-2');

      // The previous store's cache is gone before any snapshot is fetched.
      final cleared = await cache.metadata();
      expect(cleared!.storeId, 'store-2');
      expect(cleared.catalogRevision, isNull);
      expect(await cacheDb.select(cacheDb.products).get(), isEmpty);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);

      // At the moment the catalogue download started, the cache was already
      // cleared for the new store and held no committed revision.
      expect(repo.catalogCalls, 1);
      expect(repo.metadataAtCatalogRequest!.storeId, 'store-2');
      expect(repo.metadataAtCatalogRequest!.catalogRevision, isNull);

      final products = await cacheDb.select(cacheDb.products).get();
      expect(products.map((p) => p.id), contains('p-new'));
    });

    test(
      'a restart of a multi-store account keeps the store it holds',
      () async {
        final cache = SyncCache(cacheDb);
        await cache.applyCatalog(
          CatalogSnapshot(
            storeId: 'store-2',
            revision: 3,
            products: [_catalogProduct('p-kept')],
          ),
          'store-2',
        );

        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(initialUid: 'uid-1'),
            ),
            apiClientProvider.overrideWithValue(
              bootstrapWith(
                stores: [store('store-1', 'One'), store('store-2', 'Two')],
              ),
            ),
            appDatabaseProvider.overrideWithValue(cacheDb),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await _settle();

        final state = container.read(sessionControllerProvider);
        expect(state, isA<SessionReady>());
        expect((state as SessionReady).selectedStore.storeId, 'store-2');
        expect((await cache.metadata())!.catalogRevision, 3);
        final products = await cacheDb.select(cacheDb.products).get();
        expect(products.map((p) => p.id), ['p-kept']);
      },
    );

    test(
      'choosing the store the device already holds keeps its data',
      () async {
        final cache = SyncCache(cacheDb);
        await cache.applyCatalog(
          CatalogSnapshot(
            storeId: 'store-1',
            revision: 3,
            products: [_catalogProduct('p-kept')],
          ),
          'store-1',
        );

        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(initialUid: 'uid-1'),
            ),
            apiClientProvider.overrideWithValue(
              bootstrapWith(
                stores: [store('store-1', 'One'), store('store-2', 'Two')],
              ),
            ),
            appDatabaseProvider.overrideWithValue(cacheDb),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(sessionControllerProvider.notifier);
        await _settle();
        await controller.selectStore('store-1');

        expect((await cache.metadata())!.catalogRevision, 3);
        expect(await cacheDb.select(cacheDb.products).get(), hasLength(1));
      },
    );

    test(
      'sign-out clears every store-owned table and the sync metadata',
      () async {
        final cache = SyncCache(cacheDb);
        await cache.applyCatalog(
          CatalogSnapshot(
            storeId: 'store-1',
            revision: 1,
            products: [_catalogProduct('p1')],
          ),
          'store-1',
        );
        await cache.applyEmbeddings(
          const EmbeddingSnapshot(
            storeId: 'store-1',
            revision: 1,
            modelId: 'm1',
            dimension: 2,
            encoding: EmbeddingEncoding.float32LeBase64,
            items: [],
          ),
          'store-1',
        );
        await cacheDb
            .into(cacheDb.customers)
            .insert(
              CustomersCompanion.insert(
                id: 'c1',
                phoneNumber: '+919800000000',
                displayName: 'Customer',
                createdAt: DateTime.utc(2026, 1, 1),
                updatedAt: DateTime.utc(2026, 1, 1),
              ),
            );
        await cacheDb
            .into(cacheDb.bills)
            .insert(
              BillsCompanion.insert(
                id: 'b1',
                number: const Value(1),
                status: 'draft',
                createdAt: DateTime.utc(2026, 1, 1),
                updatedAt: DateTime.utc(2026, 1, 1),
              ),
            );
        await OfflineSessionStore(cacheDb, SyncCache(cacheDb)).cache(
          _cachedAuthorization(
            validatedAt: offlineBase,
            validUntil: offlineBase.add(const Duration(hours: 24)),
          ),
        );

        final authGateway = FakeAuthGateway(initialUid: 'uid-1');
        final apiClient = bootstrapWith(stores: [store('store-1', 'One')]);
        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            apiClientProvider.overrideWithValue(apiClient),
            appDatabaseProvider.overrideWithValue(cacheDb),
          ],
        );
        addTearDown(container.dispose);

        final controller = container.read(sessionControllerProvider.notifier);
        await _settle();
        expect(container.read(sessionControllerProvider), isA<SessionReady>());

        await controller.signOut();

        expect(
          container.read(sessionControllerProvider),
          isA<SessionSignedOut>(),
        );
        expect(await cacheDb.select(cacheDb.products).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.sellingOptions).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.stockTransactions).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.bills).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.billLines).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.customers).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.billSettlements).get(), isEmpty);
        expect(
          await cacheDb.select(cacheDb.storePaymentProfiles).get(),
          isEmpty,
        );
        expect(await cacheDb.select(cacheDb.productEmbeddings).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.syncMetadata).get(), isEmpty);
        expect(await cacheDb.select(cacheDb.offlineSessions).get(), isEmpty);
        expect(
          await cacheDb.select(cacheDb.draftOutboxOperations).get(),
          isEmpty,
        );
      },
    );
  });

  group('Offline session fallback', () {
    FakeApiClient failingBootstrap() => FakeApiClient(
      postHandler: (path, body, key) async {
        throw const NetworkUnavailableException();
      },
    );

    FakeApiClient successfulBootstrap({
      required String uid,
      required DateTime validatedAt,
      required DateTime validUntil,
    }) => FakeApiClient(
      postHandler: (path, body, key) async {
        if (path != '/api/v1/auth/bootstrap') throw UnimplementedError();
        return {
          'user': {
            'id': 'user-1',
            'firebase_uid': uid,
            'phone_number': '+919876543210',
            'display_name': 'Owner Person',
            'is_active': true,
            'created_at': offlineBase.toIso8601String(),
            'updated_at': offlineBase.toIso8601String(),
          },
          'stores': [
            {
              'store_id': 'store-1',
              'store_name': 'Cached Store',
              'is_owner': true,
              'roles': <String>[],
              'permissions': ['billing.create'],
              'membership_status': 'active',
              'membership_version': 1,
              'created_at': offlineBase.toIso8601String(),
            },
          ],
          'pending_access_requests': <Map<String, dynamic>>[],
          'is_new_user': false,
          'validated_at': validatedAt.toIso8601String(),
          'offline_valid_until': validUntil.toIso8601String(),
        };
      },
    );

    Future<void> cacheSession({
      String firebaseUid = 'uid-1',
      String membershipStatus = 'active',
      required DateTime validatedAt,
      required DateTime validUntil,
    }) => OfflineSessionStore(cacheDb, SyncCache(cacheDb)).cache(
      _cachedAuthorization(
        firebaseUid: firebaseUid,
        membershipStatus: membershipStatus,
        validatedAt: validatedAt,
        validUntil: validUntil,
      ),
    );

    test(
      'a successful bootstrap caches the selected membership window',
      () async {
        final validatedAt = offlineBase;
        final validUntil = offlineBase.add(const Duration(hours: 24));
        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(initialUid: 'uid-1'),
            ),
            apiClientProvider.overrideWithValue(
              successfulBootstrap(
                uid: 'uid-1',
                validatedAt: validatedAt,
                validUntil: validUntil,
              ),
            ),
            appDatabaseProvider.overrideWithValue(cacheDb),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(container.read(sessionControllerProvider), isA<SessionReady>());
        final rows = await cacheDb.select(cacheDb.offlineSessions).get();
        expect(rows, hasLength(1));
        expect(rows.single.firebaseUid, 'uid-1');
        expect(rows.single.userId, 'user-1');
        expect(rows.single.storeId, 'store-1');
        expect(rows.single.validatedAt.toUtc(), validatedAt);
        expect(rows.single.offlineValidUntil.toUtc(), validUntil);
      },
    );

    test(
      'a writable cached session opens at once while bootstrap confirms it',
      () async {
        final validUntil = offlineBase.add(const Duration(hours: 24));
        await cacheSession(validatedAt: offlineBase, validUntil: validUntil);
        final answer = Completer<void>();
        final confirming = successfulBootstrap(
          uid: 'uid-1',
          validatedAt: offlineBase,
          validUntil: validUntil,
        );
        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(initialUid: 'uid-1'),
            ),
            apiClientProvider.overrideWithValue(
              FakeApiClient(
                postHandler: (path, body, key) async {
                  await answer.future;
                  return confirming.postHandler!(path, body, key);
                },
              ),
            ),
            appDatabaseProvider.overrideWithValue(cacheDb),
            syncNowProvider.overrideWithValue(() => offlineBase),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // Ready before the server has answered.
        final opened = container.read(sessionControllerProvider);
        expect(opened, isA<SessionReady>());
        expect((opened as SessionReady).offlineAccess, OfflineAccess.writable);

        answer.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(container.read(sessionControllerProvider), isA<SessionReady>());
      },
    );

    test('an expired cached session waits for the server', () async {
      final validUntil = offlineBase.add(const Duration(hours: 24));
      await cacheSession(validatedAt: offlineBase, validUntil: validUntil);
      final answer = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(
            FakeApiClient(
              postHandler: (path, body, key) async {
                await answer.future;
                throw const NetworkUnavailableException();
              },
            ),
          ),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncNowProvider.overrideWithValue(() => validUntil),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(sessionControllerProvider),
        isA<SessionInitializing>(),
      );
      answer.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // Unreachable server: the expired window opens read-only.
      expect(
        (container.read(
          sessionControllerProvider,
        ) as SessionReady).offlineAccess,
        OfflineAccess.readOnlyExpired,
      );
    });

    for (final (name, failure) in <(String, Object)>[
      ('a token that cannot refresh', StateError('token unavailable')),
      ('a server fault', const UnexpectedServerException('boom')),
    ]) {
      test('$name keeps the cached session open', () async {
        final validUntil = offlineBase.add(const Duration(hours: 24));
        await cacheSession(validatedAt: offlineBase, validUntil: validUntil);
        final container = ProviderContainer(
          overrides: [
            authGatewayProvider.overrideWithValue(
              FakeAuthGateway(initialUid: 'uid-1'),
            ),
            apiClientProvider.overrideWithValue(
              FakeApiClient(
                postHandler: (path, body, key) async => throw failure,
              ),
            ),
            appDatabaseProvider.overrideWithValue(cacheDb),
            syncNowProvider.overrideWithValue(() => offlineBase),
          ],
        );
        addTearDown(container.dispose);

        container.read(sessionControllerProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final state = container.read(sessionControllerProvider);
        expect(state, isA<SessionReady>());
        expect((state as SessionReady).offlineAccess, OfflineAccess.writable);
      });
    }

    test('a network failure restores the cached editable session', () async {
      final validUntil = offlineBase.add(const Duration(hours: 24));
      await cacheSession(validatedAt: offlineBase, validUntil: validUntil);
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(failingBootstrap()),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncNowProvider.overrideWithValue(
            () => validUntil.subtract(const Duration(milliseconds: 1)),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionReady>());
      final ready = state as SessionReady;
      expect(ready.offlineAccess, OfflineAccess.writable);
      expect(ready.selectedStore.storeId, 'store-1');
      expect(ready.user.displayName, 'Owner Person');
      expect(container.read(selectedStoreIdProvider), 'store-1');
    });

    test('an expired cached session is visible but read-only', () async {
      final validUntil = offlineBase.add(const Duration(hours: 24));
      await cacheSession(validatedAt: offlineBase, validUntil: validUntil);
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(failingBootstrap()),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncNowProvider.overrideWithValue(() => validUntil),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final state = container.read(sessionControllerProvider);
      expect(state, isA<SessionReady>());
      expect(
        (state as SessionReady).offlineAccess,
        OfflineAccess.readOnlyExpired,
      );
    });

    test('a different Firebase UID never restores the cache', () async {
      await cacheSession(
        firebaseUid: 'uid-other',
        validatedAt: offlineBase,
        validUntil: offlineBase.add(const Duration(hours: 24)),
      );
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(failingBootstrap()),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncNowProvider.overrideWithValue(() => offlineBase),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(sessionControllerProvider), isA<SessionError>());
    });

    test('a suspended cached membership never restores access', () async {
      await cacheSession(
        membershipStatus: 'suspended',
        validatedAt: offlineBase,
        validUntil: offlineBase.add(const Duration(hours: 24)),
      );
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(failingBootstrap()),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncNowProvider.overrideWithValue(() => offlineBase),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(sessionControllerProvider), isA<SessionError>());
    });

    test('a first sign-in never succeeds offline', () async {
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(failingBootstrap()),
          appDatabaseProvider.overrideWithValue(cacheDb),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(sessionControllerProvider), isA<SessionError>());
    });

    test('a server denial never restores cached offline access', () async {
      await cacheSession(
        validatedAt: offlineBase,
        validUntil: offlineBase.add(const Duration(hours: 24)),
      );
      final denier = FakeApiClient(
        postHandler: (path, body, key) async {
          throw const PermissionDeniedException();
        },
      );
      final container = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(
            FakeAuthGateway(initialUid: 'uid-1'),
          ),
          apiClientProvider.overrideWithValue(denier),
          appDatabaseProvider.overrideWithValue(cacheDb),
          syncNowProvider.overrideWithValue(() => offlineBase),
        ],
      );
      addTearDown(container.dispose);

      container.read(sessionControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(sessionControllerProvider), isA<SessionError>());
    });
  });

  group('sign-out always completes', () {
    late FakeAuthGateway gateway;
    late ProviderContainer container;
    late _DeleteApiClient api;

    // Mirrors the real wiring: a 401 on any request calls the session
    // controller's signOut, as ApiClient.onSessionExpired does.
    void setUpWith(Future<dynamic> Function(ProviderContainer) onDelete) {
      gateway = FakeAuthGateway();
      late ProviderContainer c;
      api = _DeleteApiClient(() => onDelete(c));
      c = ProviderContainer(
        overrides: [
          authGatewayProvider.overrideWithValue(gateway),
          apiClientProvider.overrideWithValue(api),
          appDatabaseProvider.overrideWithValue(cacheDb),
          pushTokenSourceProvider.overrideWithValue(_NoPushSource()),
        ],
      );
      container = c;
      addTearDown(c.dispose);
    }

    Future<dynamic> answers401(ProviderContainer c) async {
      unawaited(c.read(sessionControllerProvider.notifier).signOut());
      throw const AuthRequiredException();
    }

    test('a 401 on the push-token DELETE does not loop', () async {
      setUpWith(answers401);
      await container.read(sessionControllerProvider.notifier).signOut();
      expect(gateway.signOutCalls, 1);
      // Let the auth-state listener finish before the container is disposed.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(api.deletes, 1);
    });

    test('a hung push-token DELETE does not stall sign-out', () async {
      setUpWith((_) => Completer<dynamic>().future);
      await container
          .read(sessionControllerProvider.notifier)
          .signOut()
          .timeout(const Duration(seconds: 6));
      expect(gateway.signOutCalls, 1);
      // Let the auth-state listener finish before the container is disposed.
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });

    test('deleteAccount signs out once when the DELETE answers 401', () async {
      setUpWith(answers401);
      // deleteAccount's own account DELETE goes through the same client.
      await container
          .read(sessionControllerProvider.notifier)
          .deleteAccount()
          .catchError((Object _) {});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(gateway.signOutCalls, 1);
    });

    test('deleteAccount completes when the DELETE never answers', () async {
      var first = true;
      setUpWith((_) {
        if (first) {
          first = false;
          return Future<dynamic>.value(null); // the account DELETE succeeds
        }
        return Completer<dynamic>().future; // the push-token DELETE hangs
      });
      await container
          .read(sessionControllerProvider.notifier)
          .deleteAccount()
          .timeout(const Duration(seconds: 6));
      expect(gateway.signOutCalls, 1);
      // Let the auth-state listener finish before the container is disposed.
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
  });
}
