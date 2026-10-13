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
  IntColumn get costBasisBaseQuantity => integer().nullable()();
  IntColumn get defaultSellingPricePaise => integer()();
  TextColumn get baseUnit => text()();
  IntColumn get stockBaseQuantity => integer().withDefault(const Constant(0))();
  IntColumn get lowStockThresholdBaseQuantity => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get deactivatedAt => dateTime().nullable()();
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
  TextColumn get kind => text().withDefault(const Constant('fixed'))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get barcode => text().nullable()();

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
  TextColumn get receiptKind => text().nullable()();
  TextColumn get receiptSellingOptionId => text().nullable()();
  TextColumn get receiptInputQuantity => text().nullable()();
  TextColumn get receiptInputUnit => text().nullable()();
  TextColumn get receiptUnitLabel => text().nullable()();
  IntColumn get receiptUnitBaseQuantity => integer().nullable()();
  IntColumn get receiptTotalCostPaise => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BillRow')
class Bills extends Table {
  TextColumn get id => text()();
  IntColumn get number => integer().unique()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get displayName => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BillLineRow')
class BillLines extends Table {
  TextColumn get id => text()();
  TextColumn get billId =>
      text().references(Bills, #id, onDelete: KeyAction.cascade)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get productName => text()();
  TextColumn get sellingOptionId => text()();
  TextColumn get sellingOptionLabel => text()();
  IntColumn get baseUnitsPerInputUnit => integer()();
  IntColumn get baseQuantity => integer()();
  IntColumn get unitPricePaise => integer()();
  IntColumn get pricedBaseQuantity => integer()();
  IntColumn get lineTotalPaise => integer()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get sellingOptionKind =>
      text().withDefault(const Constant('fixed'))();
  TextColumn get productBaseUnit =>
      text().withDefault(const Constant('piece'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('CustomerRow')
class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get phoneNumber => text().unique()();
  TextColumn get displayName => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('BillSettlementRow')
class BillSettlements extends Table {
  TextColumn get id => text()();
  TextColumn get billId =>
      text().unique().references(Bills, #id, onDelete: KeyAction.cascade)();
  TextColumn get method => text()();
  TextColumn get status => text()();
  IntColumn get amountDuePaise => integer()();
  IntColumn get amountTenderedPaise => integer()();
  IntColumn get changeDuePaise => integer()();
  TextColumn get recordedByUserId => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get customerId => text().nullable().references(Customers, #id)();
  TextColumn get upiConfirmation => text().nullable()();
  TextColumn get upiReference => text().nullable()();
  DateTimeColumn get creditDueDate => dateTime().nullable()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('StorePaymentProfileRow')
class StorePaymentProfiles extends Table {
  TextColumn get id => text()();
  IntColumn get version => integer().withDefault(const Constant(0))();
  TextColumn get upiVpa => text().nullable()();
  TextColumn get upiPayeeName => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Products,
    SellingOptions,
    StockTransactions,
    Bills,
    BillLines,
    Customers,
    BillSettlements,
    StorePaymentProfiles,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.createTable(bills);
        await migrator.createTable(billLines);
      }
      if (from < 3) {
        await migrator.addColumn(bills, bills.displayName);
        await migrator.addColumn(bills, bills.version);
        await migrator.createTable(customers);
        await migrator.createTable(billSettlements);
        await migrator.createTable(storePaymentProfiles);
      }
      if (from < 4) {
        await migrator.addColumn(products, products.costBasisBaseQuantity);
        await migrator.addColumn(sellingOptions, sellingOptions.kind);
        await migrator.addColumn(sellingOptions, sellingOptions.isActive);
        await migrator.addColumn(sellingOptions, sellingOptions.barcode);
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptKind,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptSellingOptionId,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptInputQuantity,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptInputUnit,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptUnitLabel,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptUnitBaseQuantity,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptTotalCostPaise,
        );
        await migrator.addColumn(billLines, billLines.sellingOptionKind);
        await migrator.addColumn(billLines, billLines.productBaseUnit);
      }
      if (from < 5) {
        await migrator.addColumn(products, products.isActive);
        await migrator.addColumn(products, products.deactivatedAt);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
