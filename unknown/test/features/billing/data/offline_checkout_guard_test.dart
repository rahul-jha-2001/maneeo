import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/local_first_billing_repository.dart';
import 'package:unknown/features/billing/data/remote_billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/offline/application/offline_providers.dart';
import 'package:unknown/features/offline/data/device_identity_store.dart';
import 'package:unknown/features/offline/data/draft_outbox_store.dart';
import 'package:unknown/features/offline/data/draft_sync_repository.dart';
import 'package:unknown/features/offline/data/offline_session_store.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:unknown/features/sync/application/sync_controller.dart';
import 'package:unknown/features/sync/application/sync_providers.dart';
import 'package:unknown/features/sync/data/sync_cache.dart';

final DateTime testNow = DateTime.utc(2026, 6, 1, 12);
const String storeId = 'store-A';

OfflineAuthorization buildAuthorization({
  String userId = 'user-1',
  DateTime? validatedAt,
  DateTime? validUntil,
}) {
  final at = validatedAt ?? testNow;
  return OfflineAuthorization(
    user: UserProfile(
      id: userId,
      firebaseUid: 'fb-1',
      phoneNumber: '9999999999',
      displayName: 'Asha',
      isActive: true,
      createdAt: testNow,
      updatedAt: testNow,
    ),
    membership: StoreMembershipSummary(
      storeId: storeId,
      storeName: 'Shop',
      isOwner: false,
      roles: const {'cashier'},
      permissions: const {'billing.create', 'billing.update', 'billing.cancel'},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: testNow,
    ),
    validatedAt: at,
    validUntil: validUntil ?? at.add(const Duration(hours: 24)),
  );
}

Product product() => Product(
  id: 'p-rice',
  name: 'Rice',
  costPricePaise: 500,
  defaultSellingPricePaise: 1000,
  baseUnit: BaseUnit.gram,
  stockBaseQuantity: 100,
  sellingOptions: [option()],
  createdAt: testNow,
  updatedAt: testNow,
);

SellingOption option() => const SellingOption(
  id: 'opt-standard',
  productId: 'p-rice',
  label: 'Standard',
  baseUnitsPerInputUnit: 1,
  pricePaise: 1000,
  pricedBaseQuantity: 1,
  sortOrder: 0,
  kind: SellingOptionKind.measured,
  isActive: true,
);

Future<void> seedCatalog(AppDatabase database) async {
  await database
      .into(database.products)
      .insert(
        ProductsCompanion.insert(
          id: 'p-rice',
          name: 'Rice',
          costPricePaise: 500,
          defaultSellingPricePaise: 1000,
          baseUnit: 'gram',
          createdAt: testNow,
          updatedAt: testNow,
        ),
      );
  await database
      .into(database.sellingOptions)
      .insert(
        SellingOptionsCompanion.insert(
          id: 'opt-standard',
          productId: 'p-rice',
          label: 'Standard',
          baseUnitsPerInputUnit: 1,
          pricePaise: 1000,
          pricedBaseQuantity: 1,
          sortOrder: 0,
        ),
      );
}

/// Bundles the repository under test with the stores a test needs to simulate
/// the coordinator's acknowledgements.
final class GuardFixture {
  GuardFixture({
    required this.repository,
    required this.outbox,
    required this.identity,
    required this.session,
    required this.database,
  });

  final LocalFirstBillingRepository repository;
  final DraftOutboxStore outbox;
  final DeviceIdentityStore identity;
  final OfflineSessionStore session;
  final AppDatabase database;

  Future<List<DraftOutboxOperationRow>> operations() =>
      database.select(database.draftOutboxOperations).get();

  Future<Bill> reload(String billId) async =>
      (await repository.getById(billId))!;

  /// Simulates the coordinator acknowledging the create operation and the
  /// server allocating [number].
  Future<Bill> acknowledgeCreate(
    String billId, {
    int? number = 42,
    int serverVersion = 1,
  }) async {
    final rows = await operations();
    final rowsForBill = rows.where((row) => row.billId == billId).toList();
    await outbox.applyAcknowledgement(
      operation: rowsForBill.first,
      serverVersion: serverVersion,
      number: number,
      now: testNow,
    );
    return reload(billId);
  }
}

