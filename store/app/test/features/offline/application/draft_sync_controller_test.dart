import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/offline/application/draft_sync_controller.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/offline/data/device_identity_store.dart';
import 'package:maneeo/features/offline/data/draft_outbox_store.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/sync/application/sync_controller.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';

final DateTime testNow = DateTime.utc(2026, 6, 1, 12);
const String storeId = 'store-A';

OfflineAuthorization authorization() => OfflineAuthorization(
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

Map<String, dynamic> billJson({
  String id = 'bill-server',
  int number = 104,
  int version = 1,
  List<Map<String, dynamic>>? lines,
}) => {
  'id': id,
  'number': number,
  'status': 'draft',
  'display_name': 'Server draft',
  'version': version,
  'created_at': '2026-10-18T08:00:00Z',
  'updated_at': '2026-10-18T08:31:00Z',
  'completed_at': null,
  'lines':
      lines ??
      [
        {
          'id': '$id-line-1',
          'bill_id': id,
          'product_id': 'p-rice',
          'product_name': 'Rice',
          'selling_option_id': 'opt-standard',
          'selling_option_label': 'Standard',
          'base_units_per_input_unit': 1,
          'base_quantity': 500,
          'unit_price_paise': 1000,
          'priced_base_quantity': 1,
          'line_total_paise': 500,
          'created_at': '2026-10-18T08:30:00Z',
          'selling_option_kind': 'measured',
          'product_base_unit': 'gram',
        },
      ],
};

/// Records the reference-data refresh instead of reaching the network.
class _RecordingSyncController extends SyncController {
  _RecordingSyncController(this.log);

  final List<String> log;

  @override
  SyncState build() => const SyncState();

  @override
  Future<void> checkAndRefresh({required SyncReason reason}) async {
    log.add('snapshot:${reason.name}');
  }
}

void main() {
  late AppDatabase db;
  late List<String> log;
  late List<Map<String, dynamic>> pushBodies;
  late List<List<Map<String, dynamic>>> pullPages;
  late Future<http.Response> Function(int call, http.Request request)
  pushHandler;
  var pushCalls = 0;

  Future<void> seedCatalog() async {
    await db
        .into(db.products)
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
    await db
        .into(db.sellingOptions)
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

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
    await seedCatalog();
    log = [];
    pushBodies = [];
    pullPages = [];
    pushCalls = 0;
    pushHandler = (call, request) async =>
        http.Response(jsonEncode({'results': []}), 200);
  });

  tearDown(() => db.close());

  ProviderContainer createContainer({
    Future<OfflineAuthorization?> Function()? authorize,
    List<Override> extraOverrides = const [],
  }) {
    final client = ApiClient(
      config: const AppConfig(apiBaseUrl: 'http://test-server:8000'),
      httpClient: MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/bills/draft-sync') {
          log.add('push');
          pushBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return pushHandler(pushCalls++, request);
        }
        if (request.method == 'GET' && request.url.path == '/api/v1/bills') {
          log.add('pull');
          final page = pullPages.isEmpty
              ? const <Map<String, dynamic>>[]
              : pullPages.removeAt(0);
          final hasMore = pullPages.isNotEmpty;
          return http.Response(
            jsonEncode({
              'items': page,
              'next_cursor': hasMore ? 'cursor-next' : null,
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'detail': 'not found'}), 404);
      }),
      tokenProvider: ({forceRefresh = false}) async => 'test-token',
      storeIdProvider: () => storeId,
    );

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        draftOutboxStoreProvider.overrideWithValue(
          DraftOutboxStore(
            db,
            DeviceIdentityStore(db, now: () => testNow),
            now: () => testNow,
          ),
        ),
        apiClientProvider.overrideWithValue(client),
        syncNowProvider.overrideWithValue(() => testNow),
        draftSyncAuthorizationProvider.overrideWithValue(
          authorize ??
              () async {
                log.add('authorize');
                return authorization();
              },
        ),
        syncControllerProvider.overrideWith(
          () => _RecordingSyncController(log),
        ),
        ...extraOverrides,
      ],
    );
    container.read(selectedStoreIdProvider.notifier).setStoreId(storeId);
    return container;
  }

  Future<DraftOutboxOperationRow> createDraft(
    ProviderContainer container,
    String billId,
  ) async {
    final result = await container
        .read(draftOutboxStoreProvider)
        .apply(CreateDraftCommand(billId: billId), authorization());
    return (db.select(
      db.draftOutboxOperations,
    )..where((t) => t.operationId.equals(result.operationId))).getSingle();
  }

  Future<BillRow?> billRow(String id) =>
      (db.select(db.bills)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<DraftOutboxOperationRow>> ops() => (db.select(
    db.draftOutboxOperations,
  )..orderBy([(t) => OrderingTerm.asc(t.deviceSequence)])).get();

  /// Inserts [count] synthetic pending create operations directly so a drain
  /// can be exercised without hundreds of projection transactions.
  Future<void> seedPendingOps(
    String billId,
    int count, {
    int startSequence = 1,
  }) async {
    await db.batch((batch) {
      batch.insertAll(db.draftOutboxOperations, [
        for (var i = 0; i < count; i++)
          DraftOutboxOperationsCompanion.insert(
            operationId: '$billId-op-${startSequence + i}',
            storeId: storeId,
            billId: billId,
            deviceId: 'dev-checkout',
            deviceSequence: startSequence + i,
            operationType: 'create',
            payloadJson: '{}',
            requestHash: 'hash-${startSequence + i}',
            occurredAt: testNow,
            baseVersion: const Value(1),
          ),
      ]);
    });
  }

  /// Acknowledges every operation the client just sent.
  http.Response acknowledgeAll(http.Request request) {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final sent = (body['operations'] as List).cast<Map<String, dynamic>>();
    return http.Response(
      jsonEncode({
        'results': [
          for (final op in sent)
            {
              'operation_id': op['operation_id'],
              'status': 'applied',
              'bill_id': op['bill_id'],
              'server_version': 1,
            },
        ],
      }),
      200,
    );
  }

  test(
    'validates, pushes, acknowledges, pulls, then refreshes snapshots',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final created = await createDraft(container, 'bill-1');

      pushHandler = (call, request) async => http.Response(
        jsonEncode({
          'server_time': '2026-10-18T08:31:00Z',
          'results': [
            {
              'operation_id': created.operationId,
              'status': 'applied',
              'bill_id': 'bill-1',
              'server_version': 1,
              'bill': billJson(id: 'bill-1', number: 104, version: 1),
            },
          ],
        }),
        200,
      );

      final result = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronize(reason: DraftSyncReason.launch);

      expect(log, ['authorize', 'push', 'pull', 'snapshot:startup']);
      expect(result.applied, 1);
      expect(result.acknowledged, 1);
      expect(result.pulled, 0);
      expect(result.succeeded, isTrue);

      final row = await billRow('bill-1');
      expect(row!.number, 104);
      expect(row.syncState, 'synced');
      expect(row.serverVersion, 1);
      expect((await ops()).single.retryState, 'acknowledged');
    },
  );

  test('one in-flight run coalesces repeated triggers', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final created = await createDraft(container, 'bill-1');

    final gate = Completer<void>();
    pushHandler = (call, request) async {
      await gate.future;
      return http.Response(
        jsonEncode({
          'results': [
            {
              'operation_id': created.operationId,
              'status': 'applied',
              'bill_id': 'bill-1',
              'server_version': 1,
            },
          ],
        }),
        200,
      );
    };

    final notifier = container.read(draftSyncControllerProvider.notifier);
    final first = notifier.synchronize(reason: DraftSyncReason.launch);
    final second = notifier.synchronize(reason: DraftSyncReason.manualRetry);
    gate.complete();
    final results = await Future.wait([first, second]);

    expect(pushCalls, 1);
    expect(log.where((event) => event == 'push'), hasLength(1));
    expect(results[0].coalesced, isFalse);
    expect(results[1].coalesced, isTrue);
  });

  test('a mutation arriving during an in-flight run schedules exactly one follow-up sync', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    await createDraft(container, 'bill-1');

    final gate = Completer<void>();
    var pushCount = 0;
    late DraftOutboxOperationRow created2;
    pushHandler = (call, request) async {
      pushCount++;
      if (pushCount == 1) {
        created2 = await createDraft(container, 'bill-2');
        await gate.future;
      }
      final ops =
          (jsonDecode(request.body) as Map<String, dynamic>)['operations']
              as List;
      return http.Response(
        jsonEncode({
          'results': ops
              .map(
                (o) => {
                  'operation_id': (o as Map)['operation_id'],
                  'status': 'applied',
                  'bill_id': (o)['bill_id'],
                  'server_version': 1,
                },
              )
              .toList(),
        }),
        200,
      );
    };

    final notifier = container.read(draftSyncControllerProvider.notifier);
    final first = notifier.synchronize(reason: DraftSyncReason.launch);
    // A mutation is committed while the first run is still in flight (after
    // pendingBatch has been read).
    final second = notifier.synchronize(reason: DraftSyncReason.localMutation);
    gate.complete();
    await first;
    await second;
    // Allow the scheduled follow-up to complete.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(pushCount, 2);
    expect(pushBodies, hasLength(2));
    final followUpOps = (pushBodies[1]['operations'] as List)
        .cast<Map<String, dynamic>>();
    expect(
      followUpOps.map((o) => o['operation_id']),
      contains(created2.operationId.toString()),
    );
  });

  test('a local mutation during an in-flight local run produces one follow-up for its bill', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final created = await createDraft(container, 'bill-1');

    final gate = Completer<void>();
    var pushCount = 0;
    late DraftOutboxOperationRow created2;
    pushHandler = (call, request) async {
      pushCount++;
      if (pushCount == 1) {
        created2 = await createDraft(container, 'bill-2');
        await gate.future;
      }
      final ops =
          (jsonDecode(request.body) as Map<String, dynamic>)['operations']
              as List;
      return http.Response(
        jsonEncode({
          'results': ops
              .map(
                (o) => {
                  'operation_id': (o as Map)['operation_id'],
                  'status': 'applied',
                  'bill_id': (o)['bill_id'],
                  'server_version': 1,
                },
              )
              .toList(),
        }),
        200,
      );
    };

    final notifier = container.read(draftSyncControllerProvider.notifier);
    final first = notifier.synchronize(
      reason: DraftSyncReason.localMutation,
      billId: 'bill-1',
    );
    final second = notifier.synchronize(
      reason: DraftSyncReason.localMutation,
      billId: 'bill-2',
    );
    gate.complete();
    await Future.wait([first, second]);
    // Allow the single scheduled follow-up to complete.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(pushCount, 2);
    expect(pushBodies, hasLength(2));
    final followUpOps = (pushBodies[1]['operations'] as List)
        .cast<Map<String, dynamic>>();
    expect(followUpOps.map((o) => o['bill_id']), everyElement('bill-2'));
    expect(
      followUpOps.map((o) => o['operation_id']),
      contains(created2.operationId.toString()),
    );
    expect(log.where((event) => event.startsWith('snapshot:')), isEmpty);
    expect(created.retryState, 'pending');
  });

  test('push is ordered by sequence and retries the identical unacknowledged batch', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final first = await createDraft(container, 'bill-1');
    final second = await createDraft(container, 'bill-2');
    final third = await createDraft(container, 'bill-3');

    var attempt = 0;
    pushHandler = (call, request) async {
      attempt++;
      if (attempt == 1) return http.Response('{"detail":"boom"}', 500);
      final body = pushBodies.last;
      final sent = (body['operations'] as List).cast<Map<String, dynamic>>();
      return http.Response(
        jsonEncode({
          'results': [
            for (final op in sent)
              {
                'operation_id': op['operation_id'],
                'status': 'applied',
                'bill_id': op['bill_id'],
                'server_version': 1,
              },
          ],
        }),
        200,
      );
    };

    final failed = await container
        .read(draftSyncControllerProvider.notifier)
        .synchronize(reason: DraftSyncReason.launch);
    expect(failed.transportFailed, isTrue);
    expect(log, ['authorize', 'push']);
    // A transport failure leaves every operation retryable.
    expect((await ops()).map((row) => row.retryState), everyElement('pending'));

    final retried = await container
        .read(draftSyncControllerProvider.notifier)
        .synchronize(reason: DraftSyncReason.manualRetry);
    expect(retried.applied, 3);
    expect(log, [
      'authorize',
      'push',
      'authorize',
      'push',
      'pull',
      'snapshot:followUp',
    ]);

    final firstBody = pushBodies[0]['operations'] as List;
    final retryBody = pushBodies[1]['operations'] as List;
    expect(retryBody, firstBody);
    expect(firstBody.map((op) => (op as Map)['device_sequence']), [
      first.deviceSequence,
      second.deviceSequence,
      third.deviceSequence,
    ]);
  });

  test('a partial rejection blocks that draft and still pulls', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final good = await createDraft(container, 'bill-good');
    final bad = await createDraft(container, 'bill-bad');

    pushHandler = (call, request) async => http.Response(
      jsonEncode({
        'results': [
          {
            'operation_id': good.operationId,
            'status': 'applied',
            'bill_id': 'bill-good',
            'server_version': 1,
          },
          {
            'operation_id': bad.operationId,
            'status': 'rejected',
            'bill_id': 'bill-bad',
            'error_code': 'product_inactive',
            'error_message': 'The product is no longer sellable.',
          },
        ],
      }),
      200,
    );

    final result = await container
        .read(draftSyncControllerProvider.notifier)
        .synchronize(reason: DraftSyncReason.localMutation);

    expect(result.applied, 1);
    expect(result.rejected, 1);
    expect(log, ['authorize', 'push', 'pull']);
    expect(log, isNot(contains('snapshot:mutation')));

    final goodRow = await billRow('bill-good');
    expect(goodRow!.syncState, 'synced');
    final badRow = await billRow('bill-bad');
    expect(badRow!.syncState, 'conflicted');
    expect(badRow.syncErrorCode, 'product_inactive');
    expect(log, containsAllInOrder(['push', 'pull']));
  });

  test('a run of local changes is pushed once after a pause', () async {
    final container = createContainer(
      extraOverrides: [
        draftSyncQuietPeriodProvider.overrideWithValue(
          const Duration(milliseconds: 40),
        ),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(draftSyncControllerProvider.notifier);

    for (var i = 0; i < 5; i++) {
      notifier.scheduleAfterLocalChange('bill-1');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    // Still inside the pause: nothing has been sent.
    expect(log, isEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(log.where((event) => event == 'authorize'), hasLength(1));
  });

  test('opening checkout sends waiting changes without the pause', () async {
    final container = createContainer(
      extraOverrides: [
        draftSyncQuietPeriodProvider.overrideWithValue(
          const Duration(minutes: 1),
        ),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(draftSyncControllerProvider.notifier);

    notifier.sendWaitingChangesNow();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(log, isEmpty, reason: 'nothing waiting, nothing sent');

    notifier.scheduleAfterLocalChange('bill-1');
    notifier.sendWaitingChangesNow();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(log.where((event) => event == 'authorize'), hasLength(1));
  });

  test(
    'local mutation pushes and pulls drafts without refreshing reference data',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final created = await createDraft(container, 'bill-1');
      pushHandler = (call, request) async => http.Response(
        jsonEncode({
          'results': [
            {
              'operation_id': created.operationId,
              'status': 'applied',
              'bill_id': 'bill-1',
              'server_version': 1,
            },
          ],
        }),
        200,
      );

      final result = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronize(reason: DraftSyncReason.localMutation, billId: 'bill-1');

      expect(result.applied, 1);
      expect(log, ['authorize', 'push', 'pull']);
      expect(log.where((event) => event.startsWith('snapshot:')), isEmpty);
    },
  );

  test('non-mutation triggers still refresh reference data', () async {
    for (final (reason, snapshot) in [
      (DraftSyncReason.launch, 'snapshot:startup'),
      (DraftSyncReason.resume, 'snapshot:appResume'),
      (DraftSyncReason.manualRetry, 'snapshot:followUp'),
      (DraftSyncReason.checkout, 'snapshot:followUp'),
    ]) {
      log.clear();
      final container = createContainer();
      addTearDown(container.dispose);

      final result = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronize(reason: reason);

      expect(result.succeeded, isTrue, reason: reason.name);
      expect(log, ['authorize', 'pull', snapshot], reason: reason.name);
    }
  });

  test(
    'a server pull never overwrites a draft with outstanding work',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final blocked = await createDraft(container, 'bill-blocked');
      await container
          .read(draftOutboxStoreProvider)
          .applySyncBlock(operation: blocked, errorCode: 'version_conflict');
      await createDraft(container, 'bill-local');

      // Two pages: the first holds the blocked draft plus a new server draft.
      pullPages = [
        [billJson(id: 'bill-blocked', lines: const [])],
        [billJson(id: 'bill-server', number: 200)],
      ];

      final result = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronize(reason: DraftSyncReason.connectivityRestored);

      // The blocked draft keeps its local projection; the new one is adopted.
      expect(result.pulled, 1);
      expect(
        await (db.select(
          db.billLines,
        )..where((t) => t.billId.equals('bill-blocked'))).get(),
        isEmpty,
      );
      final server = await billRow('bill-server');
      expect(server, isNotNull);
      expect(server!.number, 200);
      expect(server.syncState, 'synced');
      expect(
        (db.select(
          db.billLines,
        )..where((t) => t.billId.equals('bill-server'))).get(),
        completion(hasLength(1)),
      );
      // The blocked draft is still flagged for review.
      expect((await billRow('bill-blocked'))!.syncState, 'conflicted');
    },
  );

  test(
    'a merged server price replaces the cached local line snapshot',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      await createDraft(container, 'bill-local');

      pushHandler = (call, request) async {
        final sent = (pushBodies.last['operations'] as List)
            .cast<Map<String, dynamic>>();
        return http.Response(
          jsonEncode({
            'results': [
              for (final op in sent)
                {
                  'operation_id': op['operation_id'],
                  'status': 'applied',
                  'bill_id': op['bill_id'],
                  'server_version': 2,
                  'bill': billJson(
                    id: 'bill-local',
                    number: 50,
                    version: 2,
                    lines: [
                      {
                        'id': 'bill-local-line-9',
                        'bill_id': 'bill-local',
                        'product_id': 'p-rice',
                        'product_name': 'Rice',
                        'selling_option_id': 'opt-standard',
                        'selling_option_label': 'Standard',
                        'base_units_per_input_unit': 1,
                        'base_quantity': 900,
                        'unit_price_paise': 1200,
                        'priced_base_quantity': 1,
                        'line_total_paise': 1080,
                        'created_at': '2026-10-18T08:30:00Z',
                        'selling_option_kind': 'measured',
                        'product_base_unit': 'gram',
                      },
                    ],
                  ),
                },
            ],
          }),
          200,
        );
      };

      await container
          .read(draftSyncControllerProvider.notifier)
          .synchronize(reason: DraftSyncReason.billingEntry);

      final lines = await (db.select(
        db.billLines,
      )..where((t) => t.billId.equals('bill-local'))).get();
      expect(lines, hasLength(1));
      expect(lines.single.unitPricePaise, 1200);
      expect(lines.single.lineTotalPaise, 1080);
      expect(log, contains('snapshot:billingEntry'));
    },
  );

  group('synchronizeForCheckout drains ordered work to the target', () {
    test('pushes ordered batches until the target bill is clear', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      await seedPendingOps('bill-pre', 101);
      await seedPendingOps('bill-target', 1, startSequence: 102);
      pushHandler = (call, request) async => acknowledgeAll(request);

      final ok = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronizeForCheckout('bill-target');

      expect(ok, isTrue);
      expect(pushBodies, hasLength(2));
      final first = (pushBodies[0]['operations'] as List)
          .cast<Map<String, dynamic>>();
      final second = (pushBodies[1]['operations'] as List)
          .cast<Map<String, dynamic>>();
      expect(first, hasLength(100));
      expect(second, hasLength(2));
      expect(
        [...first, ...second].map((op) => op['device_sequence']),
        orderedEquals(List<int>.generate(102, (i) => i + 1)),
      );
      expect(second.map((op) => op['bill_id']), contains('bill-target'));
      expect(
        await container
            .read(draftOutboxStoreProvider)
            .billIdsWithOutstandingOperations(),
        isNot(contains('bill-target')),
      );
      expect(log, containsAllInOrder(['push', 'push', 'pull']));
      // The checkout drain no longer waits on a catalogue check.
      expect(log.where((event) => event.startsWith('snapshot:')), isEmpty);
    });

    test('a bill the server confirmed is paid without a bill-list pull', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      await createDraft(container, 'bill-target');
      // The acknowledgement carries the bill's number, as the server sends it.
      pushHandler = (call, request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final sent = (body['operations'] as List).cast<Map<String, dynamic>>();
        return http.Response(
          jsonEncode({
            'results': [
              for (final op in sent)
                {
                  'operation_id': op['operation_id'],
                  'status': 'applied',
                  'bill_id': op['bill_id'],
                  'server_version': 1,
                  'number': 7,
                },
            ],
          }),
          200,
        );
      };

      final ok = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronizeForCheckout('bill-target');

      expect(ok, isTrue);
      expect(log, ['authorize', 'push']);
    });

    test(
      'returns false without pushing when authorization is unavailable',
      () async {
        final container = createContainer(authorize: () async => null);
        addTearDown(container.dispose);
        await seedPendingOps('bill-target', 1);

        final ok = await container
            .read(draftSyncControllerProvider.notifier)
            .synchronizeForCheckout('bill-target');

        expect(ok, isFalse);
        expect(pushBodies, isEmpty);
        expect(log, isNot(contains('push')));
      },
    );

    test('returns false when a batch cannot reach the server', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      await seedPendingOps('bill-target', 1);
      pushHandler = (call, request) async =>
          http.Response('{"detail":"boom"}', 500);

      final ok = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronizeForCheckout('bill-target');

      expect(ok, isFalse);
      expect(log.where((event) => event == 'push'), hasLength(1));
      expect((await ops()).single.retryState, 'pending');
    });

    for (final status in ['rejected', 'conflict']) {
      test('returns false when the target operation is $status', () async {
        final container = createContainer();
        addTearDown(container.dispose);
        await seedPendingOps('bill-target', 1);
        pushHandler = (call, request) async => http.Response(
          jsonEncode({
            'results': [
              {
                'operation_id': 'bill-target-op-1',
                'status': status,
                'bill_id': 'bill-target',
                'error_code': 'blocked',
                'error_message': 'Not synchronizable.',
              },
            ],
          }),
          200,
        );

        final ok = await container
            .read(draftSyncControllerProvider.notifier)
            .synchronizeForCheckout('bill-target');

        expect(ok, isFalse);
        expect(
          await container
              .read(draftOutboxStoreProvider)
              .billIdsWithOutstandingOperations(),
          contains('bill-target'),
        );
      });
    }

    test(
      'returns false without looping when the server acknowledges nothing',
      () async {
        final container = createContainer();
        addTearDown(container.dispose);
        await seedPendingOps('bill-target', 1);
        pushHandler = (call, request) async =>
            http.Response(jsonEncode({'results': <Object>[]}), 200);

        final ok = await container
            .read(draftSyncControllerProvider.notifier)
            .synchronizeForCheckout('bill-target');

        expect(ok, isFalse);
        expect(pushCalls, 1);
      },
    );

    test('enforces the checkout batch cap', () async {
      final container = createContainer();
      addTearDown(container.dispose);
      await seedPendingOps(
        'bill-pre',
        DraftSyncController.maxCheckoutBatches * 100,
      );
      await seedPendingOps(
        'bill-target',
        1,
        startSequence: DraftSyncController.maxCheckoutBatches * 100 + 1,
      );
      pushHandler = (call, request) async => acknowledgeAll(request);

      final ok = await container
          .read(draftSyncControllerProvider.notifier)
          .synchronizeForCheckout('bill-target');

      expect(ok, isFalse);
      expect(pushCalls, DraftSyncController.maxCheckoutBatches);
    });

    test(
      'waits for an in-flight local-mutation run, then drains the target',
      () async {
        final container = createContainer();
        addTearDown(container.dispose);
        await createDraft(container, 'bill-a');

        final gate = Completer<void>();
        var call = 0;
        pushHandler = (callNo, request) async {
          call++;
          if (call == 1) {
            // A distinct bill's work commits while the first run is in flight.
            await createDraft(container, 'bill-target');
            await gate.future;
          }
          return acknowledgeAll(request);
        };

        final notifier = container.read(draftSyncControllerProvider.notifier);
        final localRun = notifier.synchronize(
          reason: DraftSyncReason.localMutation,
          billId: 'bill-a',
        );
        final checkout = notifier.synchronizeForCheckout('bill-target');
        gate.complete();

        await localRun;
        expect(await checkout, isTrue);

        expect(pushBodies, hasLength(2));
        final first = (pushBodies[0]['operations'] as List)
            .cast<Map<String, dynamic>>();
        final second = (pushBodies[1]['operations'] as List)
            .cast<Map<String, dynamic>>();
        expect(first.map((op) => op['bill_id']), everyElement('bill-a'));
        expect(second.map((op) => op['bill_id']), contains('bill-target'));
      },
    );

    test(
      'normal synchronization requested during checkout waits for checkout',
      () async {
        final container = createContainer();
        addTearDown(container.dispose);
        await createDraft(container, 'bill-target');

        final gate = Completer<void>();
        final checkoutPushEntered = Completer<void>();
        late DraftOutboxOperationRow normalOp;
        pushHandler = (call, request) async {
          if (call == 0) {
            // A distinct bill's work commits while the checkout drain holds the
            // only active push, so a normal run would have work to interleave.
            normalOp = await createDraft(container, 'bill-normal');
            checkoutPushEntered.complete();
            await gate.future;
          }
          return acknowledgeAll(request);
        };

        final notifier = container.read(draftSyncControllerProvider.notifier);
        final checkout = notifier.synchronizeForCheckout('bill-target');
        await checkoutPushEntered.future;
        final normal = notifier.synchronize(
          reason: DraftSyncReason.manualRetry,
        );

        // The normal run must wait behind checkout instead of starting its own
        // push (and its recoverSending must not yank the checkout batch).
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(pushCalls, 1);
        expect(notifier.state.isSynchronizing, isTrue);

        gate.complete();
        expect(await checkout, isTrue);
        await normal;
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(notifier.state.isSynchronizing, isFalse);
        expect(pushBodies, hasLength(2));
        expect(log, [
          'authorize',
          'push',
          'pull',
          'authorize',
          'push',
          'pull',
          'snapshot:followUp',
        ]);
        final checkoutOps = (pushBodies[0]['operations'] as List)
            .cast<Map<String, dynamic>>();
        final normalOps = (pushBodies[1]['operations'] as List)
            .cast<Map<String, dynamic>>();
        expect(
          checkoutOps.map((op) => op['bill_id']),
          everyElement('bill-target'),
        );
        expect(
          normalOps.map((op) => op['operation_id']),
          contains(normalOp.operationId.toString()),
        );
      },
    );

    test(
      'checkout requested during a normal run waits, then drains the target',
      () async {
        final container = createContainer();
        addTearDown(container.dispose);
        await createDraft(container, 'bill-a');

        final gate = Completer<void>();
        final normalPushEntered = Completer<void>();
        pushHandler = (call, request) async {
          if (call == 0) {
            // The checkout target's work commits while the normal run holds the
            // only active push.
            await createDraft(container, 'bill-target');
            normalPushEntered.complete();
            await gate.future;
          }
          return acknowledgeAll(request);
        };

        final notifier = container.read(draftSyncControllerProvider.notifier);
        final normal = notifier.synchronize(
          reason: DraftSyncReason.localMutation,
          billId: 'bill-a',
        );
        await normalPushEntered.future;
        final checkout = notifier.synchronizeForCheckout('bill-target');

        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(pushCalls, 1);
        expect(notifier.state.isSynchronizing, isTrue);

        gate.complete();
        await normal;
        expect(await checkout, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(notifier.state.isSynchronizing, isFalse);
        expect(pushBodies, hasLength(2));
        final first = (pushBodies[0]['operations'] as List)
            .cast<Map<String, dynamic>>();
        final second = (pushBodies[1]['operations'] as List)
            .cast<Map<String, dynamic>>();
        expect(first.map((op) => op['bill_id']), everyElement('bill-a'));
        expect(second.map((op) => op['bill_id']), contains('bill-target'));
        expect(log, containsAllInOrder(['push', 'pull', 'push']));
      },
    );
  });
}
