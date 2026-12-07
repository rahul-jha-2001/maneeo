import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:uuid/uuid.dart';

abstract interface class ProductRepository {
  Stream<List<Product>> watchProducts({String query = ''});

  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  });

  Future<Product?> findByBarcode(String barcode);

  Future<Product?> getById(String id);

  Future<Product> createProduct(ProductDraft draft, {String? idempotencyKey});

  Future<Product> updateProduct(Product product, {String? idempotencyKey});

  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  });

  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  });

  Future<List<StockTransaction>> listStockTransactions(String productId);

  Future<BarcodeResolution> resolveBarcode(String code);

  /// Reversible "stop carrying". Stock, history, options and barcode ownership
  /// are kept.
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  });

  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  });

  /// Replaces (or, with a null [code], clears) a saved barcode. This is the
  /// only way to change one: an ordinary product save never replaces or
  /// clears a saved barcode. The previous assignment is kept as history.
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  });

  /// Permanently removes a product that has never been stocked or billed.
  /// Throws [ProductNotDeletableException] if the product has any stock,
  /// ledger history, or billing history.
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  });
}

final class DriftProductRepository implements ProductRepository {
  DriftProductRepository(this._database, {Uuid? uuid, DateTime Function()? now})
    : _uuid = uuid ?? const Uuid(),
      _now = now ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _now;

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async {
    final normalized = query.trim().toLowerCase();
    final statement = _database.select(_database.products)
      ..orderBy([
        if (status == ProductListStatus.negative)
          (table) => OrderingTerm.asc(table.stockBaseQuantity),
        (table) => OrderingTerm.asc(table.name),
      ])
      ..limit(limit, offset: offset);
    if (normalized.isNotEmpty) {
      statement.where((table) => table.name.lower().contains(normalized));
    }
    switch (status) {
      case ProductListStatus.active:
        statement.where((table) => table.isActive.equals(true));
      case ProductListStatus.inactive:
        statement.where((table) => table.isActive.equals(false));
      case ProductListStatus.negative:
        statement.where(
          (table) =>
              table.isActive.equals(true) &
              table.stockBaseQuantity.isSmallerThanValue(0),
        );
      case ProductListStatus.all:
        break;
    }
    final rows = await statement.get();
    return Future.wait(rows.map(_loadProduct));
  }

  @override
  Stream<List<Product>> watchProducts({String query = ''}) {
    final normalized = query.trim().toLowerCase();
    final statement = _database.select(_database.products)
      ..where((table) => table.isActive.equals(true))
      ..orderBy([(table) => OrderingTerm.asc(table.name)]);
    if (normalized.isNotEmpty) {
      statement.where((table) => table.name.lower().contains(normalized));
    }

    return statement.watch().asyncMap(
      (rows) => Future.wait(rows.map(_loadProduct)),
    );
  }

  @override
  Future<Product?> findByBarcode(String barcode) async {
    final normalized = _normalizeOptional(barcode);
    if (normalized == null) return null;

    final row = await (_database.select(
      _database.products,
    )..where((table) => table.barcode.equals(normalized))).getSingleOrNull();
    return row == null ? null : _loadProduct(row);
  }

  @override
  Future<BarcodeResolution> resolveBarcode(String barcode) async {
    final normalized = _normalizeOptional(barcode);
    if (normalized == null) return const UnknownBarcodeResolution();

    Product? product = await findByBarcode(normalized);
    if (product == null) {
      // A pack code belongs to a selling option, active or not.
      final optionRow = await (_database.select(
        _database.sellingOptions,
      )..where((table) => table.barcode.equals(normalized))).getSingleOrNull();
      if (optionRow != null) product = await getById(optionRow.productId);
    }
    if (product == null) return const UnknownBarcodeResolution();

    // Ownership never lapses with availability: report it instead of unknown.
    if (!product.isActive) return InactiveProductResolution(product);

    SellingOption? matched;
    for (final option in product.allSellingOptions) {
      if (option.barcode == normalized) {
        matched = option;
        break;
      }
    }
    if (matched != null && !matched.isActive) {
      return InactiveOptionResolution(product, sellingOptionId: matched.id);
    }
    return StoreAssignmentResolution(product, sellingOptionId: matched?.id);
  }

