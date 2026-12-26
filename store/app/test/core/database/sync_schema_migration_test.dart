import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:maneeo/core/database/app_database.dart';

/// The exact schema drift created at version 5, before the sync tables existed.
const _schemaV5 = '''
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
  updated_at INTEGER NOT NULL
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
  barcode TEXT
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
PRAGMA user_version = 5;
''';

void main() {
  group('v5 to v6 file migration', () {
    test('preserves every cached row and adds safe sync defaults', () async {
      final tempDir = await Directory.systemTemp.createTemp('drift_sync_v6');
      final dbFile = File('${tempDir.path}/cache_v5.db');
      final raw = sqlite3.open(dbFile.path);
      raw.execute(_schemaV5);

      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      raw.execute('''
      INSERT INTO products (
        id, barcode, name, image_path, category, cost_price_paise,
        cost_basis_base_quantity, default_selling_price_paise, base_unit,
        stock_base_quantity, low_stock_threshold_base_quantity, is_active,
        deactivated_at, created_at, updated_at
      ) VALUES (
        'p-v5', '8901234567890', 'V5 Biscuit', '/img/p.png', 'snacks', 500,
        10, 1000, 'piece', 42, 5, 1, NULL, $nowSec, $nowSec
      );

      INSERT INTO selling_options (
        id, product_id, label, base_units_per_input_unit, price_paise,
        priced_base_quantity, sort_order, kind, is_active, barcode
      ) VALUES (
        'opt-v5', 'p-v5', 'Standard', 1, 1000, 1, 0, 'fixed', 1, 'OPT-1'
      );

      INSERT INTO stock_transactions (
        id, product_id, delta_base_quantity, type, reason, created_at
      ) VALUES ('tx-v5', 'p-v5', 42, 'opening', 'Initial stock', $nowSec);

      INSERT INTO bills (
        id, number, status, created_at, updated_at, completed_at, display_name,
        version
      ) VALUES (
        'b-v5', 100, 'completed', $nowSec, $nowSec, $nowSec, 'Counter 1', 3
      );

      INSERT INTO bill_lines (
        id, bill_id, product_id, product_name, selling_option_id,
        selling_option_label, base_units_per_input_unit, base_quantity,
        unit_price_paise, priced_base_quantity, line_total_paise, created_at
      ) VALUES (
        'bl-v5', 'b-v5', 'p-v5', 'V5 Biscuit', 'opt-v5', 'Standard', 1, 2,
        1000, 1, 2000, $nowSec
      );

      INSERT INTO customers (id, phone_number, display_name, created_at, updated_at)
      VALUES ('c-v5', '9999999999', 'Asha', $nowSec, $nowSec);

      INSERT INTO bill_settlements (
        id, bill_id, method, status, amount_due_paise, amount_tendered_paise,
        change_due_paise, recorded_by_user_id, created_at, customer_id
      ) VALUES (
        's-v5', 'b-v5', 'cash', 'settled', 2000, 2000, 0, 'u-v5', $nowSec,
        'c-v5'
      );
      ''');
      raw.close();

      // Opening through AppDatabase must run the v5 -> v6 migration.
      final appDb = AppDatabase(NativeDatabase(dbFile));
      await appDb.customSelect('SELECT 1').get();
      await appDb.close();

      final after = sqlite3.open(dbFile.path);
      addTearDown(() {
        after.close();
        tempDir.deleteSync(recursive: true);
      });

      final version =
          after.select('PRAGMA user_version').single.values.first as int;
      expect(version, 11);

      // The new sync tables exist.
      final tableNames = after
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row['name'] as String)
          .toSet();
      expect(
        tableNames,
        containsAll(<String>['sync_metadata', 'product_embeddings']),
      );

      // Products survive with the migration-safe version default.
      final product = after
          .select("SELECT * FROM products WHERE id = 'p-v5'")
          .single;
      expect(product['barcode'], '8901234567890');
      expect(product['name'], 'V5 Biscuit');
      expect(product['image_path'], '/img/p.png');
      expect(product['category'], 'snacks');
      expect(product['cost_price_paise'], 500);
      expect(product['cost_basis_base_quantity'], 10);
      expect(product['default_selling_price_paise'], 1000);
      expect(product['base_unit'], 'piece');
      expect(product['stock_base_quantity'], 42);
      expect(product['low_stock_threshold_base_quantity'], 5);
      expect(product['is_active'], 1);
      expect(product['deactivated_at'], isNull);
      expect(product['created_at'], nowSec);
      expect(product['updated_at'], nowSec);
      expect(product['version'], 1);
      expect(product['hsn_code'], isNull);
      expect(product['committed_base_quantity'], 0);

      // Selling options survive; new columns are nullable-safe.
      final option = after
          .select("SELECT * FROM selling_options WHERE id = 'opt-v5'")
          .single;
      expect(option['product_id'], 'p-v5');
      expect(option['label'], 'Standard');
      expect(option['base_units_per_input_unit'], 1);
      expect(option['price_paise'], 1000);
      expect(option['priced_base_quantity'], 1);
      expect(option['sort_order'], 0);
      expect(option['kind'], 'fixed');
      expect(option['is_active'], 1);
      expect(option['barcode'], 'OPT-1');
      expect(option['version'], 1);
      expect(option['created_at'], isNull);
      expect(option['updated_at'], isNull);

      // Historical billing data is untouched.
      final bill = after.select("SELECT * FROM bills WHERE id = 'b-v5'").single;
      expect(bill['number'], 100);
      expect(bill['status'], 'completed');
      expect(bill['completed_at'], nowSec);
      expect(bill['display_name'], 'Counter 1');
      expect(bill['server_version'], 3);

      final line = after
          .select("SELECT * FROM bill_lines WHERE id = 'bl-v5'")
          .single;
      expect(line['bill_id'], 'b-v5');
      expect(line['product_id'], 'p-v5');
      expect(line['product_name'], 'V5 Biscuit');
      expect(line['selling_option_label'], 'Standard');
      expect(line['base_quantity'], 2);
      expect(line['line_total_paise'], 2000);
      expect(line['selling_option_kind'], 'fixed');
      expect(line['product_base_unit'], 'piece');

      final customer = after
          .select("SELECT * FROM customers WHERE id = 'c-v5'")
          .single;
      expect(customer['phone_number'], '9999999999');
      expect(customer['display_name'], 'Asha');

      final settlement = after
          .select("SELECT * FROM bill_settlements WHERE id = 's-v5'")
          .single;
      expect(settlement['bill_id'], 'b-v5');
      expect(settlement['method'], 'cash');
      expect(settlement['status'], 'settled');
      expect(settlement['amount_due_paise'], 2000);
      expect(settlement['customer_id'], 'c-v5');

      final transaction = after
          .select("SELECT * FROM stock_transactions WHERE id = 'tx-v5'")
          .single;
      expect(transaction['delta_base_quantity'], 42);
      expect(transaction['type'], 'opening');
      expect(transaction['receipt_selling_price_paise'], isNull);
      expect(transaction['receipt_selling_price_basis_base_quantity'], isNull);
      expect(transaction['receipt_primary_selling_option_id'], isNull);
    });
  });

  group('schema v6 constraints and indexes', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      await db.customSelect('SELECT 1').get();
    });

    tearDown(() async {
      await db.close();
    });

    test('sync metadata is a singleton keyed by id 1', () async {
      await db
          .into(db.syncMetadata)
          .insert(
            SyncMetadataCompanion.insert(
              id: const Value(1),
              storeId: 'store-1',
              catalogRevision: const Value(11),
              stockRevision: const Value(22),
              embeddingRevision: const Value(33),
              embeddingModelId: const Value('model-a'),
              embeddingDimension: const Value(384),
            ),
          );

      final rows = await db.select(db.syncMetadata).get();
      expect(rows, hasLength(1));
      expect(rows.single.id, 1);
      expect(rows.single.storeId, 'store-1');
      expect(rows.single.catalogRevision, 11);
      expect(rows.single.stockRevision, 22);
      expect(rows.single.embeddingRevision, 33);
      expect(rows.single.embeddingModelId, 'model-a');
      expect(rows.single.embeddingDimension, 384);
      expect(rows.single.catalogSyncedAt, isNull);

      final singleton = await (db.select(
        db.syncMetadata,
      )..where((t) => t.id.equals(1))).getSingle();
      expect(singleton.storeId, 'store-1');
    });

    test('imageId is unique across embeddings', () async {
      await db
          .into(db.productEmbeddings)
          .insert(
            ProductEmbeddingsCompanion.insert(
              imageId: 'img-1',
              productId: 'p-1',
              modelId: 'model-a',
              dimension: 2,
              vector: Uint8List(8),
            ),
          );

      await expectLater(
        db
            .into(db.productEmbeddings)
            .insert(
              ProductEmbeddingsCompanion.insert(
                imageId: 'img-1',
                productId: 'p-1',
                modelId: 'model-a',
                dimension: 2,
                vector: Uint8List(8),
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
      'vector BLOB round-trips byte-for-byte as little-endian float32',
      () async {
        final data = ByteData(16);
        data.setFloat32(0, 1.0, Endian.little);
        data.setFloat32(4, 2.5, Endian.little);
        data.setFloat32(8, -3.25, Endian.little);
        data.setFloat32(12, 0.0, Endian.little);
        final vector = data.buffer.asUint8List();

        await db
            .into(db.productEmbeddings)
            .insert(
              ProductEmbeddingsCompanion.insert(
                imageId: 'img-bytes',
                productId: 'p-1',
                modelId: 'model-a',
                dimension: 4,
                vector: vector,
              ),
            );

        final row = await (db.select(
          db.productEmbeddings,
        )..where((t) => t.imageId.equals('img-bytes'))).getSingle();
        expect(row.dimension, 4);
        expect(row.vector, isA<Uint8List>());
        expect(row.vector, equals(vector));
        expect(row.vector, hasLength(vector.length));

        final decoded = ByteData.sublistView(row.vector);
        expect(decoded.getFloat32(0, Endian.little), 1.0);
        expect(decoded.getFloat32(4, Endian.little), 2.5);
        expect(decoded.getFloat32(8, Endian.little), -3.25);
        expect(decoded.getFloat32(12, Endian.little), 0.0);
      },
    );

    test(
      'persisted non-default product and option versions are preserved',
      () async {
        final now = DateTime.utc(2026, 1, 1);
        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                id: 'p-versioned',
                name: 'Versioned',
                costPricePaise: 100,
                defaultSellingPricePaise: 200,
                baseUnit: 'piece',
                createdAt: now,
                updatedAt: now,
                version: const Value(7),
              ),
            );
        await db
            .into(db.sellingOptions)
            .insert(
              SellingOptionsCompanion.insert(
                id: 'opt-versioned',
                productId: 'p-versioned',
                label: 'Standard',
                baseUnitsPerInputUnit: 1,
                pricePaise: 200,
                pricedBaseQuantity: 1,
                sortOrder: 0,
                version: const Value(5),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );

        final product = await (db.select(
          db.products,
        )..where((t) => t.id.equals('p-versioned'))).getSingle();
        expect(product.version, 7);

        final option = await (db.select(
          db.sellingOptions,
        )..where((t) => t.id.equals('opt-versioned'))).getSingle();
        expect(option.version, 5);
        expect(option.createdAt?.toUtc(), now.toUtc());
        expect(option.updatedAt?.toUtc(), now.toUtc());
      },
    );

    test('hot-path indexes exist with the expected columns', () async {
      Future<List<String>> indexColumns(String index) async {
        final rows = await db.customSelect('PRAGMA index_info($index)').get();
        return rows.map((row) => row.read<String>('name')).toList();
      }

      final names =
          (await db
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE type = 'index'",
                  )
                  .get())
              .map((row) => row.read<String>('name'))
              .toSet();

      expect(
        names,
        containsAll(<String>[
          'products_barcode_idx',
          'products_active_name_idx',
          'selling_options_barcode_idx',
          'selling_options_product_active_sort_idx',
          'product_embeddings_product_model_idx',
        ]),
      );

      expect(
        await indexColumns('products_active_name_idx'),
        orderedEquals(<String>['is_active', 'name']),
      );
      expect(
        await indexColumns('selling_options_product_active_sort_idx'),
        orderedEquals(<String>['product_id', 'is_active', 'sort_order']),
      );
      expect(
        await indexColumns('product_embeddings_product_model_idx'),
        orderedEquals(<String>['product_id', 'model_id']),
      );

      // A barcode lookup can use an index rather than a full table scan.
      final plan = await db
          .customSelect(
            "EXPLAIN QUERY PLAN SELECT id FROM products "
            "WHERE barcode = '8901234567890'",
          )
          .get();
      final details = plan.map((row) => row.read<String>('detail')).join(' ');
      expect(details.toUpperCase(), contains('USING INDEX'));
    });
  });

  group('v10 to v11 file migration', () {
    test('schema 10 database migrates to 11 with committed 0', () async {
      final tempDir = await Directory.systemTemp.createTemp('drift_sync_v11');
      final dbFile = File('${tempDir.path}/cache_v10.db');
      // Build a current database, then take the new column away and stamp it
      // as version 10, which is exactly what a v10 install looks like.
      final first = AppDatabase(NativeDatabase(dbFile));
      await first.customSelect('SELECT 1').get();
      await first.customStatement(
        "INSERT INTO products (id, name, cost_price_paise, "
        "default_selling_price_paise, base_unit, stock_base_quantity, "
        "created_at, updated_at) VALUES ('p10', 'V10 Rice', 1, 2, 'gram', "
        "900, 1, 1)",
      );
      await first.customStatement(
        'ALTER TABLE products DROP COLUMN committed_base_quantity',
      );
      await first.customStatement('PRAGMA user_version = 10');
      await first.close();

      final appDb = AppDatabase(NativeDatabase(dbFile));
      await appDb.customSelect('SELECT 1').get();
      await appDb.close();

      final after = sqlite3.open(dbFile.path);
      addTearDown(() {
        after.close();
        tempDir.deleteSync(recursive: true);
      });
      expect(
        after.select('PRAGMA user_version').single.values.first as int,
        11,
      );
      final product = after
          .select("SELECT * FROM products WHERE id = 'p10'")
          .single;
      expect(product['stock_base_quantity'], 900);
      expect(product['committed_base_quantity'], 0);
    });
  });
}
