import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/offline/data/device_identity_store.dart';
import 'package:maneeo/features/offline/data/draft_outbox_store.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';

/// A fixed, deterministic clock for every atomicity and ordering assertion.
final DateTime testNow = DateTime.utc(2026, 6, 1, 12);

const String storeId = 'store-A';

OfflineAuthorization authorization({
  String store = storeId,
  String userId = 'user-1',
  String firebaseUid = 'fb-1',
  bool isOwner = false,
  Set<String> permissions = const {
    'billing.create',
    'billing.update',
    'billing.cancel',
  },
  String membershipStatus = 'active',
  Duration validFor = const Duration(hours: 24),
  Duration validatedAgo = Duration.zero,
}) {
  return OfflineAuthorization(
    user: UserProfile(
      id: userId,
      firebaseUid: firebaseUid,
      phoneNumber: '9999999999',
      displayName: 'Asha',
      isActive: true,
      createdAt: testNow,
      updatedAt: testNow,
    ),
    membership: StoreMembershipSummary(
      storeId: store,
      storeName: 'Shop',
      isOwner: isOwner,
      roles: const {'cashier'},
      permissions: permissions,
      membershipStatus: membershipStatus,
      membershipVersion: 1,
      createdAt: testNow,
    ),
    validatedAt: testNow.subtract(validatedAgo),
    validUntil: testNow.add(validFor),
  );
}

Matcher offlineError(String code) => throwsA(
  isA<OfflineOperationException>().having((error) => error.code, 'code', code),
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
          baseUnit: 'kg',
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
          kind: const Value('measured'),
        ),
      );
}

CreateDraftCommand createCommand({
  String billId = 'bill-1',
  String? displayName = 'Counter',
}) => CreateDraftCommand(billId: billId, displayName: displayName);

