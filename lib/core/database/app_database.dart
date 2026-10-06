import 'package:drift/drift.dart';

part 'app_database.g.dart';

@DataClassName('ProductRow')
class Products extends Table {
  TextColumn get id => text()();
  TextColumn get barcode => text().nullable().unique()();
  TextColumn get name => text()();
  TextColumn get imagePath => text().nullable()();
  TextColumn get category => text().nullable()();
  IntColumn get costPricePaise => integer()();
  IntColumn get defaultSellingPricePaise => integer()();
  TextColumn get baseUnit => text()();
  IntColumn get stockBaseQuantity => integer().withDefault(const Constant(0))();
  IntColumn get lowStockThresholdBaseQuantity => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SellingOptionRow')
class SellingOptions extends Table {
  TextColumn get id => text()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.cascade)();
  TextColumn get label => text()();
  IntColumn get baseUnitsPerInputUnit => integer()();
  IntColumn get pricePaise => integer()();
  IntColumn get pricedBaseQuantity => integer()();
  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('StockTransactionRow')
class StockTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  IntColumn get deltaBaseQuantity => integer()();
  TextColumn get type => text()();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Products, SellingOptions, StockTransactions])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
