import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:unknown/core/database/app_database.dart';

/// The exact schema drift created at version 6, before offline billing.
const _schemaV6 = '''
CREATE TABLE products (
  id TEXT NOT NULL PRIMARY KEY,
  barcode TEXT UNIQUE,
  name TEXT NOT NULL,
  image_path TEXT,
  category TEXT,
  cost_price_paise INTEGER NOT NULL,
  cost_basis_base_quantity INTEGER,
  default_selling_price_paise INTEGER NOT NULL,
  base_unit TEXT NOT NULL,
  stock_base_quantity INTEGER NOT NULL DEFAULT 0,
  low_stock_threshold_base_quantity INTEGER,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  deactivated_at INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE TABLE selling_options (
  id TEXT NOT NULL PRIMARY KEY,
  product_id TEXT NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  label TEXT NOT NULL,
  base_units_per_input_unit INTEGER NOT NULL,
  price_paise INTEGER NOT NULL,
  priced_base_quantity INTEGER NOT NULL,
  sort_order INTEGER NOT NULL,
  kind TEXT NOT NULL DEFAULT 'fixed',
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  barcode TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER,
  updated_at INTEGER
);
CREATE TABLE stock_transactions (
  id TEXT NOT NULL PRIMARY KEY,
  product_id TEXT NOT NULL REFERENCES products(id),
  delta_base_quantity INTEGER NOT NULL,
  type TEXT NOT NULL,
  reason TEXT,
  created_at INTEGER NOT NULL,
  receipt_kind TEXT,
  receipt_selling_option_id TEXT,
  receipt_input_quantity TEXT,
  receipt_input_unit TEXT,
  receipt_unit_label TEXT,
  receipt_unit_base_quantity INTEGER,
  receipt_total_cost_paise INTEGER
);
CREATE TABLE bills (
  id TEXT NOT NULL PRIMARY KEY,
  number INTEGER NOT NULL UNIQUE,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  completed_at INTEGER,
  display_name TEXT,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE TABLE bill_lines (
  id TEXT NOT NULL PRIMARY KEY,
  bill_id TEXT NOT NULL REFERENCES bills(id) ON DELETE CASCADE,
  product_id TEXT NOT NULL REFERENCES products(id),
  product_name TEXT NOT NULL,
  selling_option_id TEXT NOT NULL,
  selling_option_label TEXT NOT NULL,
  base_units_per_input_unit INTEGER NOT NULL,
  base_quantity INTEGER NOT NULL,
  unit_price_paise INTEGER NOT NULL,
  priced_base_quantity INTEGER NOT NULL,
  line_total_paise INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  selling_option_kind TEXT NOT NULL DEFAULT 'fixed',
  product_base_unit TEXT NOT NULL DEFAULT 'piece'
);
CREATE TABLE customers (
  id TEXT NOT NULL PRIMARY KEY,
  phone_number TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE TABLE bill_settlements (
  id TEXT NOT NULL PRIMARY KEY,
  bill_id TEXT NOT NULL UNIQUE REFERENCES bills(id) ON DELETE CASCADE,
  method TEXT NOT NULL,
  status TEXT NOT NULL,
  amount_due_paise INTEGER NOT NULL,
  amount_tendered_paise INTEGER NOT NULL,
  change_due_paise INTEGER NOT NULL,
  recorded_by_user_id TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  customer_id TEXT REFERENCES customers(id),
  upi_confirmation TEXT,
  upi_reference TEXT,
  credit_due_date INTEGER,
  note TEXT
);
CREATE TABLE store_payment_profiles (
  id TEXT NOT NULL PRIMARY KEY,
  version INTEGER NOT NULL DEFAULT 0,
  upi_vpa TEXT,
  upi_payee_name TEXT,
  updated_at INTEGER NOT NULL
);
CREATE TABLE sync_metadata (
  id INTEGER NOT NULL PRIMARY KEY,
  store_id TEXT NOT NULL,
  catalog_revision INTEGER,
  stock_revision INTEGER,
  embedding_revision INTEGER,
  embedding_model_id TEXT,
  embedding_dimension INTEGER,
  catalog_synced_at INTEGER,
  stock_synced_at INTEGER,
  embeddings_synced_at INTEGER
);
CREATE TABLE product_embeddings (
  image_id TEXT NOT NULL PRIMARY KEY,
  product_id TEXT NOT NULL,
  model_id TEXT NOT NULL,
  dimension INTEGER NOT NULL,
  vector BLOB NOT NULL
);
PRAGMA user_version = 6;
''';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('drift_offline_v7');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  void seedV6(Database raw, {required bool withStoreStamp}) {
    raw.execute(_schemaV6);
    final nowSec = DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000;
    raw.execute('''
    INSERT INTO products (id, barcode, name, cost_price_paise, cost_basis_base_quantity, default_selling_price_paise, base_unit, stock_base_quantity, is_active, created_at, updated_at, version)
    VALUES ('p-1', '8900001', 'Rice', 500, 10, 1000, 'kg', 42, 1, $nowSec, $nowSec, 4);

    INSERT INTO selling_options (id, product_id, label, base_units_per_input_unit, price_paise, priced_base_quantity, sort_order, kind, is_active, version)
    VALUES ('opt-1', 'p-1', 'Standard', 1, 1000, 1, 0, 'fixed', 1, 7);

    INSERT INTO stock_transactions (id, product_id, delta_base_quantity, type, created_at)
    VALUES ('tx-1', 'p-1', 42, 'opening', $nowSec);

    INSERT INTO bills (id, number, status, created_at, updated_at, completed_at, display_name, version)
    VALUES ('b-draft', 5, 'draft', $nowSec, $nowSec, NULL, 'Counter', 2);

    INSERT INTO bills (id, number, status, created_at, updated_at, completed_at, display_name, version)
    VALUES ('b-done', 4, 'completed', $nowSec, $nowSec, $nowSec, NULL, 3);

    INSERT INTO bill_lines (id, bill_id, product_id, product_name, selling_option_id, selling_option_label, base_units_per_input_unit, base_quantity, unit_price_paise, priced_base_quantity, line_total_paise, created_at, selling_option_kind, product_base_unit)
    VALUES ('line-draft', 'b-draft', 'p-1', 'Rice', 'opt-1', 'Standard', 1, 2, 1000, 1, 2000, $nowSec, 'fixed', 'kg');

    INSERT INTO bill_lines (id, bill_id, product_id, product_name, selling_option_id, selling_option_label, base_units_per_input_unit, base_quantity, unit_price_paise, priced_base_quantity, line_total_paise, created_at, selling_option_kind, product_base_unit)
    VALUES ('line-done', 'b-done', 'p-1', 'Rice', 'opt-1', 'Standard', 1, 1, 1000, 1, 1000, $nowSec, 'fixed', 'kg');

    INSERT INTO customers (id, phone_number, display_name, created_at, updated_at)
    VALUES ('c-1', '9999999999', 'Asha', $nowSec, $nowSec);

    INSERT INTO bill_settlements (id, bill_id, method, status, amount_due_paise, amount_tendered_paise, change_due_paise, recorded_by_user_id, created_at, customer_id)
    VALUES ('s-1', 'b-done', 'cash', 'paid', 1000, 1000, 0, 'u-1', $nowSec, 'c-1');

    INSERT INTO store_payment_profiles (id, version, upi_vpa, upi_payee_name, updated_at)
    VALUES ('default', 3, 'shop@upi', 'Shop', $nowSec);

    INSERT INTO product_embeddings (image_id, product_id, model_id, dimension, vector)
    VALUES ('img-1', 'p-1', 'model-a', 2, X'0000803F00000040');
    ''');
    if (withStoreStamp) {
      raw.execute('''
      INSERT INTO sync_metadata (id, store_id, catalog_revision, stock_revision, embedding_revision, embedding_model_id, embedding_dimension, catalog_synced_at, stock_synced_at, embeddings_synced_at)
      VALUES (1, 'store-A', 11, 22, 33, 'model-a', 2, $nowSec, $nowSec, $nowSec);
      ''');
    }
  }

  test(
    'v6 with a store stamp backfills store ids and keeps snapshots',
    () async {
      final dbFile = File('${tempDir.path}/cache_v6_stamped.db');
      final raw = sqlite3.open(dbFile.path);
      seedV6(raw, withStoreStamp: true);
      raw.close();

      final appDb = AppDatabase(NativeDatabase(dbFile));
      await appDb.customSelect('SELECT 1').get();
      await appDb.close();

      final after = sqlite3.open(dbFile.path);
      addTearDown(after.close);

      expect(after.select('PRAGMA user_version').single.values.first as int, 7);

      // The store stamp backfills every store-owned billing row.
      for (final table in [
        'bills',
        'bill_lines',
        'customers',
        'bill_settlements',
        'store_payment_profiles',
      ]) {
        final rows = after.select('SELECT store_id FROM $table');
        expect(
          rows.map((row) => row['store_id']),
          everyElement('store-A'),
          reason: '$table should be stamped with the cached store',
        );
      }

      // The server number is now nullable.
      final numberColumn = after
          .select('PRAGMA table_info(bills)')
          .firstWhere((row) => row['name'] == 'number');
      expect(numberColumn['notnull'], 0);
      expect(numberColumn['type'], 'INTEGER');

      // `version` was migrated to `server_version`, and the projected version
      // was seeded from it.
      final draft = after
          .select("SELECT * FROM bills WHERE id = 'b-draft'")
          .single;
      expect(draft['server_version'], 2);
      expect(draft['projected_server_version'], 2);
      expect(draft['local_ordinal'], isNull);
      expect(draft['owner_device_id'], isNull);

      final done = after
          .select("SELECT * FROM bills WHERE id = 'b-done'")
          .single;
      expect(done['server_version'], 3);
      expect(done['number'], 4);

      // Historical line and settlement financial snapshots survive untouched.
      final line = after
          .select("SELECT * FROM bill_lines WHERE id = 'line-done'")
          .single;
      expect(line['product_name'], 'Rice');
      expect(line['base_quantity'], 1);
      expect(line['line_total_paise'], 1000);
      final settlement = after
          .select("SELECT * FROM bill_settlements WHERE id = 's-1'")
          .single;
      expect(settlement['amount_due_paise'], 1000);
      expect(settlement['customer_id'], 'c-1');

      // Catalogue and embedding caches survive.
      expect(
        after
            .select("SELECT version FROM products WHERE id='p-1'")
            .single['version'],
        4,
      );
      expect(
        after
            .select("SELECT version FROM selling_options WHERE id='opt-1'")
            .single['version'],
        7,
      );
      expect(after.select('SELECT * FROM product_embeddings').length, 1);

      // The store's payment profile moved from the `default` sentinel to the
      // store id.
      final profile = after
          .select('SELECT * FROM store_payment_profiles')
          .single;
      expect(profile['store_id'], 'store-A');
      expect(profile['version'], 3);

      // The new offline working tables and indexes exist.
      final tables = after
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row['name'] as String)
          .toSet();
      expect(
        tables,
        containsAll(<String>[
          'device_identities',
          'offline_sessions',
          'draft_outbox_operations',
        ]),
      );
      final indexes = after
          .select("SELECT name FROM sqlite_master WHERE type = 'index'")
          .map((row) => row['name'] as String)
          .toSet();
      expect(
        indexes,
        containsAll(<String>[
          'bills_store_status_updated_idx',
          'draft_outbox_store_bill_seq_idx',
          'draft_outbox_retry_seq_idx',
        ]),
      );
    },
  );

  test(
    'v6 without a store stamp clears working drafts, keeps history',
    () async {
      final dbFile = File('${tempDir.path}/cache_v6_unstamped.db');
      final raw = sqlite3.open(dbFile.path);
      seedV6(raw, withStoreStamp: false);
      raw.close();

      final appDb = AppDatabase(NativeDatabase(dbFile));
      await appDb.customSelect('SELECT 1').get();
      await appDb.close();

      final after = sqlite3.open(dbFile.path);
      addTearDown(after.close);

      // The working draft and its line are cleared rather than guessed.
      expect(after.select("SELECT * FROM bills WHERE id = 'b-draft'"), isEmpty);
      expect(
        after.select("SELECT * FROM bill_lines WHERE id = 'line-draft'"),
        isEmpty,
      );

      // Historical bills survive, unstamped.
      final done = after
          .select("SELECT * FROM bills WHERE id = 'b-done'")
          .single;
      expect(done['number'], 4);
      expect(done['store_id'], '');
    },
  );

  group('v7 schema constraints', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      await db.customSelect('SELECT 1').get();
    });

    tearDown(() async {
      await db.close();
    });

    test('customer uniqueness is store-scoped', () async {
      final now = DateTime.utc(2026, 1, 1);
      CustomersCompanion customer(String id, String storeId) =>
          CustomersCompanion.insert(
            id: id,
            storeId: Value(storeId),
            phoneNumber: '9999999999',
            displayName: 'Asha',
            createdAt: now,
            updatedAt: now,
          );

      await db.into(db.customers).insert(customer('c-a', 'store-A'));
      // A different store may reuse the same phone number.
      await db.into(db.customers).insert(customer('c-b', 'store-B'));

      // The same store may not.
      await expectLater(
        db.into(db.customers).insert(customer('c-c', 'store-A')),
        throwsA(isA<SqliteException>()),
      );
    });

    test('a bill may have a null server number', () async {
      final now = DateTime.utc(2026, 1, 1);
      await db
          .into(db.bills)
          .insert(
            BillsCompanion.insert(
              id: 'draft-1',
              storeId: const Value('store-A'),
              status: 'draft',
              localOrdinal: const Value(1),
              syncState: const Value('local'),
              serverVersion: const Value(0),
              projectedServerVersion: const Value(1),
              createdAt: now,
              updatedAt: now,
            ),
          );
      final row = await (db.select(
        db.bills,
      )..where((table) => table.id.equals('draft-1'))).getSingle();
      expect(row.number, isNull);
      expect(row.localOrdinal, 1);
    });

    test('the sync state is constrained', () async {
      final now = DateTime.utc(2026, 1, 1);
      await expectLater(
        db
            .into(db.bills)
            .insert(
              BillsCompanion.insert(
                id: 'bad',
                status: 'draft',
                syncState: const Value('bogus'),
                createdAt: now,
                updatedAt: now,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('device sequence must be positive and unique per device', () async {
      final now = DateTime.utc(2026, 1, 1);
      DraftOutboxOperationsCompanion operation({
        required String id,
        required int sequence,
        String deviceId = 'device-1',
        String retryState = 'pending',
        String type = 'create',
      }) => DraftOutboxOperationsCompanion.insert(
        operationId: id,
        storeId: 'store-A',
        billId: 'bill-1',
        deviceId: deviceId,
        deviceSequence: sequence,
        operationType: type,
        payloadJson: '{}',
        requestHash: 'hash',
        retryState: Value(retryState),
        occurredAt: now,
      );

      await db
          .into(db.draftOutboxOperations)
          .insert(operation(id: 'op-1', sequence: 1));

      // A duplicate (device_id, device_sequence) is rejected...
      await expectLater(
        db
            .into(db.draftOutboxOperations)
            .insert(operation(id: 'op-2', sequence: 1)),
        throwsA(isA<SqliteException>()),
      );

      // ... and so is a non-positive sequence.
      await expectLater(
        db
            .into(db.draftOutboxOperations)
            .insert(operation(id: 'op-3', sequence: 0)),
        throwsA(isA<SqliteException>()),
      );

      // Another device may reuse the same sequence.
      await db
          .into(db.draftOutboxOperations)
          .insert(operation(id: 'op-4', sequence: 1, deviceId: 'device-2'));

      // An unknown retry state is rejected.
      await expectLater(
        db
            .into(db.draftOutboxOperations)
            .insert(operation(id: 'op-5', sequence: 5, retryState: 'bogus')),
        throwsA(isA<SqliteException>()),
      );
    });

    test('unused embedding blob round-trips untouched', () async {
      // Guards that the new schema still stores raw vector bytes verbatim.
      await db
          .into(db.productEmbeddings)
          .insert(
            ProductEmbeddingsCompanion.insert(
              imageId: 'img',
              productId: 'p',
              modelId: 'm',
              dimension: 2,
              vector: Uint8List(8),
            ),
          );
      final row = await (db.select(
        db.productEmbeddings,
      )..where((table) => table.imageId.equals('img'))).getSingle();
      expect(row.vector, hasLength(8));
    });
  });
}