  @override
  Future<Product?> getById(String id) async {
    final row = await (_database.select(
      _database.products,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    return row == null ? null : _loadProduct(row);
  }

  @override
  Future<Product> createProduct(
    ProductDraft draft, {
    String? idempotencyKey,
  }) async {
    _validateDraft(draft);
    final barcode = _normalizeOptional(draft.barcode);
    await _ensureBarcodeAvailable(barcode);

    final productId = _uuid.v4();
    final timestamp = _now();
    await _database.transaction(() async {
      await _database
          .into(_database.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              barcode: Value(barcode),
              name: draft.name.trim(),
              imagePath: Value(_normalizeOptional(draft.imagePath)),
              category: Value(_normalizeOptional(draft.category)),
              hsnCode: Value(_normalizeOptional(draft.hsnCode)),
              costPricePaise: draft.costPricePaise,
              costBasisBaseQuantity: Value(draft.costBasisBaseQuantity),
              defaultSellingPricePaise: draft.defaultSellingPricePaise,
              baseUnit: draft.baseUnit.name,
              stockBaseQuantity: Value(draft.openingStockBaseQuantity),
              lowStockThresholdBaseQuantity: Value(
                draft.lowStockThresholdBaseQuantity,
              ),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
      await _insertInitialSellingOptions(productId, draft.sellingOptions);
      if (draft.openingStockBaseQuantity > 0) {
        await _database
            .into(_database.stockTransactions)
            .insert(
              StockTransactionsCompanion.insert(
                id: _uuid.v4(),
                productId: productId,
                deltaBaseQuantity: draft.openingStockBaseQuantity,
                type: StockTransactionType.opening.name,
                reason: const Value('Opening stock'),
                createdAt: timestamp,
              ),
            );
      }
    });

    return (await getById(productId))!;
  }

  @override
  Future<Product> updateProduct(
    Product product, {
    String? idempotencyKey,
  }) async {
    _validateProduct(product);
    final existing = await getById(product.id);
    if (existing == null) {
      throw const NotFoundException('Product not found');
    }
    final barcode = _normalizeOptional(product.barcode);
    await _ensureBarcodeAvailable(barcode, exceptProductId: product.id);

    await _database.transaction(() async {
      await (_database.update(
        _database.products,
      )..where((table) => table.id.equals(product.id))).write(
        ProductsCompanion(
          barcode: Value(barcode),
          name: Value(product.name.trim()),
          imagePath: Value(_normalizeOptional(product.imagePath)),
          category: Value(_normalizeOptional(product.category)),
          hsnCode: Value(_normalizeOptional(product.hsnCode)),
          costPricePaise: Value(product.costPricePaise),
          costBasisBaseQuantity: Value(product.costBasisBaseQuantity),
          defaultSellingPricePaise: Value(product.defaultSellingPricePaise),
          baseUnit: Value(product.baseUnit.name),
          lowStockThresholdBaseQuantity: Value(
            product.lowStockThresholdBaseQuantity,
          ),
          updatedAt: Value(_now()),
        ),
      );
      await _syncSellingOptions(product.id, product.allSellingOptions);
    });

    return (await getById(product.id))!;
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) async {
    if (adjustment.deltaBaseQuantity == 0) {
      throw const ValidationException('Stock change must not be zero');
    }
    if (adjustment.type != StockTransactionType.addition &&
        adjustment.type != StockTransactionType.correction) {
      throw const ValidationException(
        'Manual stock changes must be additions or corrections',
      );
    }
    if (adjustment.deltaBaseQuantity < 0 &&
        _normalizeOptional(adjustment.reason) == null) {
      throw const ValidationException(
        'A reason is required when reducing stock',
      );
    }

    await _database.transaction(() async {
      final row =
          await (_database.select(_database.products)
                ..where((table) => table.id.equals(adjustment.productId)))
              .getSingleOrNull();
      if (row == null) {
        throw const NotFoundException('Product not found');
      }
      if (!row.isActive && adjustment.type == StockTransactionType.addition) {
        throw const ProductInactiveException();
      }
      final updatedStock = row.stockBaseQuantity + adjustment.deltaBaseQuantity;
      if (adjustment.deltaBaseQuantity < 0 && updatedStock < 0) {
        throw InsufficientStockException(
          'Stock cannot be reduced below zero',
          shortage: StockShortage(
            productId: row.id,
            availableBaseQuantity: row.stockBaseQuantity,
            requiredBaseQuantity: -adjustment.deltaBaseQuantity,
          ),
        );
      }
      final timestamp = _now();
      await (_database.update(
        _database.products,
      )..where((table) => table.id.equals(adjustment.productId))).write(
        ProductsCompanion(
          stockBaseQuantity: Value(updatedStock),
          updatedAt: Value(timestamp),
        ),
      );
      await _database
          .into(_database.stockTransactions)
          .insert(
            StockTransactionsCompanion.insert(
              id: _uuid.v4(),
              productId: adjustment.productId,
              deltaBaseQuantity: adjustment.deltaBaseQuantity,
              type: adjustment.type.name,
              reason: Value(_normalizeOptional(adjustment.reason)),
              createdAt: timestamp,
            ),
          );
    });

    return (await getById(adjustment.productId))!;
  }

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) {
    throw UnsupportedError('Stock receipts require backend validation');
  }

  @override
  Future<List<StockTransaction>> listStockTransactions(String productId) async {
    final rows =
        await (_database.select(_database.stockTransactions)
              ..where((table) => table.productId.equals(productId))
              ..orderBy([(table) => OrderingTerm.asc(table.createdAt)]))
            .get();
    return rows
        .map(
          (row) => StockTransaction(
            id: row.id,
            productId: row.productId,
            deltaBaseQuantity: row.deltaBaseQuantity,
            type: StockTransactionType.fromWire(row.type),
            reason: row.reason,
            createdAt: row.createdAt.toUtc(),
            receiptKind: row.receiptKind == null
                ? null
                : StockReceiptKind.fromWire(row.receiptKind!),
            receiptSellingOptionId: row.receiptSellingOptionId,
            receiptInputQuantity: row.receiptInputQuantity,
            receiptInputUnit: row.receiptInputUnit == null
                ? null
                : ReceiptInputUnit.fromWire(row.receiptInputUnit!),
            receiptUnitLabel: row.receiptUnitLabel,
            receiptUnitBaseQuantity: row.receiptUnitBaseQuantity,
            receiptTotalCostPaise: row.receiptTotalCostPaise,
            receiptSellingPricePaise: row.receiptSellingPricePaise,
            receiptSellingPriceBasisBaseQuantity:
                row.receiptSellingPriceBasisBaseQuantity,
            receiptPrimarySellingOptionId: row.receiptPrimarySellingOptionId,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) => _setActive(product.id, false);

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) => _setActive(product.id, true);

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    final existing = await getById(product.id);
    if (existing == null) {
      throw const NotFoundException('Product not found');
    }
    final reasons = <String>[];
    if (existing.stockBaseQuantity != 0) {
      reasons.add('nonzero_stock');
    }
    final txs = await listStockTransactions(product.id);
    if (txs.isNotEmpty) {
      reasons.add('ledger_history');
    }
    final billLines = await (_database.select(
      _database.billLines,
    )..where((table) => table.productId.equals(product.id))).get();
    if (billLines.isNotEmpty) {
      reasons.add('bill_history');
    }
    if (reasons.isNotEmpty) {
      throw ProductNotDeletableException(
        'This product cannot be deleted because it has history. Deactivate it instead.',
        reasons,
      );
    }
    await (_database.delete(
      _database.sellingOptions,
    )..where((table) => table.productId.equals(product.id))).go();
    await (_database.delete(
      _database.products,
    )..where((table) => table.id.equals(product.id))).go();
  }

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) async {
    final normalized = _normalizeOptional(code);
    final existing = await getById(product.id);
    if (existing == null) {
      throw const NotFoundException('Product not found');
    }
    if (normalized != null) {
      final productOwner = await (_database.select(
        _database.products,
      )..where((table) => table.barcode.equals(normalized))).getSingleOrNull();
      final optionOwner = await (_database.select(
        _database.sellingOptions,
      )..where((table) => table.barcode.equals(normalized))).getSingleOrNull();
      final takenByProduct =
          productOwner != null &&
          (sellingOptionId != null || productOwner.id != product.id);
      final takenByOption =
          optionOwner != null && optionOwner.id != sellingOptionId;
      if (takenByProduct || takenByOption) {
        throw const ValidationException('Barcode is already in use');
      }
    }
    if (sellingOptionId == null) {
      await (_database.update(
        _database.products,
      )..where((table) => table.id.equals(product.id))).write(
        ProductsCompanion(barcode: Value(normalized), updatedAt: Value(_now())),
      );
    } else {
      final option = existing.sellingOptions
          .followedBy(existing.retiredSellingOptions)
          .where((o) => o.id == sellingOptionId)
          .firstOrNull;
      if (option == null || option.kind != SellingOptionKind.fixed) {
        throw const ValidationException(
          'Only a fixed pack can have its own barcode',
        );
      }
      await (_database.update(_database.sellingOptions)
            ..where((table) => table.id.equals(sellingOptionId)))
          .write(SellingOptionsCompanion(barcode: Value(normalized)));
    }
    return (await getById(product.id))!;
  }

  Future<Product> _setActive(String productId, bool active) async {
    final existing = await getById(productId);
    if (existing == null) {
      throw const NotFoundException('Product not found');
    }
    if (existing.isActive != active) {
      final now = _now();
      await (_database.update(
        _database.products,
      )..where((table) => table.id.equals(productId))).write(
        ProductsCompanion(
          isActive: Value(active),
          deactivatedAt: Value(active ? null : now),
          updatedAt: Value(now),
        ),
      );
    }
    return (await getById(productId))!;
  }

  Future<Product> _loadProduct(ProductRow row) async {
    final baseUnit = BaseUnit.fromWire(row.baseUnit);

    final optionRows =
        await (_database.select(_database.sellingOptions)
              ..where((table) => table.productId.equals(row.id))
              ..orderBy([(table) => OrderingTerm.asc(table.sortOrder)]))
            .get();

    final activeOptions = <SellingOption>[];
    final retiredOptions = <SellingOption>[];

    for (final option in optionRows) {
      final kind = SellingOptionKind.fromWire(option.kind);
      final mapped = SellingOption(
        id: option.id,
        productId: option.productId,
        label: option.label,
        baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
        pricePaise: option.pricePaise,
        pricedBaseQuantity: option.pricedBaseQuantity,
        sortOrder: option.sortOrder,
        kind: kind,
        isActive: option.isActive,
        barcode: option.barcode,
      );
      if (option.isActive) {
        activeOptions.add(mapped);
      } else {
        retiredOptions.add(mapped);
      }
    }

    return Product(
      id: row.id,
      barcode: row.barcode,
      name: row.name,
      imagePath: row.imagePath,
      category: row.category,
      hsnCode: row.hsnCode,
      costPricePaise: row.costPricePaise,
      costBasisBaseQuantity: row.costBasisBaseQuantity,
      defaultSellingPricePaise: row.defaultSellingPricePaise,
      baseUnit: baseUnit,
      stockBaseQuantity: row.stockBaseQuantity,
      lowStockThresholdBaseQuantity: row.lowStockThresholdBaseQuantity,
      isActive: row.isActive,
      deactivatedAt: row.deactivatedAt,
      sellingOptions: activeOptions,
      retiredSellingOptions: retiredOptions,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
    );
  }

  Future<void> _insertInitialSellingOptions(
    String productId,
    List<SellingOptionDraft> options,
  ) async {
    for (var index = 0; index < options.length; index++) {
      final option = options[index];
      final id = (option.id != null && option.id!.isNotEmpty)
          ? option.id!
          : _uuid.v4();
      await _database
          .into(_database.sellingOptions)
          .insert(
            SellingOptionsCompanion.insert(
              id: id,
              productId: productId,
              label: option.label.trim(),
              baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
              pricePaise: option.pricePaise,
              pricedBaseQuantity: option.pricedBaseQuantity,
              sortOrder: index,
              kind: Value(option.kind.name),
              isActive: const Value(true),
              barcode: Value(_normalizeOptional(option.barcode)),
            ),
          );
    }
  }

  Future<void> _syncSellingOptions(
    String productId,
    List<SellingOption> incomingOptions,
  ) async {
    final existingRows = await (_database.select(
      _database.sellingOptions,
    )..where((table) => table.productId.equals(productId))).get();
    final existingById = {for (final r in existingRows) r.id: r};

    final incomingIds = incomingOptions
        .map((o) => o.id)
        .where((id) => id.isNotEmpty)
        .toSet();

    // Delete absent local rows
    await (_database.delete(_database.sellingOptions)..where(
          (table) =>
              table.productId.equals(productId) & table.id.isNotIn(incomingIds),
        ))
        .go();

    // Upsert incoming options
    for (var index = 0; index < incomingOptions.length; index++) {
      final option = incomingOptions[index];
      final existing = existingById[option.id];
      if (existing != null) {
        // The caller states the lifecycle explicitly; an inactive option
        // can be turned back on and keeps its id and barcode.
        final bool finalActive = option.isActive;

        await (_database.update(
          _database.sellingOptions,
        )..where((table) => table.id.equals(existing.id))).write(
          SellingOptionsCompanion(
            label: Value(option.label.trim()),
            baseUnitsPerInputUnit: Value(option.baseUnitsPerInputUnit),
            pricePaise: Value(option.pricePaise),
            pricedBaseQuantity: Value(option.pricedBaseQuantity),
            sortOrder: Value(option.sortOrder),
            kind: Value(option.kind.name),
            isActive: Value(finalActive),
            barcode: Value(_normalizeOptional(option.barcode)),
          ),
        );
      } else {
        final id = option.id.isNotEmpty ? option.id : _uuid.v4();
        await _database
            .into(_database.sellingOptions)
            .insert(
              SellingOptionsCompanion.insert(
                id: id,
                productId: productId,
                label: option.label.trim(),
                baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
                pricePaise: option.pricePaise,
                pricedBaseQuantity: option.pricedBaseQuantity,
                sortOrder: index,
                kind: Value(option.kind.name),
                isActive: Value(option.isActive),
                barcode: Value(_normalizeOptional(option.barcode)),
              ),
            );
      }
    }
  }

  Future<void> _ensureBarcodeAvailable(
    String? barcode, {
    String? exceptProductId,
  }) async {
    if (barcode == null) return;
    final existing = await (_database.select(
      _database.products,
    )..where((table) => table.barcode.equals(barcode))).getSingleOrNull();
    if (existing != null && existing.id != exceptProductId) {
      throw const ValidationException('Barcode is already in use');
    }
  }

  void _validateDraft(ProductDraft draft) {
    _validateCommon(
      name: draft.name,
      costPricePaise: draft.costPricePaise,
      defaultSellingPricePaise: draft.defaultSellingPricePaise,
      stockBaseQuantity: draft.openingStockBaseQuantity,
      lowStockThresholdBaseQuantity: draft.lowStockThresholdBaseQuantity,
      options: draft.sellingOptions,
    );
  }

  void _validateProduct(Product product) {
    _validateCommon(
      name: product.name,
      costPricePaise: product.costPricePaise,
      defaultSellingPricePaise: product.defaultSellingPricePaise,
      stockBaseQuantity: product.stockBaseQuantity,
      lowStockThresholdBaseQuantity: product.lowStockThresholdBaseQuantity,
      options: product.sellingOptions
          .map(
            (option) => SellingOptionDraft(
              id: option.id,
              label: option.label,
              baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
              pricePaise: option.pricePaise,
              pricedBaseQuantity: option.pricedBaseQuantity,
              kind: option.kind,
              barcode: option.barcode,
            ),
          )
          .toList(),
    );
  }

  void _validateCommon({
    required String name,
    required int costPricePaise,
    required int defaultSellingPricePaise,
    required int stockBaseQuantity,
    required int? lowStockThresholdBaseQuantity,
    required List<SellingOptionDraft> options,
  }) {
    if (name.trim().isEmpty) {
      throw const ValidationException('Product name is required');
    }
    if (costPricePaise < 0 || defaultSellingPricePaise < 0) {
      throw const ValidationException('Prices must not be negative');
    }
    if (stockBaseQuantity < 0) {
      throw const ValidationException('Opening stock must not be negative');
    }
    if (lowStockThresholdBaseQuantity != null &&
        lowStockThresholdBaseQuantity < 0) {
      throw const ValidationException(
        'Low-stock threshold must not be negative',
      );
    }
    if (options.isEmpty) {
      throw const ValidationException(
        'At least one selling option is required',
      );
    }
    for (final option in options) {
      if (option.label.trim().isEmpty ||
          option.baseUnitsPerInputUnit <= 0 ||
          option.pricePaise < 0 ||
          option.pricedBaseQuantity <= 0) {
        throw const ValidationException('Selling option is invalid');
      }
    }
  }
}

String? _normalizeOptional(String? value) {
  final normalized = value?.trim();
  return normalized == null || normalized.isEmpty ? null : normalized;
}