Future<GuardFixture> buildGuard(
  AppDatabase database,
  BillingRepository remote, {
  CheckoutSynchronizer? synchronizeForCheckout,
  OfflineAuthorization? authorization,
}) async {
  final identity = DeviceIdentityStore(database, now: () => testNow);
  final outbox = DraftOutboxStore(database, identity, now: () => testNow);
  final session = OfflineSessionStore(
    database,
    SyncCache(database, now: () => testNow),
  );
  await session.cache(authorization ?? buildAuthorization());
  final repository = LocalFirstBillingRepository(
    database,
    outbox,
    session,
    remote,
    deviceIdentityStore: identity,
    synchronizeForCheckout: synchronizeForCheckout,
    currentStoreId: () => storeId,
    currentFirebaseUid: () => 'fb-1',
    now: () => testNow,
  );
  return GuardFixture(
    repository: repository,
    outbox: outbox,
    identity: identity,
    session: session,
    database: database,
  );
}

/// Records the checkout arguments the local-first repository forwards.
final class _RecordingRemote
    with BillingRepositoryDraftWatch
    implements DraftOwnedCheckoutRepository {
  int checkoutCalls = 0;
  int checkoutOwnedCalls = 0;
  String? lastDeviceId;
  int? lastDraftSequence;
  int? lastBillVersion;
  String? lastIdempotencyKey;
  Object? checkoutError;

  @override
  Future<Bill> checkoutOwnedDraft({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
    required String? deviceId,
    required int? draftSequence,
  }) async {
    checkoutCalls++;
    checkoutOwnedCalls++;
    lastDeviceId = deviceId;
    lastDraftSequence = draftSequence;
    lastBillVersion = billVersion;
    lastIdempotencyKey = idempotencyKey;
    final error = checkoutError;
    if (error != null) throw error;
    return Bill(
      id: billId,
      number: 42,
      status: BillStatus.completed,
      serverVersion: billVersion + 1,
      lines: const [],
      createdAt: testNow,
      updatedAt: testNow,
      completedAt: testNow,
    );
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    checkoutCalls++;
    lastBillVersion = billVersion;
    lastIdempotencyKey = idempotencyKey;
    final error = checkoutError;
    if (error != null) throw error;
    return Bill(
      id: billId,
      number: 42,
      status: BillStatus.completed,
      serverVersion: billVersion + 1,
      lines: const [],
      createdAt: testNow,
      updatedAt: testNow,
      completedAt: testNow,
    );
  }

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async => const BillPage(items: []);

  @override
  Future<Bill?> getById(String billId) async => null;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      const BillPage(items: []);

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async =>
      throw const NetworkUnavailableException();

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) async => throw const NetworkUnavailableException();

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async => throw const NetworkUnavailableException();

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async => throw const NetworkUnavailableException();

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) async => throw const NetworkUnavailableException();

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) async => throw const NetworkUnavailableException();
}

/// A sync controller that records nothing, so a checkout drain's reference-data
/// refresh is a no-op in this suite.
final class _NoopSyncController extends SyncController {
  @override
  SyncState build() => const SyncState();

  @override
  Future<void> checkAndRefresh({required SyncReason reason}) async {}
}

