import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';

void main() {
  test(
    'migrating v2 database to v3 preserves data and sets defaults',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('drift_mig_test');
      final dbFile = File('${tempDir.path}/test_v2.db');
      final rawSqlite = sqlite3.open(dbFile.path);

      rawSqlite.execute('''
      CREATE TABLE products (
        id TEXT NOT NULL PRIMARY KEY,
        barcode TEXT UNIQUE,
        name TEXT NOT NULL,
        image_path TEXT,
        category TEXT,
        cost_price_paise INTEGER NOT NULL,
        default_selling_price_paise INTEGER NOT NULL,
        base_unit TEXT NOT NULL,
        stock_base_quantity INTEGER NOT NULL DEFAULT 0,
        low_stock_threshold_base_quantity INTEGER,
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
        sort_order INTEGER NOT NULL
      );
      CREATE TABLE stock_transactions (
        id TEXT NOT NULL PRIMARY KEY,
        product_id TEXT NOT NULL REFERENCES products(id),
        delta_base_quantity INTEGER NOT NULL,
        type TEXT NOT NULL,
        reason TEXT,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE bills (
        id TEXT NOT NULL PRIMARY KEY,
        number INTEGER NOT NULL UNIQUE,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        completed_at INTEGER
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
        created_at INTEGER NOT NULL
      );
      PRAGMA user_version = 2;
    ''');

      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      rawSqlite.execute('''
      INSERT INTO products (id, barcode, name, cost_price_paise, default_selling_price_paise, base_unit, stock_base_quantity, created_at, updated_at)
      VALUES ('p-1', '123456', 'Old Biscuit', 500, 1000, 'piece', 50, $nowSec, $nowSec);

      INSERT INTO bills (id, number, status, created_at, updated_at, completed_at)
      VALUES ('b-draft', 1, 'draft', $nowSec, $nowSec, NULL);

      INSERT INTO bills (id, number, status, created_at, updated_at, completed_at)
      VALUES ('b-done', 2, 'completed', $nowSec, $nowSec, $nowSec);

      INSERT INTO bill_lines (id, bill_id, product_id, product_name, selling_option_id, selling_option_label, base_units_per_input_unit, base_quantity, unit_price_paise, priced_base_quantity, line_total_paise, created_at)
      VALUES ('line-1', 'b-draft', 'p-1', 'Old Biscuit', 'opt-1', 'piece', 1, 2, 1000, 1, 2000, $nowSec);
    ''');

      rawSqlite.dispose();

      // Open through AppDatabase which should run migration to v3
      final appDb = AppDatabase(NativeDatabase(dbFile));
      final repo = DriftBillingRepository(appDb);

      final draft = await repo.getById('b-draft');
      expect(draft, isNotNull);
      expect(draft!.displayName, isNull);
      expect(draft.version, 1);
      expect(draft.lines, hasLength(1));
      expect(draft.lines.single.productName, 'Old Biscuit');

      final completed = await repo.getById('b-done');
      expect(completed, isNotNull);
      expect(completed!.status, BillStatus.completed);
      expect(completed.settlement, isNull);
      expect(completed.customer, isNull);
      expect(completed.displayName, isNull);
      expect(completed.version, 1);

      await appDb.close();
      await tempDir.delete(recursive: true);
    },
  );
}
