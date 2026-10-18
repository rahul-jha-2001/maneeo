import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/offline/data/device_identity_store.dart';

void main() {
  late AppDatabase database;
  late DeviceIdentityStore store;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    store = DeviceIdentityStore(database);
  });

  tearDown(() => database.close());

  test('repeated open returns the same installation identity', () async {
    final first = await store.getOrCreate();
    final second = await store.getOrCreate();
    final third = await DeviceIdentityStore(database).getOrCreate();

    expect(second.deviceId, first.deviceId);
    expect(third.deviceId, first.deviceId);
    expect(first.nextSequence, 1);
    expect(first.createdAt.isUtc, isTrue);

    final rows = await database.select(database.deviceIdentities).get();
    expect(rows, hasLength(1));
  });

  test('sign-out keeps the installation identity', () async {
    final before = await store.getOrCreate();

    // Sign-out erases store-owned rows and cached authorization but must not
    // touch the installation identity.
    await database.transaction(() async {
      await database.delete(database.bills).go();
      await database.delete(database.offlineSessions).go();
    });

    final after = await store.getOrCreate();

    expect(after.deviceId, before.deviceId);
    expect((await store.allocateSequence()), 1);
  });

  test('a new database (reinstall) mints a different identity', () async {
    final first = await store.getOrCreate();

    final reinstalled = AppDatabase(NativeDatabase.memory());
    addTearDown(reinstalled.close);
    final second = await DeviceIdentityStore(reinstalled).getOrCreate();

    expect(second.deviceId, isNot(first.deviceId));
  });

  test('100 concurrent allocations produce exactly 1..100', () async {
    await store.getOrCreate();

    final sequences = await Future.wait([
      for (var i = 0; i < 100; i++) store.allocateSequence(),
    ]);

    expect(sequences.toSet(), hasLength(100));
    expect(sequences..sort(), List.generate(100, (index) => index + 1));

    final identity = await store.getOrCreate();
    expect(identity.nextSequence, 101);
  });

  test('allocation requires an existing identity', () async {
    await expectLater(store.allocateSequence(), throwsStateError);
  });
}
