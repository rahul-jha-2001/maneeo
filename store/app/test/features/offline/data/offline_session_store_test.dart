import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/offline/data/device_identity_store.dart';
import 'package:maneeo/features/offline/data/offline_session_store.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/sync/data/sync_cache.dart';

final DateTime base = DateTime.utc(2026, 6, 1, 12);

OfflineAuthorization authorization({
  String storeId = 'store-1',
  String firebaseUid = 'uid-1',
  String membershipStatus = 'active',
  StockPolicy stockPolicy = StockPolicy.warn,
  DateTime? validatedAt,
  DateTime? validUntil,
}) {
  return OfflineAuthorization(
    user: UserProfile(
      id: 'user-1',
      firebaseUid: firebaseUid,
      phoneNumber: '9999999999',
      displayName: 'Asha',
      isActive: true,
      createdAt: base,
      updatedAt: base,
    ),
    membership: StoreMembershipSummary(
      storeId: storeId,
      storeName: 'Shop',
      isOwner: false,
      roles: const {'cashier'},
      permissions: const {'billing.create', 'billing.update'},
      membershipStatus: membershipStatus,
      membershipVersion: 1,
      createdAt: base,
      stockPolicy: stockPolicy,
    ),
    validatedAt: validatedAt ?? base,
    validUntil: validUntil ?? base.add(const Duration(hours: 24)),
  );
}

void main() {
  late AppDatabase database;
  late SyncCache cache;
  late OfflineSessionStore store;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    cache = SyncCache(database);
    store = OfflineSessionStore(database, cache);
  });

  tearDown(() => database.close());

  test('cache round-trips the selected authorization', () async {
    await store.cache(
      authorization(
        stockPolicy: StockPolicy.block,
        validatedAt: base,
        validUntil: base.add(const Duration(hours: 24)),
      ),
    );

    final cached = await store.read();
    expect(cached, isNotNull);
    expect(cached!.firebaseUid, 'uid-1');
    expect(cached.userId, 'user-1');
    expect(cached.storeId, 'store-1');
    expect(cached.membership.membershipStatus, 'active');
    expect(cached.membership.stockPolicy, StockPolicy.block);
    expect(cached.membership.permissions, {'billing.create', 'billing.update'});
    expect(cached.validatedAt.toUtc(), base);
    expect(cached.validUntil.toUtc(), base.add(const Duration(hours: 24)));

    // Re-caching replaces the singleton rather than appending.
    await store.cache(
      authorization(storeId: 'store-2', stockPolicy: StockPolicy.allow),
    );
    expect(await database.select(database.offlineSessions).get(), hasLength(1));
    final secondCached = await store.read();
    expect(secondCached!.storeId, 'store-2');
    expect(secondCached.membership.stockPolicy, StockPolicy.allow);
  });

  test(
    'the boundary is exclusive: writes expire exactly at validUntil',
    () async {
      final validUntil = base.add(const Duration(hours: 24));
      await store.cache(authorization(validUntil: validUntil));

      Future<OfflineAccess> at(DateTime now) =>
          store.evaluate(firebaseUid: 'uid-1', storeId: 'store-1', now: now);

      expect(
        await at(validUntil.subtract(const Duration(milliseconds: 1))),
        OfflineAccess.writable,
      );
      expect(await at(validUntil), OfflineAccess.readOnlyExpired);
      expect(
        await at(validUntil.add(const Duration(milliseconds: 1))),
        OfflineAccess.readOnlyExpired,
      );
    },
  );

  test('a missing, mismatched, or inactive session is unavailable', () async {
    Future<OfflineAccess> evaluate({
      String? firebaseUid = 'uid-1',
      String? storeId = 'store-1',
      DateTime? now,
    }) => store.evaluate(
      firebaseUid: firebaseUid,
      storeId: storeId,
      now: now ?? base,
    );

    expect(await evaluate(), OfflineAccess.unavailable);

    await store.cache(authorization());
    expect(await evaluate(firebaseUid: 'other'), OfflineAccess.unavailable);
    expect(await evaluate(storeId: 'other'), OfflineAccess.unavailable);
    expect(await evaluate(firebaseUid: null), OfflineAccess.unavailable);
    expect(await evaluate(storeId: null), OfflineAccess.unavailable);

    await store.cache(authorization(membershipStatus: 'suspended'));
    expect(await evaluate(), OfflineAccess.unavailable);
  });

  test('a future validation timestamp cannot grant access', () async {
    await store.cache(
      authorization(
        validatedAt: base.add(const Duration(minutes: 5)),
        validUntil: base.add(const Duration(hours: 24)),
      ),
    );

    expect(
      await store.evaluate(firebaseUid: 'uid-1', storeId: 'store-1', now: base),
      OfflineAccess.unavailable,
    );
  });

  Future<void> seedStoreOwnedData() async {
    await DeviceIdentityStore(database).getOrCreate();
    await store.cache(authorization());
    await database
        .into(database.products)
        .insert(
          ProductsCompanion.insert(
            id: 'p-1',
            name: 'Rice',
            costPricePaise: 100,
            defaultSellingPricePaise: 200,
            baseUnit: 'kg',
            createdAt: base,
            updatedAt: base,
          ),
        );
    await database
        .into(database.customers)
        .insert(
          CustomersCompanion.insert(
            id: 'c-1',
            storeId: const Value('store-1'),
            phoneNumber: '9999999999',
            displayName: 'Asha',
            createdAt: base,
            updatedAt: base,
          ),
        );
    await database
        .into(database.bills)
        .insert(
          BillsCompanion.insert(
            id: 'b-1',
            storeId: const Value('store-1'),
            status: 'draft',
            createdAt: base,
            updatedAt: base,
          ),
        );
    await database
        .into(database.draftOutboxOperations)
        .insert(
          DraftOutboxOperationsCompanion.insert(
            operationId: 'op-1',
            storeId: 'store-1',
            billId: 'b-1',
            deviceId: 'device-1',
            deviceSequence: 1,
            operationType: 'create',
            payloadJson: '{}',
            requestHash: 'hash',
            occurredAt: base,
          ),
        );
  }

  test(
    'clearForStoreChange erases store data and session, keeping identity',
    () async {
      await seedStoreOwnedData();

      await store.clearForStoreChange('store-2');

      expect(await store.read(), isNull);
      expect(await database.select(database.offlineSessions).get(), isEmpty);
      expect(await database.select(database.bills).get(), isEmpty);
      expect(await database.select(database.customers).get(), isEmpty);
      expect(await database.select(database.products).get(), isEmpty);
      expect(
        await database.select(database.draftOutboxOperations).get(),
        isEmpty,
      );

      // The installation identity survives the store transition.
      expect(
        await database.select(database.deviceIdentities).get(),
        hasLength(1),
      );

      // The cache is stamped for the new store with no committed revision.
      final metadata = await cache.metadata();
      expect(metadata!.storeId, 'store-2');
      expect(metadata.catalogRevision, isNull);
    },
  );

  test(
    'clearForSignOut erases everything but the installation identity',
    () async {
      await seedStoreOwnedData();

      await store.clearForSignOut();

      expect(await store.read(), isNull);
      expect(await database.select(database.offlineSessions).get(), isEmpty);
      expect(await database.select(database.bills).get(), isEmpty);
      expect(await database.select(database.products).get(), isEmpty);
      expect(await database.select(database.syncMetadata).get(), isEmpty);
      expect(
        await database.select(database.deviceIdentities).get(),
        hasLength(1),
      );
    },
  );
}
