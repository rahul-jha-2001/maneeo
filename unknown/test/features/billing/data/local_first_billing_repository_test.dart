import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/local_first_billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/offline/data/device_identity_store.dart';
import 'package:unknown/features/offline/data/draft_outbox_store.dart';
import 'package:unknown/features/offline/data/offline_session_store.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:unknown/features/sync/data/sync_cache.dart';

final DateTime testNow = DateTime.utc(2026, 6, 1, 12);
const String storeId = 'store-A';

OfflineAuthorization authorization() {
  return OfflineAuthorization(
    user: UserProfile(
      id: 'user-1',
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
    validatedAt: testNow,
    validUntil: testNow.add(const Duration(hours: 24)),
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

Future<LocalFirstBillingRepository> buildRepository(
  AppDatabase database,
  BillingRepository remote, {
  LocalMutationCommitted? onLocalMutationCommitted,
}) async {
  final identity = DeviceIdentityStore(database, now: () => testNow);
  final outbox = DraftOutboxStore(database, identity, now: () => testNow);
  final session = OfflineSessionStore(
    database,
    SyncCache(database, now: () => testNow),
  );
  await session.cache(authorization());
  return LocalFirstBillingRepository(
    database,
    outbox,
    session,
    remote,
    deviceIdentityStore: identity,
    currentStoreId: () => storeId,
    currentFirebaseUid: () => 'fb-1',
    now: () => testNow,
    onLocalMutationCommitted: onLocalMutationCommitted,
  );
}

/// Records every post-commit signal together with the projection visible at
/// the moment the repository invoked the callback.
final class _RecordingSignals {
  final List<String> billIds = [];
  final List<Future<Bill?>> projections = [];
  late LocalFirstBillingRepository repository;

  void call(String billId) {
    billIds.add(billId);
    projections.add(repository.getById(billId));
  }

  void clear() {
    billIds.clear();
    projections.clear();
  }
}

/// An always-failing remote adapter, proving local work never touches HTTP.
final class _OfflineRemote
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  int checkoutCalls = 0;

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
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    checkoutCalls++;
    throw const NetworkUnavailableException();
  }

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

void main() {
  late AppDatabase database;
  late _OfflineRemote remote;
  late LocalFirstBillingRepository repository;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await seedCatalog(database);
    remote = _OfflineRemote();
    repository = await buildRepository(database, remote);
  });

  tearDown(() => database.close());

  Future<List<DraftOutboxOperationRow>> operations() =>
      database.select(database.draftOutboxOperations).get();

  Future<_RecordingSignals> buildRecordingRepository() async {
    final signals = _RecordingSignals();
    signals.repository = await buildRepository(
      database,
      remote,
      onLocalMutationCommitted: signals.call,
    );
    return signals;
  }

  Future<Bill> seedDraft(_RecordingSignals signals) async {
    final bill = await signals.repository.createDraft(idempotencyKey: 'seed');
    signals.clear();
    return bill;
  }

  group('local mutation signal', () {
    test(
      'create signals once after the draft projection is committed',
      () async {
        final signals = await buildRecordingRepository();

        final pending = signals.repository.createDraft(idempotencyKey: 'k1');
        expect(signals.billIds, isEmpty);

        final created = await pending;
        expect(signals.billIds, [created.id]);
        final projection = await signals.projections.single;
        expect(projection?.id, created.id);
        expect(projection?.localOrdinal, 1);
      },
    );

    test('rename signals the renamed bill after commit', () async {
      final signals = await buildRecordingRepository();
      final bill = await seedDraft(signals);

      final renamed = await signals.repository.renameDraft(
        billId: bill.id,
        billVersion: bill.version,
        displayName: 'Counter',
        idempotencyKey: 'k2',
      );

      expect(signals.billIds, [bill.id]);
      expect((await signals.projections.single)?.displayName, 'Counter');
      expect(renamed.displayName, 'Counter');
    });

    test(
      'add signals the bill after the line projection is committed',
      () async {
        final signals = await buildRecordingRepository();
        final bill = await seedDraft(signals);

        final added = await signals.repository.addLine(
          AddBillLine(
            billId: bill.id,
            product: product(),
            sellingOption: option(),
            baseQuantity: 2,
          ),
          billVersion: bill.version,
          idempotencyKey: 'k2',
        );

        expect(signals.billIds, [bill.id]);
        final projection = await signals.projections.single;
        expect(projection?.lines.single.id, added.lines.single.id);
        expect(projection?.lines.single.baseQuantity, 2);
      },
    );

    test(
      'quantity change signals after the updated projection is committed',
      () async {
        final signals = await buildRecordingRepository();
        final bill = await seedDraft(signals);
        final added = await signals.repository.addLine(
          AddBillLine(
            billId: bill.id,
            product: product(),
            sellingOption: option(),
            baseQuantity: 2,
          ),
          billVersion: bill.version,
          idempotencyKey: 'k2',
        );
        signals.clear();

        await signals.repository.updateLineQuantity(
          billId: bill.id,
          billVersion: added.version,
          lineId: added.lines.single.id,
          baseQuantity: 5,
          idempotencyKey: 'k3',
        );

        expect(signals.billIds, [bill.id]);
        expect(
          (await signals.projections.single)?.lines.single.baseQuantity,
          5,
        );
      },
    );

    test('remove signals after the line is gone from the projection', () async {
      final signals = await buildRecordingRepository();
      final bill = await seedDraft(signals);
      final added = await signals.repository.addLine(
        AddBillLine(
          billId: bill.id,
          product: product(),
          sellingOption: option(),
          baseQuantity: 2,
        ),
        billVersion: bill.version,
        idempotencyKey: 'k2',
      );
      signals.clear();

      await signals.repository.removeLine(
        billId: bill.id,
        billVersion: added.version,
        lineId: added.lines.single.id,
        idempotencyKey: 'k3',
      );

      expect(signals.billIds, [bill.id]);
      expect((await signals.projections.single)?.lines, isEmpty);
    });

    test(
      'cancel signals after the cancelled projection is committed',
      () async {
        final signals = await buildRecordingRepository();
        final bill = await seedDraft(signals);

        await signals.repository.cancelDraft(
          billId: bill.id,
          billVersion: bill.version,
          idempotencyKey: 'k2',
        );

        expect(signals.billIds, [bill.id]);
        expect(
          (await signals.projections.single)?.status,
          BillStatus.cancelled,
        );
      },
    );

    test('a failed local command emits no signal', () async {
      final signals = await buildRecordingRepository();

      await expectLater(
        signals.repository.renameDraft(
          billId: 'missing-bill',
          billVersion: 1,
          displayName: 'Nope',
          idempotencyKey: 'k1',
        ),
        throwsA(isA<OfflineOperationException>()),
      );

      expect(signals.billIds, isEmpty);
      expect(signals.projections, isEmpty);
      expect(await operations(), isEmpty);
    });

    test(
      'option replacement suppresses the intermediate remove signal',
      () async {
        await database
            .into(database.sellingOptions)
            .insert(
              SellingOptionsCompanion.insert(
                id: 'opt-bulk',
                productId: 'p-rice',
                label: 'Bulk',
                baseUnitsPerInputUnit: 1000,
                pricePaise: 5000,
                pricedBaseQuantity: 1000,
                sortOrder: 1,
              ),
            );
        final signals = await buildRecordingRepository();
        final bill = await seedDraft(signals);
        final added = await signals.repository.addLine(
          AddBillLine(
            billId: bill.id,
            product: product(),
            sellingOption: option(),
            baseQuantity: 2,
          ),
          billVersion: bill.version,
          idempotencyKey: 'k2',
        );
        signals.clear();

        await signals.repository.updateLineQuantity(
          billId: bill.id,
          billVersion: added.version,
          lineId: added.lines.single.id,
          baseQuantity: 1000,
          sellingOptionId: 'opt-bulk',
          idempotencyKey: 'k3',
        );

        // Remove-then-add is one user-visible mutation: one signal after the
        // final projection, never one for the empty intermediate state.
        expect(signals.billIds, [bill.id]);
        final projection = await signals.projections.single;
        expect(projection?.lines, hasLength(1));
        expect(projection?.lines.single.sellingOptionId, 'opt-bulk');
        expect(projection?.lines.single.baseQuantity, 1000);
        expect((await operations()).map((row) => row.operationType).skip(2), [
          'remove_line',
          'add_line',
        ]);
      },
    );

    test(
      'option replacement signals a committed removal when the add fails',
      () async {
        final signals = await buildRecordingRepository();
        final bill = await seedDraft(signals);
        final added = await signals.repository.addLine(
          AddBillLine(
            billId: bill.id,
            product: product(),
            sellingOption: option(),
            baseQuantity: 2,
          ),
          billVersion: bill.version,
          idempotencyKey: 'k2',
        );
        signals.clear();

        await expectLater(
          signals.repository.updateLineQuantity(
            billId: bill.id,
            billVersion: added.version,
            lineId: added.lines.single.id,
            baseQuantity: 1000,
            sellingOptionId: 'missing-option',
            idempotencyKey: 'k3',
          ),
          throwsA(isA<OfflineOperationException>()),
        );

        final projection = await signals.repository.getById(bill.id);
        expect(
          projection?.lines,
          isEmpty,
          reason: 'the first command committed before the replacement failed',
        );
        expect((await operations()).map((row) => row.operationType), [
          'create',
          'add_line',
          'remove_line',
        ]);
        expect(signals.billIds, [
          bill.id,
        ], reason: 'consumers must be told about the durable removal');
        expect((await signals.projections.single)?.lines, isEmpty);
      },
    );
  });

  test('create, rename, add, change, remove and cancel stay local', () async {
    final created = await repository.createDraft(idempotencyKey: 'k1');
    expect(created.number, isNull);
    expect(created.localOrdinal, 1);
    expect(created.syncState, DraftSyncState.pending);
    expect(created.status, BillStatus.draft);

    final renamed = await repository.renameDraft(
      billId: created.id,
      billVersion: created.version,
      displayName: 'Counter',
      idempotencyKey: 'k2',
    );
    expect(renamed.displayName, 'Counter');

    final added = await repository.addLine(
      AddBillLine(
        billId: created.id,
        product: product(),
        sellingOption: option(),
        baseQuantity: 2,
      ),
      billVersion: renamed.version,
      idempotencyKey: 'k3',
    );
    expect(added.lines, hasLength(1));
    final lineId = added.lines.single.id;
    expect(added.lines.single.baseQuantity, 2);

    final changed = await repository.updateLineQuantity(
      billId: created.id,
      billVersion: added.version,
      lineId: lineId,
      baseQuantity: 5,
      idempotencyKey: 'k4',
    );
    expect(changed.lines.single.baseQuantity, 5);

    final removed = await repository.removeLine(
      billId: created.id,
      billVersion: changed.version,
      lineId: lineId,
      idempotencyKey: 'k5',
    );
    expect(removed.lines, isEmpty);

    final cancelled = await repository.cancelDraft(
      billId: created.id,
      billVersion: removed.version,
      idempotencyKey: 'k6',
    );
    expect(cancelled.status, BillStatus.cancelled);

    // Exactly one immutable outbox operation per accepted mutation.
    expect(await operations(), hasLength(6));
    expect((await operations()).map((row) => row.operationType), [
      'create',
      'rename',
      'add_line',
      'change_quantity',
      'remove_line',
      'cancel',
    ]);
  });

  test('list, get and watch all read from Drift without HTTP', () async {
    final created = await repository.createDraft(idempotencyKey: 'k1');

    final page = await repository.listDrafts();
    expect(page.items.map((bill) => bill.id), [created.id]);

    expect((await repository.getById(created.id))?.id, created.id);

    final watched = await repository.watchDrafts().first;
    expect(watched.map((bill) => bill.id), [created.id]);

    final watchedOne = await repository.watchDraft(created.id).first;
    expect(watchedOne?.id, created.id);
  });

  test('checkout refuses an unsynchronized draft, then delegates', () async {
    final created = await repository.createDraft(idempotencyKey: 'k1');
    const request = CashCheckoutRequest(amountTenderedPaise: 0);

    // A brand-new local draft has no server number and a pending create
    // operation, so checkout is refused without any HTTP call.
    await expectLater(
      repository.checkout(
        billId: created.id,
        billVersion: created.version,
        request: request,
        idempotencyKey: 'checkout-1',
      ),
      throwsA(isA<DraftNotSynchronizedException>()),
    );
    expect(remote.checkoutCalls, 0);
    expect((await repository.getById(created.id))?.status, BillStatus.draft);

    // Simulate the coordinator acknowledging the create operation and the
    // server allocating bill number 42.
    final rows = await operations();
    expect(rows, hasLength(1));
    final identity = DeviceIdentityStore(database, now: () => testNow);
    final outbox = DraftOutboxStore(database, identity, now: () => testNow);
    await outbox.applyAcknowledgement(
      operation: rows.single,
      serverVersion: 1,
      number: 42,
      now: testNow,
    );
    final synced = (await repository.getById(created.id))!;
    expect(synced.syncState, DraftSyncState.synced);
    expect(synced.number, 42);

    // Now the draft is safe to check out and the failure comes from the
    // always-offline remote adapter.
    await expectLater(
      repository.checkout(
        billId: created.id,
        billVersion: synced.version,
        request: request,
        idempotencyKey: 'checkout-1',
      ),
      throwsA(isA<NetworkUnavailableException>()),
    );
    expect(remote.checkoutCalls, 1);
    final bill = await repository.getById(created.id);
    expect(bill?.status, BillStatus.draft);
    expect(bill?.syncState, DraftSyncState.synced);
  });

  test(
    'an expired authorization refuses local writes without effect',
    () async {
      final expiredDatabase = AppDatabase(NativeDatabase.memory());
      addTearDown(expiredDatabase.close);
      await seedCatalog(expiredDatabase);
      final identity = DeviceIdentityStore(expiredDatabase, now: () => testNow);
      final outbox = DraftOutboxStore(
        expiredDatabase,
        identity,
        now: () => testNow,
      );
      final session = OfflineSessionStore(
        expiredDatabase,
        SyncCache(expiredDatabase, now: () => testNow),
      );
      await session.cache(
        OfflineAuthorization(
          user: authorization().user,
          membership: authorization().membership,
          validatedAt: testNow.subtract(const Duration(hours: 25)),
          validUntil: testNow.subtract(const Duration(hours: 1)),
        ),
      );
      final expiredRepo = LocalFirstBillingRepository(
        expiredDatabase,
        outbox,
        session,
        remote,
        currentStoreId: () => storeId,
      );

      await expectLater(
        expiredRepo.createDraft(idempotencyKey: 'k1'),
        throwsA(
          isA<OfflineOperationException>().having(
            (error) => error.code,
            'code',
            'authorization_expired',
          ),
        ),
      );
      expect(
        expiredDatabase.select(expiredDatabase.bills).get(),
        completion(isEmpty),
      );
    },
  );

  test('three drafts and their ordinals survive a file reopen', () async {
    final directory = Directory.systemTemp.createTempSync('offline-billing');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/billing.sqlite');

    var fileDatabase = AppDatabase(NativeDatabase(file));
    await seedCatalog(fileDatabase);
    var fileRepo = await buildRepository(fileDatabase, remote);

    final first = await fileRepo.createDraft(idempotencyKey: 'k1');
    final second = await fileRepo.createDraft(idempotencyKey: 'k2');
    final third = await fileRepo.createDraft(idempotencyKey: 'k3');

    await fileRepo.renameDraft(
      billId: second.id,
      billVersion: second.version,
      displayName: 'Evening',
      idempotencyKey: 'k4',
    );
    final withLine = await fileRepo.addLine(
      AddBillLine(
        billId: third.id,
        product: product(),
        sellingOption: option(),
        baseQuantity: 3,
      ),
      billVersion: third.version,
      idempotencyKey: 'k5',
    );
    expect(withLine.lines, hasLength(1));

    await fileDatabase.close();

    fileDatabase = AppDatabase(NativeDatabase(file));
    fileRepo = await buildRepository(fileDatabase, remote);
    addTearDown(fileDatabase.close);

    final reopened = (await fileRepo.listDrafts()).items;
    expect(reopened.map((bill) => bill.id), [third.id, second.id, first.id]);
    expect(reopened.map((bill) => bill.localOrdinal), [3, 2, 1]);
    expect(
      reopened.every((bill) => bill.syncState == DraftSyncState.pending),
      isTrue,
    );

    final evening = reopened.singleWhere((bill) => bill.id == second.id);
    expect(evening.displayName, 'Evening');
    expect(evening.projectedServerVersion, 2);

    final lineBill = reopened.singleWhere((bill) => bill.id == third.id);
    expect(lineBill.lines.single.baseQuantity, 3);
    expect(lineBill.lines.single.unitPricePaise, 1000);
    expect(lineBill.lines.single.lineTotalPaise, 3000);
    expect(lineBill.projectedServerVersion, 2);
  });
}