void main() {
  late AppDatabase database;
  late _RecordingRemote remote;
  late GuardFixture fixture;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await seedCatalog(database);
    remote = _RecordingRemote();
  });

  tearDown(() => database.close());

  Future<String> createDraft() async {
    final created = await fixture.repository.createDraft(idempotencyKey: 'k1');
    return created.id;
  }

  /// Builds a repository whose checkout preflight runs the real
  /// [DraftSyncController.synchronizeForCheckout] drain through a Riverpod
  /// container and a mocked draft-sync endpoint.
  Future<GuardFixture> buildDrainGuard({
    required Future<http.Response> Function(http.Request request) onPush,
  }) async {
    final identity = DeviceIdentityStore(database, now: () => testNow);
    final outbox = DraftOutboxStore(database, identity, now: () => testNow);
    final session = OfflineSessionStore(
      database,
      SyncCache(database, now: () => testNow),
    );
    await session.cache(buildAuthorization());
    final client = ApiClient(
      config: const AppConfig(apiBaseUrl: 'http://test-server:8000'),
      httpClient: MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/bills/draft-sync') {
          return onPush(request);
        }
        if (request.method == 'GET' && request.url.path == '/api/v1/bills') {
          return http.Response(
            jsonEncode({'items': <Object>[], 'next_cursor': null}),
            200,
          );
        }
        return http.Response(jsonEncode({'detail': 'not found'}), 404);
      }),
      tokenProvider: ({forceRefresh = false}) async => 'token',
      storeIdProvider: () => storeId,
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        draftOutboxStoreProvider.overrideWithValue(outbox),
        apiClientProvider.overrideWithValue(client),
        syncNowProvider.overrideWithValue(() => testNow),
        draftSyncAuthorizationProvider.overrideWithValue(
          () async => buildAuthorization(),
        ),
        syncControllerProvider.overrideWith(_NoopSyncController.new),
      ],
    );
    addTearDown(container.dispose);
    container.read(selectedStoreIdProvider.notifier).setStoreId(storeId);
    final repository = LocalFirstBillingRepository(
      database,
      outbox,
      session,
      remote,
      deviceIdentityStore: identity,
      synchronizeForCheckout: (billId) => container
          .read(draftSyncControllerProvider.notifier)
          .synchronizeForCheckout(billId),
      currentStoreId: () => storeId,
      currentFirebaseUid: () => 'fb-1',
      now: () => testNow,
    );
    return GuardFixture(
      repository: repository,
      outbox: outbox,
      identity: identity,
      session: session,
      database: database,
    );
  }

  group('checkout is refused locally without any HTTP call', () {
    test('while the draft still has a pending operation', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 1,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(remote.checkoutCalls, 0);
      expect((await fixture.reload(billId)).status, BillStatus.draft);
    });

    test('when the preflight synchronization fails', () async {
      var syncCalls = 0;
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async {
          syncCalls++;
          return false;
        },
      );
      final billId = await createDraft();
      await fixture.acknowledgeCreate(billId);

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 2,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(syncCalls, 1);
      expect(remote.checkoutCalls, 0);
    });

    test('while the draft has only a device-local number', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      // Acknowledged without a server number: the bill is `synced` but still
      // has no human number, so payment must wait.
      await fixture.acknowledgeCreate(billId, number: null);
      final bill = await fixture.reload(billId);
      expect(bill.syncState, DraftSyncState.synced);
      expect(bill.number, isNull);

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 2,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(remote.checkoutCalls, 0);
    });

    test('while a newer local edit is still unacknowledged', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      final synced = await fixture.acknowledgeCreate(billId);
      await fixture.repository.addLine(
        AddBillLine(
          billId: billId,
          product: product(),
          sellingOption: option(),
          baseQuantity: 2,
        ),
        billVersion: synced.version,
        idempotencyKey: 'k2',
      );

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 3,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(remote.checkoutCalls, 0);
    });

    test('while an operation is in flight (sending)', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      final synced = await fixture.acknowledgeCreate(billId);
      await fixture.repository.addLine(
        AddBillLine(
          billId: billId,
          product: product(),
          sellingOption: option(),
          baseQuantity: 2,
        ),
        billVersion: synced.version,
        idempotencyKey: 'k2',
      );
      final added = (await fixture.operations()).singleWhere(
        (row) => row.operationType == 'add_line',
      );
      await fixture.outbox.markSending([added.operationId]);

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 3,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(remote.checkoutCalls, 0);
    });

    test('while an operation is blocked', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      final synced = await fixture.acknowledgeCreate(billId);
      await fixture.repository.addLine(
        AddBillLine(
          billId: billId,
          product: product(),
          sellingOption: option(),
          baseQuantity: 2,
        ),
        billVersion: synced.version,
        idempotencyKey: 'k2',
      );
      final added = (await fixture.operations()).singleWhere(
        (row) => row.operationType == 'add_line',
      );
      await fixture.outbox.applySyncBlock(
        operation: added,
        errorCode: 'product_inactive',
        errorMessage: 'Rice is no longer sellable.',
      );

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 3,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(remote.checkoutCalls, 0);
    });

    test('when the cached authorization window has expired', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      await fixture.acknowledgeCreate(billId);
      await fixture.session.cache(
        buildAuthorization(
          validatedAt: testNow.subtract(const Duration(hours: 25)),
          validUntil: testNow.subtract(const Duration(hours: 1)),
        ),
      );

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 2,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftNotSynchronizedException>()),
      );
      expect(remote.checkoutCalls, 0);
    });

    test('the same user may check out from another installation', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      await fixture.acknowledgeCreate(billId);
      await (fixture.database.update(fixture.database.bills)
            ..where((table) => table.id.equals(billId)))
          .write(const BillsCompanion(ownerDeviceId: Value('other-device')));

      await fixture.repository.checkout(
        billId: billId,
        billVersion: 2,
        request: const CashCheckoutRequest(amountTenderedPaise: 0),
        idempotencyKey: 'checkout-1',
      );
      expect(remote.checkoutCalls, 1);
    });

    test('a different user may not check out the draft', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
        authorization: buildAuthorization(userId: 'user-2'),
      );
      final billId = await createDraft();
      await fixture.acknowledgeCreate(billId);
      await (fixture.database.update(fixture.database.bills)
            ..where((table) => table.id.equals(billId)))
          .write(const BillsCompanion(creatorUserId: Value('user-1')));

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: 2,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-1',
        ),
        throwsA(isA<DraftOwnedByAnotherUserException>()),
      );
      expect(remote.checkoutCalls, 0);
    });
  });

  group('synchronized checkout', () {
    test('forwards the device, sequence and version after sync', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      final synced = await fixture.acknowledgeCreate(billId);

      final completed = await fixture.repository.checkout(
        billId: billId,
        billVersion: synced.version,
        request: const CashCheckoutRequest(amountTenderedPaise: 5000),
        idempotencyKey: 'checkout-stable',
      );

      expect(remote.checkoutCalls, 1);
      expect(remote.checkoutOwnedCalls, 1);
      expect(remote.lastBillVersion, synced.serverVersion);
      expect(remote.lastIdempotencyKey, 'checkout-stable');
      expect(
        remote.lastDeviceId,
        (await fixture.identity.getOrCreate()).deviceId,
      );
      expect(remote.lastDraftSequence, synced.lastDeviceSequence);
      expect(completed.status, BillStatus.completed);
    });

    test('an uncertain response keeps the draft and the stable key', () async {
      fixture = await buildGuard(
        database,
        remote,
        synchronizeForCheckout: (_) async => true,
      );
      final billId = await createDraft();
      final synced = await fixture.acknowledgeCreate(billId);
      remote.checkoutError = const NetworkUnavailableException('Lost response');

      await expectLater(
        fixture.repository.checkout(
          billId: billId,
          billVersion: synced.version,
          request: const CashCheckoutRequest(amountTenderedPaise: 5000),
          idempotencyKey: 'checkout-stable',
        ),
        throwsA(isA<NetworkUnavailableException>()),
      );
      // Not treated as completed: the draft survives the lost response.
      final after = await fixture.reload(billId);
      expect(after.status, BillStatus.draft);
      expect(after.number, 42);
      expect(after.syncState, DraftSyncState.synced);

      // The retry reuses the exact same idempotency key.
      remote.checkoutError = null;
      await fixture.repository.checkout(
        billId: billId,
        billVersion: synced.version,
        request: const CashCheckoutRequest(amountTenderedPaise: 5000),
        idempotencyKey: 'checkout-stable',
      );
      expect(remote.lastIdempotencyKey, 'checkout-stable');
    });
  });

  test('the remote adapter sends the ownership guard headers', () async {
    final requests = <http.Request>[];
    String? responseBillId;
    final mockClient = MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({
          'id': responseBillId ?? 'b-1',
          'number': 42,
          'status': 'completed',
          'version': 7,
          'created_at': '2026-06-01T12:00:00Z',
          'updated_at': '2026-06-01T12:05:00Z',
          'completed_at': '2026-06-01T12:05:00Z',
          'lines': [],
        }),
        200,
      );
    });
    final apiClient = ApiClient(
      config: const AppConfig(apiBaseUrl: 'http://test-server:8000'),
      httpClient: mockClient,
      tokenProvider: ({forceRefresh = false}) async => 'token',
      storeIdProvider: () => storeId,
    );
    final remoteRepo = RemoteBillingRepository(apiClient: apiClient);
    fixture = await buildGuard(
      database,
      remoteRepo,
      synchronizeForCheckout: (_) async => true,
    );

    final billId = await createDraft();
    final synced = await fixture.acknowledgeCreate(billId);
    responseBillId = billId;

    await fixture.repository.checkout(
      billId: billId,
      billVersion: synced.version,
      request: const CashCheckoutRequest(amountTenderedPaise: 5000),
      idempotencyKey: 'checkout-headers',
    );

    final request = requests.single;
    expect(request.url.path, '/api/v1/bills/$billId/checkout');
    expect(request.headers['If-Match'], synced.serverVersion.toString());
    expect(request.headers['Idempotency-Key'], 'checkout-headers');
    expect(
      request.headers['X-Device-ID'],
      (await fixture.identity.getOrCreate()).deviceId,
    );
    expect(
      request.headers['X-Draft-Sequence'],
      synced.lastDeviceSequence.toString(),
    );
  });

  group('checkout drains the target bill before remote checkout', () {
    test(
      'never calls remote checkout while the target bill has outstanding work',
      () async {
        var targetId = '';
        var nextNumber = 100;
        final numbers = <String, int>{};
        final drain = await buildDrainGuard(
          onPush: (request) async {
            final sent =
                (jsonDecode(request.body) as Map<String, dynamic>)['operations']
                    as List;
            return http.Response(
              jsonEncode({
                'results': [
                  // Every preceding bill is acknowledged; the target is not.
                  for (final raw in sent.cast<Map<String, dynamic>>())
                    if (raw['bill_id'] != targetId)
                      {
                        'operation_id': raw['operation_id'],
                        'status': 'applied',
                        'bill_id': raw['bill_id'],
                        'server_version': 1,
                        'number': numbers.putIfAbsent(
                          raw['bill_id'] as String,
                          () => nextNumber++,
                        ),
                      },
                ],
              }),
              200,
            );
          },
        );
        for (var i = 0; i < 101; i++) {
          await drain.repository.createDraft(idempotencyKey: 'pre-$i');
        }
        targetId = (await drain.repository.createDraft(
          idempotencyKey: 'target',
        )).id;

        await expectLater(
          drain.repository.checkout(
            billId: targetId,
            billVersion: 1,
            request: const CashCheckoutRequest(amountTenderedPaise: 0),
            idempotencyKey: 'checkout-drain',
          ),
          throwsA(isA<DraftNotSynchronizedException>()),
        );
        expect(remote.checkoutCalls, 0);
      },
    );

    test(
      'drains multiple ordered batches then calls remote checkout once',
      () async {
        var nextNumber = 100;
        final numbers = <String, int>{};
        final drain = await buildDrainGuard(
          onPush: (request) async {
            final sent =
                (jsonDecode(request.body) as Map<String, dynamic>)['operations']
                    as List;
            return http.Response(
              jsonEncode({
                'results': [
                  for (final raw in sent.cast<Map<String, dynamic>>())
                    {
                      'operation_id': raw['operation_id'],
                      'status': 'applied',
                      'bill_id': raw['bill_id'],
                      'server_version': 1,
                      'number': numbers.putIfAbsent(
                        raw['bill_id'] as String,
                        () => nextNumber++,
                      ),
                    },
                ],
              }),
              200,
            );
          },
        );
        for (var i = 0; i < 101; i++) {
          await drain.repository.createDraft(idempotencyKey: 'pre-$i');
        }
        final targetId = (await drain.repository.createDraft(
          idempotencyKey: 'target',
        )).id;
        // More than one 100-operation batch precedes the target.
        expect(
          (await drain.operations())
              .where((row) => row.billId != targetId)
              .length,
          greaterThan(DraftSyncRepository.maxBatchSize),
        );

        final completed = await drain.repository.checkout(
          billId: targetId,
          billVersion: 1,
          request: const CashCheckoutRequest(amountTenderedPaise: 0),
          idempotencyKey: 'checkout-drain',
        );

        expect(completed.status, BillStatus.completed);
        expect(remote.checkoutCalls, 1);
        expect((await drain.reload(targetId)).status, BillStatus.completed);
      },
    );
  });
}
