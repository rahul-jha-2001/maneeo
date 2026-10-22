import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';

void main() {
  test(
    'migrating v2 database preserves history and clears unstamped drafts',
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
      VALUES ('line-1', 'b-done', 'p-1', 'Old Biscuit', 'opt-1', 'piece', 1, 2, 1000, 1, 2000, $nowSec);
    ''');

      rawSqlite.close();

      // Open through AppDatabase which should run the full migration to v7.
      final appDb = AppDatabase(NativeDatabase(dbFile));
      final repo = DriftBillingRepository(appDb);

      // A v2 database carries no store stamp, so its working drafts cannot be
      // attributed to a store and are cleared rather than guessed.
      expect(await repo.getById('b-draft'), isNull);

      // Historical (completed) bills and their financial line snapshots survive
      // untouched.
      final completed = await repo.getById('b-done');
      expect(completed, isNotNull);
      expect(completed!.status, BillStatus.completed);
      expect(completed.displayName, isNull);
      expect(completed.version, 1);
      expect(completed.lines, hasLength(1));
      expect(completed.lines.single.productName, 'Old Biscuit');
      expect(completed.lines.single.lineTotalPaise, 2000);
      expect(completed.settlement, isNull);
      expect(completed.customer, isNull);

      await appDb.close();
      await tempDir.delete(recursive: true);
    },
  );

  test('migrating v3 database to v4 adds product, option, ledger and bill line columns', () async {
    final tempDir = await Directory.systemTemp.createTemp('drift_mig_v4_test');
    final dbFile = File('${tempDir.path}/test_v3.db');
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
        created_at INTEGER NOT NULL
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
      PRAGMA user_version = 3;
    ''');

    final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    rawSqlite.execute('''
      INSERT INTO products (id, barcode, name, cost_price_paise, default_selling_price_paise, base_unit, stock_base_quantity, created_at, updated_at)
      VALUES ('p-v3', '8901111111111', 'V3 Product', 500, 1000, 'piece', 10, $nowSec, $nowSec);

      INSERT INTO selling_options (id, product_id, label, base_units_per_input_unit, price_paise, priced_base_quantity, sort_order)
      VALUES ('opt-v3', 'p-v3', 'Standard', 1, 1000, 1, 0);

      INSERT INTO stock_transactions (id, product_id, delta_base_quantity, type, reason, created_at)
      VALUES ('tx-v3', 'p-v3', 10, 'opening', 'Initial', $nowSec);

      INSERT INTO bills (id, number, status, created_at, updated_at, display_name, version)
      VALUES ('b-v3', 10, 'completed', $nowSec, $nowSec, 'Table 1', 1);

      INSERT INTO bill_lines (id, bill_id, product_id, product_name, selling_option_id, selling_option_label, base_units_per_input_unit, base_quantity, unit_price_paise, priced_base_quantity, line_total_paise, created_at)
      VALUES ('bl-v3', 'b-v3', 'p-v3', 'V3 Product', 'opt-v3', 'Standard', 1, 1, 1000, 1, 1000, $nowSec);
    ''');
    rawSqlite.close();

    // Open through AppDatabase which should run migration to v4
    final appDb = AppDatabase(NativeDatabase(dbFile));
    // Force database to open and trigger onUpgrade
    await appDb.customSelect('SELECT 1').get();

    final sqliteAfter = sqlite3.open(dbFile.path);
    final pragmaVersion =
        sqliteAfter.select('PRAGMA user_version').first.values.first as int;
    expect(pragmaVersion, 10);

    final productRow = sqliteAfter
        .select("SELECT * FROM products WHERE id = 'p-v3'")
        .first;
    expect(productRow['cost_basis_base_quantity'], isNull);
    // v5: existing products become active and carry no deactivation time.
    expect(productRow['is_active'], 1);
    expect(productRow['deactivated_at'], isNull);

    final optionRow = sqliteAfter
        .select("SELECT * FROM selling_options WHERE id = 'opt-v3'")
        .first;
    expect(optionRow['kind'], 'fixed');
    expect(optionRow['is_active'], 1);
    expect(optionRow['barcode'], isNull);

    final txRow = sqliteAfter
        .select("SELECT * FROM stock_transactions WHERE id = 'tx-v3'")
        .first;
    expect(txRow['receipt_kind'], isNull);
    expect(txRow['receipt_selling_option_id'], isNull);
    expect(txRow['receipt_input_quantity'], isNull);
    expect(txRow['receipt_input_unit'], isNull);
    expect(txRow['receipt_unit_label'], isNull);
    expect(txRow['receipt_unit_base_quantity'], isNull);
    expect(txRow['receipt_total_cost_paise'], isNull);

    final lineRow = sqliteAfter
        .select("SELECT * FROM bill_lines WHERE id = 'bl-v3'")
        .first;
    expect(lineRow['selling_option_kind'], 'fixed');
    expect(lineRow['product_base_unit'], 'piece');

    sqliteAfter.close();
    await appDb.close();
    await tempDir.delete(recursive: true);
  });
}
