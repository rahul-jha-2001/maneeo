import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/database/database_provider.dart';

void main() {
  late Directory tempDir;
  late File dbFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('drift_provider_test');
    dbFile = File('${tempDir.path}/retail_cache.sqlite');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });
  });

  ProviderContainer containerWith(File file) {
    return ProviderContainer(
      overrides: [
        appDatabaseOpenerProvider.overrideWithValue(
          () => AppDatabase(NativeDatabase(file)),
        ),
      ],
    );
  }

  test('reopening the same file preserves committed rows', () async {
    final first = containerWith(dbFile);
    addTearDown(first.dispose);
    final database = first.read(appDatabaseProvider);

    final now = DateTime.now().toUtc();
    await database
        .into(database.products)
        .insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Basmati Rice',
            costPricePaise: 9000,
            defaultSellingPricePaise: 12000,
            baseUnit: 'kg',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await database.close();

    final second = containerWith(dbFile);
    addTearDown(second.dispose);
    final reopened = second.read(appDatabaseProvider);

    final row = await (reopened.select(
      reopened.products,
    )..where((table) => table.id.equals('product-1'))).getSingleOrNull();

    expect(row, isNotNull);
    expect(row!.name, 'Basmati Rice');
    expect(row.costPricePaise, 9000);
  });

  test(
    'provider returns one database instance and closes it on disposal',
    () async {
      final container = containerWith(dbFile);

      final first = container.read(appDatabaseProvider);
      final second = container.read(appDatabaseProvider);
      expect(identical(first, second), isTrue);

      // Opening the database is lazy; run a query so drift has something to close.
      expect(await first.customSelect('SELECT 1').get(), hasLength(1));

      container.dispose();

      // The provider closes the database asynchronously; let the disposal and
      // the close future settle before querying the closed executor.
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        first.customSelect('SELECT 1').get(),
        throwsA(isA<StateError>()),
      );
    },
  );
}
