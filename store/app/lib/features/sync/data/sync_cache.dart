import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';

/// The constant primary key of the single [SyncMetadata] row.
const int _syncMetadataId = 1;

/// Applies validated sync snapshots to the local Drift cache.
///
/// Every mutating method performs its whole effect — rows and revision
/// metadata — inside one Drift transaction, so a failure leaves either the
/// previous complete snapshot or the new complete snapshot. Snapshot payloads
/// are parsed and validated by the sync models *before* a transaction opens;
/// this class only re-checks the data that decides whether a write is safe
/// (store identity).
///
/// ## Readiness
///
/// A dataset is *sync-ready* only once its revision has committed:
///
/// * [SyncCache.isCatalogReady] is true when `catalogRevision` is set, and it
///   is written last in the catalogue transaction.
/// * [SyncCache.isLocallyReady] additionally requires `stockRevision`, so a
///   freshly introduced product (temporary stock `0`) is not advertised as
///   locally ready until the stock snapshot commits.
///
/// Embeddings never gate readiness.
class SyncCache {
  SyncCache(this.database, {DateTime Function()? now}) : _now = now ?? _utcNow;

  /// The application's single persistent cache database.
  final AppDatabase database;

  final DateTime Function() _now;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// Returns the singleton sync metadata row, or `null` when the cache has
  /// never been populated (fresh install or freshly cleared store).
  Future<SyncMetadataRow?> metadata() async {
    final rows = await (database.select(
      database.syncMetadata,
    )..where((table) => table.id.equals(_syncMetadataId))).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Whether [metadata] proves a complete catalogue snapshot has committed.
  static bool isCatalogReady(SyncMetadataRow? metadata) =>
      metadata != null && metadata.catalogRevision != null;

  /// Whether [metadata] proves both the initial catalogue and the initial stock
  /// snapshots have committed. Billing must not claim cached readiness before
  /// this is true; embeddings never participate.
  static bool isLocallyReady(SyncMetadataRow? metadata) =>
      metadata != null &&
      metadata.catalogRevision != null &&
      metadata.stockRevision != null;

  /// Atomically replaces the cached catalogue with [snapshot].
  ///
  /// [selectedStoreId] must equal [CatalogSnapshot.storeId]; otherwise the
  /// snapshot is rejected before any row is touched. Existing cached stock is
  /// preserved for products that survive the replacement; a newly introduced
  /// product temporarily receives stock `0` and is not considered locally ready
  /// until a stock snapshot commits. Product and option versions are stored
  /// exactly as downloaded.
  Future<void> applyCatalog(
    CatalogSnapshot snapshot,
    String selectedStoreId,
  ) async {
    _validateStoreId(selectedStoreId);
    if (snapshot.storeId != selectedStoreId) {
      throw SyncPayloadException(
        'Snapshot store id "${snapshot.storeId}" does not match selected store '
        '"$selectedStoreId".',
        field: 'store_id',
      );
    }

    // The coordinator clears the cache before switching stores. If a stamp for
    // a different store is still present, refuse rather than mix stores.
    final existingMetadata = await metadata();
    if (existingMetadata != null &&
        existingMetadata.storeId != selectedStoreId) {
      throw SyncPayloadException(
        'Cached store "${existingMetadata.storeId}" does not match selected '
        'store "$selectedStoreId"; clear the cache before applying.',
        field: 'store_id',
      );
    }

    // Read cached stock before the transaction so retained products keep their
    // previously synchronized quantity instead of being reset to zero.
    final cachedStock = <String, int>{
      for (final row in await database.select(database.products).get())
        row.id: row.stockBaseQuantity,
    };

    await database.transaction(() async {
      // Parents are reconciled before upserting so a freed unique barcode can be
      // reassigned to a new product in the same transaction.
      await _reconcileRemovedProducts(snapshot);
      await _upsertProducts(snapshot, cachedStock);

      // Children follow their parents.
      await _reconcileRemovedOptions(snapshot);
      await _upsertOptions(snapshot);

      // The revision is the commit marker and is always written last.
      await _writeCatalogMetadata(snapshot, selectedStoreId);
    });
  }

  /// Atomically applies the authoritative [snapshot] stock quantities.
  ///
  /// [selectedStoreId] must equal [StockSnapshot.storeId] and the cached store
  /// stamp; either mismatch rejects the snapshot before any row is touched.
  ///
  /// Stock is applied only on top of the catalogue that already contains every
  /// product id in the snapshot: one unknown id rejects the *whole* snapshot, so
  /// partial stock is never written. Each product's `stockBaseQuantity` and
  /// `version` move together, with `version = max(local, response)` so a stale
  /// response can never reduce the locally stored entity version. The
  /// `stockRevision` and `stockSyncedAt` are written last in the same
  /// transaction.
  Future<void> applyStock(
    StockSnapshot snapshot,
    String selectedStoreId,
  ) async {
    _validateStoreId(selectedStoreId);
    if (snapshot.storeId != selectedStoreId) {
      throw SyncPayloadException(
        'Snapshot store id "${snapshot.storeId}" does not match selected store '
        '"$selectedStoreId".',
        field: 'store_id',
      );
    }

    // The coordinator clears the cache before switching stores. If a stamp for
    // a different store is still present, refuse rather than mix stores.
    final existingMetadata = await metadata();
    if (existingMetadata != null &&
        existingMetadata.storeId != selectedStoreId) {
      throw SyncPayloadException(
        'Cached store "${existingMetadata.storeId}" does not match selected '
        'store "$selectedStoreId"; clear the cache before applying.',
        field: 'store_id',
      );
    }

    // Stock is only meaningful against products the catalogue already wrote.
    // Every id is checked before the transaction; a single unknown id rejects
    // the complete snapshot rather than applying a partial one.
    final localVersions = <String, int>{
      for (final row in await database.select(database.products).get())
        row.id: row.version,
    };
    for (final item in snapshot.items) {
      if (!localVersions.containsKey(item.productId)) {
        throw SyncPayloadException(
          'Stock snapshot references product "${item.productId}" that the '
          'cached catalogue does not contain.',
          field: 'product_id',
        );
      }
    }

    await database.transaction(() async {
      for (final item in snapshot.items) {
        final localVersion = localVersions[item.productId]!;
        final mergedVersion = item.productVersion > localVersion
            ? item.productVersion
            : localVersion;
        await (database.update(
          database.products,
        )..where((table) => table.id.equals(item.productId))).write(
          ProductsCompanion(
            stockBaseQuantity: Value(item.stockBaseQuantity),
            committedBaseQuantity: Value(item.committedBaseQuantity),
            version: Value(mergedVersion),
          ),
        );
      }

      // The revision is the commit marker and is always written last.
      await _writeStockMetadata(snapshot, selectedStoreId);
    });
  }

  /// Atomically replaces the authoritative [snapshot] embedding vectors.
  ///
  /// [selectedStoreId] must equal [EmbeddingSnapshot.storeId] and the cached
  /// store stamp; either mismatch rejects the snapshot before any row is
  /// touched. The raw little-endian Float32 bytes are stored verbatim — never
  /// decoded — so every vector is re-checked to be exactly `dimension * 4`
  /// bytes first; one bad vector rejects the *whole* snapshot.
  ///
  /// The snapshot is the complete authoritative set: existing vectors are
  /// deleted and the snapshot's rows inserted in one transaction. That removes
  /// absent vectors on a same-model revision change, and a model or dimension
  /// change can never leave vectors from two models coexisting.
  /// `embeddingRevision`, `embeddingModelId`, `embeddingDimension`, and
  /// `embeddingsSyncedAt` are written last as the commit marker.
  Future<void> applyEmbeddings(
    EmbeddingSnapshot snapshot,
    String selectedStoreId,
  ) async {
    _validateStoreId(selectedStoreId);
    if (snapshot.storeId != selectedStoreId) {
      throw SyncPayloadException(
        'Snapshot store id "${snapshot.storeId}" does not match selected store '
        '"$selectedStoreId".',
        field: 'store_id',
      );
    }

    // The coordinator clears the cache before switching stores. If a stamp for
    // a different store is still present, refuse rather than mix stores.
    final existingMetadata = await metadata();
    if (existingMetadata != null &&
        existingMetadata.storeId != selectedStoreId) {
      throw SyncPayloadException(
        'Cached store "${existingMetadata.storeId}" does not match selected '
        'store "$selectedStoreId"; clear the cache before applying.',
        field: 'store_id',
      );
    }

    // Vectors are persisted as opaque bytes, so the byte length is re-verified
    // against the advertised dimension before the transaction opens.
    final expectedVectorLength = snapshot.dimension * 4;
    for (final item in snapshot.items) {
      if (item.vectorBytes.length != expectedVectorLength) {
        throw SyncPayloadException(
          'Embedding vector for image "${item.imageId}" is '
          '${item.vectorBytes.length} bytes but dimension '
          '${snapshot.dimension} requires $expectedVectorLength.',
          field: 'vector',
        );
      }
    }

    await database.transaction(() async {
      // The snapshot is the complete authoritative set, so the previous vectors
      // are dropped first; absent vectors are removed and models never mix.
      await database.delete(database.productEmbeddings).go();

      for (final item in snapshot.items) {
        await database
            .into(database.productEmbeddings)
            .insert(
              ProductEmbeddingsCompanion.insert(
                imageId: item.imageId,
                productId: item.productId,
                modelId: snapshot.modelId,
                dimension: snapshot.dimension,
                vector: item.vectorBytes,
              ),
            );
      }

      // The revision is the commit marker and is always written last.
      await _writeEmbeddingMetadata(snapshot, selectedStoreId);
    });
  }

  /// Clears every store-owned table named in spec §11.2 plus the sync metadata,
  /// then re-seeds the singleton with [newStoreId] and no committed revisions.
  ///
  /// The reset is one transaction: callers can immediately apply snapshots for
  /// the new store, and [metadata] never reports the old store afterwards.
  /// Historical bills and their lines are intentionally cleared here — the
  /// safety reset exists precisely because the old store's data must not leak
  /// into the new store's cache.
  Future<void> clearForStoreChange(String newStoreId) async {
    _validateStoreId(newStoreId);
    await database.transaction(() async {
      await _clearStoreTables();

      // A fresh singleton marks the store but claims no revisions, so nothing
      // is reported as sync-ready until the new snapshots commit.
      await database
          .into(database.syncMetadata)
          .insert(
            SyncMetadataCompanion.insert(
              id: const Value(_syncMetadataId),
              storeId: newStoreId,
            ),
          );
    });
  }

  /// Clears every store-owned table named in spec §11.2 *and* the sync
  /// metadata, leaving no store stamped.
  ///
  /// Used when authentication is cleared (sign-out): the cached store and all
  /// of its sync state are removed before the signed-out UI is exposed, so a
  /// later session can never read the previous store's data.
  Future<void> clearAll() async {
    await database.transaction(_clearStoreTables);
  }

  /// Deletes the store-owned rows in the order foreign keys require. Must run
  /// inside a transaction; callers decide whether to re-seed the singleton.
  ///
  /// The installation's singleton [DeviceIdentities] row is deliberately kept:
  /// the device id must survive sign-out and store changes.
  Future<void> _clearStoreTables() async {
    // Delete referencing rows before referenced rows because foreign keys are
    // enforced (`PRAGMA foreign_keys = ON`).
    await database.delete(database.draftOutboxOperations).go();
    await database.delete(database.offlineSessions).go();
    await database.delete(database.billSettlements).go();
    await database.delete(database.billLines).go();
    await database.delete(database.bills).go();
    await database.delete(database.stockTransactions).go();
    await database.delete(database.sellingOptions).go();
    await database.delete(database.products).go();
    await database.delete(database.customers).go();
    await database.delete(database.productEmbeddings).go();
    await database.delete(database.storePaymentProfiles).go();
    await database.delete(database.syncMetadata).go();
  }

  // --- Catalogue application details ---------------------------------------

  /// Removes cached products the authoritative snapshot no longer contains.
  ///
  /// A product referenced by a historical bill line or a stock transaction is
  /// retained as a *non-sellable shell* (inactive, no barcode, no stock, no
  /// options) so the foreign key keeps working and history is never rewritten
  /// or deleted. Everything else is deleted outright.
  Future<void> _reconcileRemovedProducts(CatalogSnapshot snapshot) async {
    final incomingIds = {for (final product in snapshot.products) product.id};
    final localIds = [
      for (final row in await database.select(database.products).get()) row.id,
    ];
    final removed = [
      for (final id in localIds)
        if (!incomingIds.contains(id)) id,
    ];
    if (removed.isEmpty) return;

    final referenced = await _productIdsReferencedByLocalHistory(removed);
    for (final id in removed) {
      if (referenced.contains(id)) {
        await (database.update(
          database.products,
        )..where((table) => table.id.equals(id))).write(
          const ProductsCompanion(
            isActive: Value(false),
            barcode: Value(null),
            stockBaseQuantity: Value(0),
            committedBaseQuantity: Value(0),
          ),
        );
        await (database.delete(
          database.sellingOptions,
        )..where((table) => table.productId.equals(id))).go();
      } else {
        await (database.delete(
          database.products,
        )..where((table) => table.id.equals(id))).go();
      }
    }
  }

  Future<Set<String>> _productIdsReferencedByLocalHistory(
    List<String> candidates,
  ) async {
    if (candidates.isEmpty) return const {};
    final referenced = <String>{};

    final billQuery = database.selectOnly(database.billLines)
      ..addColumns([database.billLines.productId])
      ..where(database.billLines.productId.isIn(candidates));
    for (final row in await billQuery.get()) {
      referenced.add(row.read(database.billLines.productId)!);
    }

    final stockQuery = database.selectOnly(database.stockTransactions)
      ..addColumns([database.stockTransactions.productId])
      ..where(database.stockTransactions.productId.isIn(candidates));
    for (final row in await stockQuery.get()) {
      referenced.add(row.read(database.stockTransactions.productId)!);
    }

    return referenced;
  }

  Future<void> _upsertProducts(
    CatalogSnapshot snapshot,
    Map<String, int> cachedStock,
  ) async {
    for (final product in snapshot.products) {
      // `imagePath` is deliberately omitted: it is local-only state that the
      // catalogue contract does not own, so a retained product keeps it.
      await database
          .into(database.products)
          .insertOnConflictUpdate(
            ProductsCompanion.insert(
              id: product.id,
              barcode: Value(product.barcode),
              name: product.name,
              category: Value(product.category),
              hsnCode: Value(product.hsnCode),
              costPricePaise: product.costPricePaise,
              costBasisBaseQuantity: Value(product.costBasisBaseQuantity),
              defaultSellingPricePaise: product.defaultSellingPricePaise,
              baseUnit: product.baseUnit.name,
              stockBaseQuantity: Value(cachedStock[product.id] ?? 0),
              lowStockThresholdBaseQuantity: Value(
                product.lowStockThresholdBaseQuantity,
              ),
              isActive: Value(product.isActive),
              deactivatedAt: Value(product.deactivatedAt),
              createdAt: product.createdAt,
              updatedAt: product.updatedAt,
              version: Value(product.version),
            ),
          );
    }
  }

  Future<void> _reconcileRemovedOptions(CatalogSnapshot snapshot) async {
    final incomingIds = {
      for (final product in snapshot.products)
        for (final option in product.sellingOptions) option.id,
    };
    if (incomingIds.isEmpty) {
      await database.delete(database.sellingOptions).go();
      return;
    }
    await (database.delete(
      database.sellingOptions,
    )..where((table) => table.id.isNotIn(incomingIds))).go();
  }

  Future<void> _upsertOptions(CatalogSnapshot snapshot) async {
    for (final product in snapshot.products) {
      for (final option in product.sellingOptions) {
        await database
            .into(database.sellingOptions)
            .insertOnConflictUpdate(
              SellingOptionsCompanion.insert(
                id: option.id,
                productId: option.productId,
                label: option.label,
                baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
                pricePaise: option.pricePaise,
                pricedBaseQuantity: option.pricedBaseQuantity,
                sortOrder: option.sortOrder,
                kind: Value(option.kind.name),
                isActive: Value(option.isActive),
                barcode: Value(option.barcode),
                version: Value(option.version),
              ),
            );
      }
    }
  }

  Future<void> _writeCatalogMetadata(
    CatalogSnapshot snapshot,
    String selectedStoreId,
  ) async {
    final syncedAt = _now();
    final existing = await metadata();
    if (existing == null) {
      await database
          .into(database.syncMetadata)
          .insert(
            SyncMetadataCompanion.insert(
              id: const Value(_syncMetadataId),
              storeId: selectedStoreId,
              catalogRevision: Value(snapshot.revision),
              catalogSyncedAt: Value(syncedAt),
            ),
          );
      return;
    }
    await (database.update(
      database.syncMetadata,
    )..where((table) => table.id.equals(_syncMetadataId))).write(
      SyncMetadataCompanion(
        storeId: Value(selectedStoreId),
        catalogRevision: Value(snapshot.revision),
        catalogSyncedAt: Value(syncedAt),
      ),
    );
  }

  // --- Stock application details -------------------------------------------

  Future<void> _writeStockMetadata(
    StockSnapshot snapshot,
    String selectedStoreId,
  ) async {
    final syncedAt = _now();
    final existing = await metadata();
    if (existing == null) {
      await database
          .into(database.syncMetadata)
          .insert(
            SyncMetadataCompanion.insert(
              id: const Value(_syncMetadataId),
              storeId: selectedStoreId,
              stockRevision: Value(snapshot.revision),
              stockSyncedAt: Value(syncedAt),
            ),
          );
      return;
    }
    await (database.update(
      database.syncMetadata,
    )..where((table) => table.id.equals(_syncMetadataId))).write(
      SyncMetadataCompanion(
        storeId: Value(selectedStoreId),
        stockRevision: Value(snapshot.revision),
        stockSyncedAt: Value(syncedAt),
      ),
    );
  }

  // --- Embedding application details ---------------------------------------

  Future<void> _writeEmbeddingMetadata(
    EmbeddingSnapshot snapshot,
    String selectedStoreId,
  ) async {
    final syncedAt = _now();
    final existing = await metadata();
    if (existing == null) {
      await database
          .into(database.syncMetadata)
          .insert(
            SyncMetadataCompanion.insert(
              id: const Value(_syncMetadataId),
              storeId: selectedStoreId,
              embeddingRevision: Value(snapshot.revision),
              embeddingModelId: Value(snapshot.modelId),
              embeddingDimension: Value(snapshot.dimension),
              embeddingsSyncedAt: Value(syncedAt),
            ),
          );
      return;
    }
    await (database.update(
      database.syncMetadata,
    )..where((table) => table.id.equals(_syncMetadataId))).write(
      SyncMetadataCompanion(
        storeId: Value(selectedStoreId),
        embeddingRevision: Value(snapshot.revision),
        embeddingModelId: Value(snapshot.modelId),
        embeddingDimension: Value(snapshot.dimension),
        embeddingsSyncedAt: Value(syncedAt),
      ),
    );
  }

  void _validateStoreId(String storeId) {
    if (storeId.trim().isEmpty) {
      throw const SyncPayloadException(
        'Selected store id is empty.',
        field: 'store_id',
      );
    }
  }
}