void main() {
  late AppDatabase database;
  late DeviceIdentityStore identityStore;
  late DraftOutboxStore store;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    identityStore = DeviceIdentityStore(database, now: () => testNow);
    store = DraftOutboxStore(database, identityStore, now: () => testNow);
    await seedCatalog(database);
  });

  tearDown(() => database.close());

  Future<LocalMutationResult> createDraft({
    String billId = 'bill-1',
    String? displayName = 'Counter',
  }) => store.apply(
    createCommand(billId: billId, displayName: displayName),
    authorization(),
  );

  Future<DeviceIdentityRow> deviceRow() =>
      database.select(database.deviceIdentities).getSingle();

  Future<BillRow> billRow(String id) => (database.select(
    database.bills,
  )..where((table) => table.id.equals(id))).getSingle();

  test(
    'create commits projection, outbox, sequence and version together',
    () async {
      final result = await createDraft();

      expect(result.billId, 'bill-1');
      expect(result.baseVersion, isNull);
      expect(result.deviceSequence, 1);
      expect(result.projectedServerVersion, 1);

      final bill = await billRow('bill-1');
      expect(bill.status, 'draft');
      expect(bill.storeId, storeId);
      expect(bill.localOrdinal, 1);
      expect(bill.syncState, 'pending');
      expect(bill.projectedServerVersion, 1);
      expect(bill.ownerDeviceId, isNotNull);

      final operations = await database
          .select(database.draftOutboxOperations)
          .get();
      expect(operations, hasLength(1));
      final operation = operations.single;
      expect(operation.operationId, result.operationId);
      expect(operation.deviceSequence, 1);
      expect(operation.operationType, 'create');
      expect(operation.baseVersion, isNull);
      expect(operation.retryState, 'pending');
      expect(operation.payloadJson, '{"display_name":"Counter"}');

      expect((await deviceRow()).nextSequence, 2);
    },
  );

  test(
    'the same user can edit a draft after the device identity changes',
    () async {
      await createDraft();
      await (database.update(database.bills)
            ..where((table) => table.id.equals('bill-1')))
          .write(const BillsCompanion(ownerDeviceId: Value('old-device')));

      await store.apply(
        const RenameDraftCommand(billId: 'bill-1', displayName: 'Continued'),
        authorization(),
      );

      expect((await billRow('bill-1')).displayName, 'Continued');
    },
  );

  test('a different user cannot edit another user\'s draft', () async {
    await createDraft();

    await expectLater(
      store.apply(
        const RenameDraftCommand(billId: 'bill-1', displayName: 'Hijacked'),
        authorization(userId: 'user-2', firebaseUid: 'fb-2'),
      ),
      offlineError('draft_owned_by_another_user'),
    );

    expect((await billRow('bill-1')).displayName, 'Counter');
  });

  test(
    'rename changes the projection and appends exactly one operation',
    () async {
      await createDraft();

      final result = await store.apply(
        const RenameDraftCommand(billId: 'bill-1', displayName: '  Evening  '),
        authorization(),
      );

      expect(result.baseVersion, 1);
      expect(result.projectedServerVersion, 2);
      expect(result.deviceSequence, 2);

      final bill = await billRow('bill-1');
      expect(bill.displayName, 'Evening');
      expect(bill.projectedServerVersion, 2);
      expect(bill.syncState, 'pending');

      final operations = await database
          .select(database.draftOutboxOperations)
          .get();
      expect(operations, hasLength(2));
      final rename = operations.singleWhere((row) => row.deviceSequence == 2);
      expect(rename.operationType, 'rename');
      expect(rename.baseVersion, 1);
      expect(rename.payloadJson, '{"display_name":"Evening"}');
      expect((await deviceRow()).nextSequence, 3);
    },
  );

  test(
    'addLine inserts one priced line and bumps the projected version',
    () async {
      await createDraft();

      final result = await store.apply(
        const AddLineCommand(
          billId: 'bill-1',
          lineId: 'line-1',
          productId: 'p-rice',
          sellingOptionId: 'opt-standard',
          baseQuantity: 2,
        ),
        authorization(),
      );

      expect(result.projectedServerVersion, 2);
      final lines = await database.select(database.billLines).get();
      expect(lines, hasLength(1));
      final line = lines.single;
      expect(line.id, 'line-1');
      expect(line.storeId, storeId);
      expect(line.baseQuantity, 2);
      expect(line.unitPricePaise, 1000);
      expect(line.lineTotalPaise, 2000);

      final operations = await database
          .select(database.draftOutboxOperations)
          .get();
      expect(operations, hasLength(2));
      expect(
        operations.singleWhere((row) => row.deviceSequence == 2).operationType,
        'add_line',
      );
      expect((await deviceRow()).nextSequence, 3);
    },
  );

  test('adding the same option again tops up the existing line', () async {
    await createDraft();
    const command = AddLineCommand(
      billId: 'bill-1',
      lineId: 'line-1',
      productId: 'p-rice',
      sellingOptionId: 'opt-standard',
      baseQuantity: 2,
    );
    await store.apply(command, authorization());
    await store.apply(command, authorization());

    final lines = await database.select(database.billLines).get();
    expect(lines, hasLength(1));
    expect(lines.single.baseQuantity, 4);
    expect(lines.single.lineTotalPaise, 4000);
  });

  test('changeQuantity re-prices the existing line', () async {
    await createDraft();
    await store.apply(
      const AddLineCommand(
        billId: 'bill-1',
        lineId: 'line-1',
        productId: 'p-rice',
        sellingOptionId: 'opt-standard',
        baseQuantity: 2,
      ),
      authorization(),
    );

    final result = await store.apply(
      const ChangeQuantityCommand(
        billId: 'bill-1',
        lineId: 'line-1',
        baseQuantity: 5,
      ),
      authorization(),
    );

    expect(result.projectedServerVersion, 3);
    final line = (await database.select(database.billLines).getSingle());
    expect(line.baseQuantity, 5);
    expect(line.lineTotalPaise, 5000);
    expect((await deviceRow()).nextSequence, 4);
  });

  test('removeLine deletes the line and records the operation', () async {
    await createDraft();
    await store.apply(
      const AddLineCommand(
        billId: 'bill-1',
        lineId: 'line-1',
        productId: 'p-rice',
        sellingOptionId: 'opt-standard',
        baseQuantity: 1,
      ),
      authorization(),
    );

    await store.apply(
      const RemoveLineCommand(billId: 'bill-1', lineId: 'line-1'),
      authorization(),
    );

    expect(await database.select(database.billLines).get(), isEmpty);
    final operations = await database
        .select(database.draftOutboxOperations)
        .get();
    expect(
      operations.singleWhere((row) => row.deviceSequence == 3).operationType,
      'remove_line',
    );
    expect((await billRow('bill-1')).projectedServerVersion, 3);
  });

  test('cancel flips the draft status and stays editable-free', () async {
    await createDraft();

    final result = await store.apply(
      const CancelDraftCommand(billId: 'bill-1'),
      authorization(),
    );

    expect(result.projectedServerVersion, 2);
    final bill = await billRow('bill-1');
    expect(bill.status, 'cancelled');
    expect(bill.syncState, 'pending');
    expect((await deviceRow()).nextSequence, 3);
  });

  test(
    'a failure after each statement rolls the whole mutation back',
    () async {
      const steps = [
        'after:authorize',
        'after:bill',
        'after:projection',
        'after:sequence',
        'after:outbox',
        'after:finalize',
      ];

      for (final failingStep in steps) {
        final isolated = AppDatabase(NativeDatabase.memory());
        addTearDown(isolated.close);
        await seedCatalog(isolated);
        final failing = DraftOutboxStore(
          isolated,
          DeviceIdentityStore(isolated, now: () => testNow),
          now: () => testNow,
          faultInjector: (step) async {
            if (step == failingStep) {
              throw StateError('injected failure at $step');
            }
          },
        );

        await expectLater(
          failing.apply(createCommand(), authorization()),
          throwsStateError,
          reason: 'expected rollback at $failingStep',
        );

        expect(
          await isolated.select(isolated.bills).get(),
          isEmpty,
          reason: 'bills committed after $failingStep',
        );
        expect(
          await isolated.select(isolated.billLines).get(),
          isEmpty,
          reason: 'lines committed after $failingStep',
        );
        expect(
          await isolated.select(isolated.draftOutboxOperations).get(),
          isEmpty,
          reason: 'outbox committed after $failingStep',
        );
        expect(
          await isolated.select(isolated.deviceIdentities).get(),
          isEmpty,
          reason: 'sequence committed after $failingStep',
        );
      }
    },
  );

  test('a failure on an existing draft rolls the update back', () async {
    final result = await createDraft();
    expect(result.deviceSequence, 1);

    final failing = DraftOutboxStore(
      database,
      identityStore,
      now: () => testNow,
      faultInjector: (step) async {
        if (step == 'after:projection') {
          throw StateError('injected failure');
        }
      },
    );

    await expectLater(
      failing.apply(
        const RenameDraftCommand(billId: 'bill-1', displayName: 'Changed'),
        authorization(),
      ),
      throwsStateError,
    );

    final bill = await billRow('bill-1');
    expect(bill.displayName, 'Counter');
    expect(bill.projectedServerVersion, 1);
    expect(
      await database.select(database.draftOutboxOperations).get(),
      hasLength(1),
    );
    expect((await deviceRow()).nextSequence, 2);
  });

  test('pendingBatch returns pending operations in device order', () async {
    await createDraft(billId: 'bill-1');
    await createDraft(billId: 'bill-2');
    await store.apply(
      const RenameDraftCommand(billId: 'bill-1', displayName: 'Later'),
      authorization(),
    );

    final batch = await store.pendingBatch();
    expect(batch.map((row) => row.deviceSequence), [1, 2, 3]);
    expect(batch.map((row) => row.retryState), everyElement('pending'));

    final limited = await store.pendingBatch(limit: 2);
    expect(limited.map((row) => row.deviceSequence), [1, 2]);
  });

  test('sending rows recover to pending with an incremented attempt', () async {
    await createDraft();
    final operation = (await store.pendingBatch()).single;

    await store.markSending([operation.operationId]);
    var rows = await database.select(database.draftOutboxOperations).get();
    expect(rows.single.retryState, 'sending');
    expect(rows.single.attemptCount, 1);
    expect(await store.pendingBatch(), isEmpty);

    await store.recoverSending();
    rows = await database.select(database.draftOutboxOperations).get();
    expect(rows.single.retryState, 'pending');
    expect(rows.single.attemptCount, 1);
    expect((await store.pendingBatch()).single.deviceSequence, 1);
  });

  test(
    'an acknowledgement does not rewind the version of changes still queued',
    () async {
      // Seen on a phone: the create was confirmed while the first scan was
      // still queued, the projection fell back to 1, and the next scan's
      // quantity change was sent with base 1 against server version 2.
      final created = await createDraft();
      const addLine = AddLineCommand(
        billId: 'bill-1',
        lineId: 'line-1',
        productId: 'p-rice',
        sellingOptionId: 'opt-standard',
        baseQuantity: 1,
      );
      final added = await store.apply(addLine, authorization());
      expect(added.baseVersion, 1);

      final createRow = (await store.pendingBatch()).firstWhere(
        (row) => row.operationId == created.operationId,
      );
      await store.applyAcknowledgement(
        operation: createRow,
        serverVersion: 1,
        number: 11,
        now: testNow,
      );

      final changed = await store.apply(
        const ChangeQuantityCommand(
          billId: 'bill-1',
          lineId: 'line-1',
          baseQuantity: 2,
        ),
        authorization(),
      );
      expect(changed.baseVersion, 2, reason: 'the queued add line makes it 2');
      expect((await billRow('bill-1')).serverVersion, 1);

      // Once nothing is queued, the server's version is taken as is.
      for (final row in await store.pendingBatch()) {
        await store.applyAcknowledgement(
          operation: row,
          serverVersion: row.baseVersion! + 1,
          now: testNow,
        );
      }
      final settled = await billRow('bill-1');
      expect(settled.serverVersion, 3);
      expect(settled.projectedServerVersion, 3);
      expect(settled.syncState, 'synced');
    },
  );

  test('acknowledge, block and supersede transition the retry state', () async {
    await createDraft(billId: 'bill-1');
    await createDraft(billId: 'bill-2');
    await createDraft(billId: 'bill-3');
    final operations = await store.pendingBatch();
    expect(operations, hasLength(3));

    await store.acknowledge(operations[0].operationId);
    await store.block(
      operations[1].operationId,
      errorCode: 'conflict',
      errorMessage: 'version mismatch',
    );
    await store.supersede(operations[2].operationId);

    final rows = {
      for (final row
          in await database.select(database.draftOutboxOperations).get())
        row.operationId: row,
    };
    expect(rows[operations[0].operationId]!.retryState, 'acknowledged');
    final blocked = rows[operations[1].operationId]!;
    expect(blocked.retryState, 'blocked');
    expect(blocked.lastErrorCode, 'conflict');
    expect(blocked.lastErrorMessage, 'version mismatch');
    expect(rows[operations[2].operationId]!.retryState, 'superseded');
    expect(await store.pendingBatch(), isEmpty);
  });

  test(
    'cleanup removes only acknowledged rows older than seven days',
    () async {
      var now = testNow;
      final clockedStore = DraftOutboxStore(
        database,
        identityStore,
        now: () => now,
      );
      final longLived = authorization(validFor: const Duration(days: 30));

      final old = await clockedStore.apply(
        createCommand(billId: 'bill-1'),
        longLived,
      );
      await clockedStore.acknowledge(old.operationId);

      now = testNow.add(const Duration(days: 8));
      final blocked = await clockedStore.apply(
        createCommand(billId: 'bill-2'),
        longLived,
      );
      await clockedStore.block(blocked.operationId, errorCode: 'conflict');
      final recent = await clockedStore.apply(
        createCommand(billId: 'bill-3'),
        longLived,
      );
      await clockedStore.acknowledge(recent.operationId);

      await clockedStore.cleanupAcknowledged();

      final remaining = await database
          .select(database.draftOutboxOperations)
          .get();
      expect(remaining.map((row) => row.operationId).toSet(), {
        blocked.operationId,
        recent.operationId,
      }, reason: 'the old acknowledged row is pruned; blocked rows never are');
    },
  );

  test('expired and future-dated authorization refuse writes', () async {
    await expectLater(
      store.apply(
        createCommand(),
        authorization(validFor: const Duration(seconds: -1)),
      ),
      offlineError('authorization_expired'),
    );
    await expectLater(
      store.apply(
        createCommand(),
        authorization(validatedAgo: const Duration(minutes: -5)),
      ),
      offlineError('not_authorized'),
    );
    expect(await database.select(database.bills).get(), isEmpty);
  });

  test('missing permission and unknown store refuse writes', () async {
    await expectLater(
      store.apply(createCommand(), authorization(permissions: const {})),
      offlineError('missing_permission'),
    );
    await expectLater(
      store.apply(createCommand(), authorization(store: '')),
      offlineError('not_authorized'),
    );
    expect(await database.select(database.bills).get(), isEmpty);
  });

  test('a draft owned by another store cannot be edited', () async {
    await createDraft();
    await expectLater(
      store.apply(
        const RenameDraftCommand(billId: 'bill-1', displayName: 'Nope'),
        authorization(store: 'store-B'),
      ),
      offlineError('store_mismatch'),
    );
    expect((await billRow('bill-1')).displayName, 'Counter');
  });

  test('invalid line commands are refused without effect', () async {
    await createDraft();
    await expectLater(
      store.apply(
        const AddLineCommand(
          billId: 'bill-1',
          lineId: 'line-1',
          productId: 'missing',
          sellingOptionId: 'opt-standard',
          baseQuantity: 1,
        ),
        authorization(),
      ),
      offlineError('product_not_found'),
    );
    await expectLater(
      store.apply(
        const AddLineCommand(
          billId: 'bill-1',
          lineId: 'line-1',
          productId: 'p-rice',
          sellingOptionId: 'opt-standard',
          baseQuantity: 0,
        ),
        authorization(),
      ),
      offlineError('invalid_quantity'),
    );
    await expectLater(
      store.apply(
        const ChangeQuantityCommand(
          billId: 'bill-1',
          lineId: 'missing',
          baseQuantity: 3,
        ),
        authorization(),
      ),
      offlineError('line_not_found'),
    );
    expect(await database.select(database.billLines).get(), isEmpty);
    expect((await deviceRow()).nextSequence, 2);
  });

  test('a bill line stamped with another store is rejected', () async {
    await createDraft();
    await database
        .into(database.billLines)
        .insert(
          BillLinesCompanion.insert(
            id: 'line-x',
            storeId: const Value('store-B'),
            billId: 'bill-1',
            productId: 'p-rice',
            productName: 'Rice',
            sellingOptionId: 'opt-standard',
            sellingOptionLabel: 'Standard',
            baseUnitsPerInputUnit: 1,
            baseQuantity: 1,
            unitPricePaise: 1000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 1000,
            createdAt: testNow,
          ),
        );

    await expectLater(
      store.apply(
        const ChangeQuantityCommand(
          billId: 'bill-1',
          lineId: 'line-x',
          baseQuantity: 4,
        ),
        authorization(),
      ),
      offlineError('store_mismatch'),
    );
  });

  test('creating an existing bill id is refused', () async {
    await createDraft();
    await expectLater(createDraft(), offlineError('bill_exists'));
    expect(
      await database.select(database.draftOutboxOperations).get(),
      hasLength(1),
    );
  });
}
