import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/offline/application/connectivity_monitor.dart';
import 'package:unknown/features/offline/application/offline_providers.dart';
import 'package:unknown/features/offline/data/device_identity_store.dart';
import 'package:unknown/features/offline/data/draft_outbox_store.dart';

class _FakeMonitor implements ConnectivityMonitor {
  _FakeMonitor({required this.hints, required this.hint});

  final Stream<bool> hints;
  final bool hint;

  @override
  Stream<bool> get onlineHints => hints;

  @override
  Future<bool> get currentHint async => hint;
}

void main() {
  test('a result set normalizes to a single boolean', () {
    expect(ConnectivityPlusMonitor.isOnline(const []), isFalse);
    expect(
      ConnectivityPlusMonitor.isOnline(const [ConnectivityResult.none]),
      isFalse,
    );
    expect(
      ConnectivityPlusMonitor.isOnline(const [ConnectivityResult.wifi]),
      isTrue,
    );
    expect(
      ConnectivityPlusMonitor.isOnline(const [
        ConnectivityResult.mobile,
        ConnectivityResult.wifi,
      ]),
      isTrue,
    );
    expect(
      ConnectivityPlusMonitor.isOnline(const [
        ConnectivityResult.none,
        ConnectivityResult.wifi,
      ]),
      isTrue,
    );
  });

  test('onlineHints maps transports and suppresses duplicates', () async {
    final controller = StreamController<List<ConnectivityResult>>();
    addTearDown(controller.close);
    final monitor = ConnectivityPlusMonitor(
      changes: controller.stream,
      check: () async => const [ConnectivityResult.none],
    );

    final expectation = expectLater(
      monitor.onlineHints,
      emitsInOrder([false, true]),
    );

    controller.add(const [ConnectivityResult.none]);
    controller.add(const [ConnectivityResult.none]);
    controller.add(const [ConnectivityResult.wifi]);
    controller.add(const [ConnectivityResult.wifi]);
    controller.add(const [ConnectivityResult.mobile]);
    await expectation;
  });

  test('currentHint performs a one-shot check', () async {
    final online = ConnectivityPlusMonitor(
      changes: const Stream<List<ConnectivityResult>>.empty(),
      check: () async => const [ConnectivityResult.ethernet],
    );
    expect(await online.currentHint, isTrue);

    final offline = ConnectivityPlusMonitor(
      changes: const Stream<List<ConnectivityResult>>.empty(),
      check: () async => const [ConnectivityResult.none],
    );
    expect(await offline.currentHint, isFalse);
  });

  test('the connectivity provider is overridable', () async {
    final monitor = _FakeMonitor(hints: Stream.value(true), hint: false);
    final container = ProviderContainer(
      overrides: [connectivityMonitorProvider.overrideWithValue(monitor)],
    );
    addTearDown(container.dispose);

    expect(container.read(connectivityMonitorProvider), same(monitor));
    expect(await monitor.currentHint, isFalse);

    final values = <bool>[];
    container.listen(onlineHintProvider, (_, next) {
      if (next.hasValue) values.add(next.value!);
    }, fireImmediately: true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(values, contains(true));
  });

  test('a restored hint schedules recovery but never acknowledges', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await database
        .into(database.deviceIdentities)
        .insert(
          DeviceIdentitiesCompanion.insert(
            id: const Value(1),
            deviceId: 'device-1',
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );
    await database
        .into(database.draftOutboxOperations)
        .insert(
          DraftOutboxOperationsCompanion.insert(
            operationId: 'op-1',
            storeId: 'store-1',
            billId: 'bill-1',
            deviceId: 'device-1',
            deviceSequence: 1,
            operationType: 'create',
            payloadJson: '{}',
            requestHash: 'hash',
            retryState: const Value('sending'),
            occurredAt: DateTime.utc(2026, 1, 1),
          ),
        );
    final store = DraftOutboxStore(database, DeviceIdentityStore(database));

    final controller = StreamController<List<ConnectivityResult>>();
    addTearDown(controller.close);
    final monitor = ConnectivityPlusMonitor(
      changes: controller.stream,
      check: () async => const [],
    );

    // The application reacts to a restored hint only by scheduling a retry.
    final subscription = monitor.onlineHints.listen((online) async {
      if (online) await store.recoverSending();
    });
    addTearDown(subscription.cancel);

    controller.add(const [ConnectivityResult.none]);
    controller.add(const [ConnectivityResult.wifi]);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final row = await database
        .select(database.draftOutboxOperations)
        .getSingle();
    expect(row.retryState, 'pending');
  });
}
