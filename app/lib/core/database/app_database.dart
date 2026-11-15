import 'package:drift/drift.dart';

part 'app_database.g.dart';

@TableIndex(name: 'products_barcode_idx', columns: {#barcode})
@TableIndex(name: 'products_active_name_idx', columns: {#isActive, #name})
@DataClassName('ProductRow')
class Products extends Table {
  TextColumn get id => text()();
  TextColumn get barcode => text().nullable().unique()();
  TextColumn get name => text()();
  TextColumn get imagePath => text().nullable()();
  TextColumn get category => text().nullable()();
  TextColumn get hsnCode => text().nullable()();
  IntColumn get costPricePaise => integer()();
  IntColumn get costBasisBaseQuantity => integer().nullable()();
  IntColumn get defaultSellingPricePaise => integer()();
  TextColumn get baseUnit => text()();
  IntColumn get stockBaseQuantity => integer().withDefault(const Constant(0))();

  /// Base units reserved for accepted orders. A server-owned figure, written
  /// only by stock sync; the counter uses it to warn before billing into it.
  IntColumn get committedBaseQuantity =>
      integer().withDefault(const Constant(0))();
  IntColumn get lowStockThresholdBaseQuantity => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get deactivatedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(
  name: 'selling_options_product_active_sort_idx',
  columns: {#productId, #isActive, #sortOrder},
)
@TableIndex(name: 'selling_options_barcode_idx', columns: {#barcode})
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
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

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
  IntColumn get receiptSellingPricePaise => integer().nullable()();
  IntColumn get receiptSellingPriceBasisBaseQuantity => integer().nullable()();
  TextColumn get receiptPrimarySellingOptionId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One local projection of a server bill or an unsynced local draft.
///
/// Every row is explicitly store-scoped. [number] is the server-allocated human
/// bill number and is `null` until the create operation is acknowledged;
/// [localOrdinal] is a device-local label ordinal (`New bill 3`) that is never
/// sent as the store's human bill number. [serverVersion] carries the backend
/// revision (exposed to the domain as `Bill.version`); [projectedServerVersion]
/// is the revision expected after replaying every pending local operation.
@TableIndex(
  name: 'bills_store_status_updated_idx',
  columns: {#storeId, #status, #updatedAt},
)
@DataClassName('BillRow')
class Bills extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().withDefault(const Constant(''))();
  IntColumn get number => integer().nullable().unique()();
  IntColumn get localOrdinal => integer().nullable()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get displayName => text().nullable()();
  IntColumn get serverVersion => integer().withDefault(const Constant(1))();
  IntColumn get projectedServerVersion =>
      integer().withDefault(const Constant(1))();
  TextColumn get creatorUserId => text().nullable()();
  TextColumn get ownerDeviceId => text().nullable()();
  IntColumn get lastDeviceSequence => integer().nullable()();
  TextColumn get syncState => text().withDefault(const Constant('synced'))();
  TextColumn get syncErrorCode => text().nullable()();
  DateTimeColumn get lastLocalAt => dateTime().nullable()();
  DateTimeColumn get lastServerAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {storeId, localOrdinal},
  ];

  @override
  List<String> get customConstraints => [
    "CHECK (sync_state IN ('local', 'pending', 'synced', 'conflicted'))",
  ];
}

@DataClassName('BillLineRow')
class BillLines extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().withDefault(const Constant(''))();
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
  TextColumn get storeId => text().withDefault(const Constant(''))();
  TextColumn get phoneNumber => text()();
  TextColumn get displayName => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {storeId, phoneNumber},
  ];
}

@DataClassName('BillSettlementRow')
class BillSettlements extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().withDefault(const Constant(''))();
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

/// The store's UPI payment profile, keyed by the selected store id rather than
/// the `default` sentinel used before offline billing.
@DataClassName('StorePaymentProfileRow')
class StorePaymentProfiles extends Table {
  TextColumn get storeId => text()();
  IntColumn get version => integer().withDefault(const Constant(0))();
  TextColumn get upiVpa => text().nullable()();
  TextColumn get upiPayeeName => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {storeId};
}

/// The single row describing the one currently cached store's sync state.
///
/// The primary key is always the constant singleton [id] `1`; callers must not
/// create additional rows.
@DataClassName('SyncMetadataRow')
class SyncMetadata extends Table {
  IntColumn get id => integer()();
  TextColumn get storeId => text()();
  IntColumn get catalogRevision => integer().nullable()();
  IntColumn get stockRevision => integer().nullable()();
  IntColumn get embeddingRevision => integer().nullable()();
  TextColumn get embeddingModelId => text().nullable()();
  IntColumn get embeddingDimension => integer().nullable()();
  DateTimeColumn get catalogSyncedAt => dateTime().nullable()();
  DateTimeColumn get stockSyncedAt => dateTime().nullable()();
  DateTimeColumn get embeddingsSyncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Little-endian Float32 vectors keyed by the server image identifier.
///
/// [productId] is indexed but intentionally has no hard foreign key: embeddings
/// are an independent cache that must survive a partial catalogue refresh.
@TableIndex(
  name: 'product_embeddings_product_model_idx',
  columns: {#productId, #modelId},
)
@DataClassName('ProductEmbeddingRow')
class ProductEmbeddings extends Table {
  TextColumn get imageId => text()();
  TextColumn get productId => text()();
  TextColumn get modelId => text()();
  IntColumn get dimension => integer()();
  BlobColumn get vector => blob()();

  @override
  Set<Column<Object>> get primaryKey => {imageId};
}

/// The installation's persistent random UUID and monotonic device sequence.
///
/// This coordinates operation ordering and idempotency, never authorization.
/// The singleton row survives sign-out so the same installation keeps its
/// identity; it is only lost with the app data it is stored in.
@DataClassName('DeviceIdentityRow')
class DeviceIdentities extends Table {
  IntColumn get id => integer()();
  TextColumn get deviceId => text()();
  IntColumn get nextSequence => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (next_sequence > 0)'];
}

/// The singleton cached authorization for the one selected store.
///
/// The validity window is the backend-provided `offline_valid_until`; the device
/// never extends it.
@DataClassName('OfflineSessionRow')
class OfflineSessions extends Table {
  IntColumn get id => integer()();
  TextColumn get firebaseUid => text()();
  TextColumn get userId => text()();
  TextColumn get storeId => text()();
  TextColumn get userJson => text()();
  TextColumn get membershipJson => text()();
  TextColumn get permissionCodesJson => text()();
  DateTimeColumn get validatedAt => dateTime()();
  DateTimeColumn get offlineValidUntil => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// An immutable, append-only local draft operation awaiting acknowledgement.
///
/// Mirrors the draft-sync wire operation plus retry bookkeeping. Acknowledged
/// rows may be retained for seven days for diagnosis; pending and blocked rows
/// are never age-deleted.
@TableIndex(
  name: 'draft_outbox_store_bill_seq_idx',
  columns: {#storeId, #billId, #deviceSequence},
)
@TableIndex(
  name: 'draft_outbox_retry_seq_idx',
  columns: {#retryState, #deviceSequence},
)
@DataClassName('DraftOutboxOperationRow')
class DraftOutboxOperations extends Table {
  TextColumn get operationId => text()();
  TextColumn get storeId => text()();
  TextColumn get billId => text()();
  TextColumn get deviceId => text()();
  IntColumn get deviceSequence => integer()();
  TextColumn get operationType => text()();
  IntColumn get baseVersion => integer().nullable()();
  TextColumn get payloadJson => text()();
  TextColumn get requestHash => text()();
  TextColumn get retryState => text().withDefault(const Constant('pending'))();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();
  TextColumn get lastErrorCode => text().nullable()();
  TextColumn get lastErrorMessage => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {operationId};

  @override
  List<Set<Column>> get uniqueKeys => [
    {deviceId, deviceSequence},
  ];

  @override
  List<String> get customConstraints => [
    'CHECK (device_sequence > 0)',
    "CHECK (operation_type IN ('create', 'rename', 'add_line', "
        "'change_quantity', 'remove_line', 'cancel'))",
    "CHECK (retry_state IN ('pending', 'sending', 'acknowledged', 'blocked', "
        "'superseded'))",
  ];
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
    SyncMetadata,
    ProductEmbeddings,
    DeviceIdentities,
    OfflineSessions,
    DraftOutboxOperations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.createTable(bills);
        await migrator.createTable(billLines);
      }
      if (from < 3) {
        await migrator.addColumn(bills, bills.displayName);
        // The backend revision. Named `server_version` from v7 on; databases
        // created before v3 never had the original `version` column.
        await migrator.addColumn(bills, bills.serverVersion);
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
      if (from < 6) {
        // Existing rows keep working with migration-safe defaults; downloaded
        // backend versions are written explicitly and never forced back to 1.
        await migrator.addColumn(products, products.version);
        await migrator.addColumn(sellingOptions, sellingOptions.version);
        await migrator.addColumn(sellingOptions, sellingOptions.createdAt);
        await migrator.addColumn(sellingOptions, sellingOptions.updatedAt);
        await migrator.createTable(syncMetadata);
        await migrator.createTable(productEmbeddings);
        // Create the same hot-path indexes a fresh install receives through
        // `allSchemaEntities`.
        await migrator.createIndex(productsBarcodeIdx);
        await migrator.createIndex(productsActiveNameIdx);
        await migrator.createIndex(sellingOptionsBarcodeIdx);
        await migrator.createIndex(sellingOptionsProductActiveSortIdx);
        await migrator.createIndex(productEmbeddingsProductModelIdx);
      }
      if (from < 10) {
        await migrator.addColumn(products, products.hsnCode);
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptSellingPricePaise,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptSellingPriceBasisBaseQuantity,
        );
        await migrator.addColumn(
          stockTransactions,
          stockTransactions.receiptPrimarySellingOptionId,
        );
      }
      if (from < 11) {
        await migrator.addColumn(products, products.committedBaseQuantity);
      }
      // Add this before the v7 table rebuild: Drift copies every column in the
      // current Bills definition while migrating older databases.
      if (from < 9 && !await _hasColumn('bills', 'creator_user_id')) {
        await migrator.addColumn(bills, bills.creatorUserId);
      }
      if (from < 7) {
        await _migrateToStoreScopedBilling(migrator);
      }
      if (from < 8) {
        await customStatement(
          'DROP INDEX IF EXISTS bills_store_status_updated_idx',
        );
      }
      if (from < 9) {
        await customStatement('''
          UPDATE bills
          SET creator_user_id = (
            SELECT user_id FROM offline_sessions
            WHERE offline_sessions.id = 1
              AND offline_sessions.store_id = bills.store_id
          )
          WHERE creator_user_id IS NULL AND status = 'draft'
        ''');
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Recreates the billing tables where nullability or uniqueness changed and
  /// introduces the offline working tables.
  ///
  /// Existing rows are backfilled from the singleton sync metadata's store id.
  /// When no store stamp exists at all, unsynced/working draft rows are cleared
  /// rather than guessed; historical bills and their financial snapshots are
  /// preserved unstamped.
  Future<void> _migrateToStoreScopedBilling(Migrator migrator) async {
    // A database reaching v7 from v3-v6 still stores the backend revision in
    // the legacy `version` column; a database created before v3 already has the
    // renamed `server_version` column (added by the v3 upgrade step).
    final hasLegacyVersion = await _hasColumn('bills', 'version');
    final billsNewColumns = <GeneratedColumn<Object>>[
      bills.storeId,
      bills.localOrdinal,
      bills.projectedServerVersion,
      bills.ownerDeviceId,
      bills.lastDeviceSequence,
      bills.syncState,
      bills.syncErrorCode,
      bills.lastLocalAt,
      bills.lastServerAt,
    ];
    final billsTransformers = <GeneratedColumn<Object>, Expression<Object>>{};
    if (hasLegacyVersion) {
      billsNewColumns.add(bills.serverVersion);
      billsTransformers[bills.serverVersion] = const CustomExpression<int>(
        'version',
      );
    }

    await migrator.alterTable(
      TableMigration(
        bills,
        newColumns: billsNewColumns,
        columnTransformer: billsTransformers,
      ),
    );
    // Tables created before v3 do not exist yet and are created with the new
    // shape by the v3 step; add the store stamp only where it is missing.
    await _addStoreId(migrator, billLines, billLines.storeId);
    await _addStoreId(migrator, customers, customers.storeId);
    await _addStoreId(migrator, billSettlements, billSettlements.storeId);

    // The store's profile was keyed by the `default` sentinel `id`; a database
    // created before v3 already has the `store_id` key.
    if (await _hasColumn('store_payment_profiles', 'id')) {
      await migrator.alterTable(
        TableMigration(
          storePaymentProfiles,
          newColumns: [storePaymentProfiles.storeId],
          columnTransformer: {
            storePaymentProfiles.storeId: const CustomExpression<String>('id'),
          },
        ),
      );
    }

    final metadata = await (select(
      syncMetadata,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    if (metadata != null) {
      final storeId = metadata.storeId;
      await customStatement(
        'UPDATE bills SET store_id = ?, '
        'projected_server_version = server_version WHERE store_id = ?',
        [storeId, ''],
      );
      await customStatement(
        'UPDATE bill_lines SET store_id = ? WHERE store_id = ?',
        [storeId, ''],
      );
      await customStatement(
        'UPDATE customers SET store_id = ? WHERE store_id = ?',
        [storeId, ''],
      );
      await customStatement(
        'UPDATE bill_settlements SET store_id = ? WHERE store_id = ?',
        [storeId, ''],
      );
      await customStatement(
        'UPDATE store_payment_profiles SET store_id = ? WHERE store_id != ?',
        [storeId, storeId],
      );
    } else {
      // No store stamp: clear working draft rows (and their dependent rows)
      // rather than attribute them to an unknown store.
      await customStatement(
        'DELETE FROM bill_lines WHERE bill_id IN '
        "(SELECT id FROM bills WHERE status = 'draft')",
      );
      await customStatement(
        'DELETE FROM bill_settlements WHERE bill_id IN '
        "(SELECT id FROM bills WHERE status = 'draft')",
      );
      await customStatement("DELETE FROM bills WHERE status = 'draft'");
    }

    await migrator.createTable(deviceIdentities);
    await migrator.createTable(offlineSessions);
    await migrator.createTable(draftOutboxOperations);
    await migrator.createIndex(billsStoreStatusUpdatedIdx);
    await migrator.createIndex(draftOutboxStoreBillSeqIdx);
    await migrator.createIndex(draftOutboxRetrySeqIdx);
  }

  Future<void> _addStoreId(
    Migrator migrator,
    TableInfo table,
    GeneratedColumn<Object> column,
  ) async {
    if (await _hasColumn(table.actualTableName, column.$name)) return;
    await migrator.alterTable(TableMigration(table, newColumns: [column]));
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((row) => row.read<String>('name') == column);
  }
}
