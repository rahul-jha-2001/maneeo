import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

/// The narrow, local-only catalogue surface Billing needs.
///
/// This is deliberately not a `ProductRepository`: it exposes no writes and
/// never talks to an `ApiClient`. Billing scan, search, suggestion and
/// line-edit retrieval read through this boundary so they keep working from
/// the device cache, while Inventory and product management continue to use
/// the remote repository.
abstract interface class BillingCatalogReader {
  Future<List<Product>> search(String query);

  Future<Product?> getById(String id);

  Future<BarcodeResolution> resolveBarcode(String code);
}

/// Reads the cached catalogue straight from Drift.
///
/// The resolution semantics mirror [RemoteProductRepository.resolveBarcode]:
/// a normalized product barcode resolves to its product, a fixed-option
/// barcode resolves to that exact option, and inactive results still carry
/// their lifecycle information instead of being reported as unknown.
final class DriftBillingCatalogReader implements BillingCatalogReader {
  DriftBillingCatalogReader(this._database, {this.selectedStoreId});

  final AppDatabase _database;

  /// The store the Billing UI is currently scoped to. When non-null, every
  /// read is guarded against the cache's store stamp so a failed cache clear
  /// can never leak the previous store's products.
  final String? selectedStoreId;

  Future<bool> _storeMismatch() async {
    if (selectedStoreId == null) return false;
    final rows = await (_database.select(
      _database.syncMetadata,
    )..where((table) => table.id.equals(1))).get();
    if (rows.isEmpty) return false;
    return rows.first.storeId != selectedStoreId;
  }

  @override
  Future<List<Product>> search(String query) async {
    if (await _storeMismatch()) return const [];
    final normalized = query.trim().toLowerCase();
    final statement = _database.select(_database.products)
      ..where((table) => table.isActive.equals(true))
      ..orderBy([(table) => OrderingTerm.asc(table.name)])
      ..limit(50);
    if (normalized.isNotEmpty) {
      statement.where((table) => table.name.lower().contains(normalized));
    }
    final rows = await statement.get();
    return Future.wait(rows.map(_loadProduct));
  }

  @override
  Future<Product?> getById(String id) async {
    if (await _storeMismatch()) return null;
    final row = await (_database.select(
      _database.products,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    return row == null ? null : _loadProduct(row);
  }

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async {
    if (await _storeMismatch()) return const UnknownBarcodeResolution();
    final normalized = _normalizeOptional(code);
    if (normalized == null) return const UnknownBarcodeResolution();

    var productRow = await (_database.select(
      _database.products,
    )..where((table) => table.barcode.equals(normalized))).getSingleOrNull();

    if (productRow == null) {
      // A pack code belongs to a selling option, active or not.
      final optionRow = await (_database.select(
        _database.sellingOptions,
      )..where((table) => table.barcode.equals(normalized))).getSingleOrNull();
      if (optionRow != null) {
        productRow =
            await (_database.select(_database.products)
                  ..where((table) => table.id.equals(optionRow.productId)))
                .getSingleOrNull();
      }
    }
    if (productRow == null) return const UnknownBarcodeResolution();

    final product = await _loadProduct(productRow);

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

  Future<Product> _loadProduct(ProductRow row) async {
    final optionRows =
        await (_database.select(_database.sellingOptions)
              ..where((table) => table.productId.equals(row.id))
              ..orderBy([(table) => OrderingTerm.asc(table.sortOrder)]))
            .get();

    final activeOptions = <SellingOption>[];
    final retiredOptions = <SellingOption>[];
    for (final option in optionRows) {
      final mapped = SellingOption(
        id: option.id,
        productId: option.productId,
        label: option.label,
        baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
        pricePaise: option.pricePaise,
        pricedBaseQuantity: option.pricedBaseQuantity,
        sortOrder: option.sortOrder,
        kind: SellingOptionKind.fromWire(option.kind),
        isActive: option.isActive,
        barcode: option.barcode,
        version: option.version,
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
      costPricePaise: row.costPricePaise,
      costBasisBaseQuantity: row.costBasisBaseQuantity,
      defaultSellingPricePaise: row.defaultSellingPricePaise,
      baseUnit: BaseUnit.fromWire(row.baseUnit),
      stockBaseQuantity: row.stockBaseQuantity,
      committedBaseQuantity: row.committedBaseQuantity,
      lowStockThresholdBaseQuantity: row.lowStockThresholdBaseQuantity,
      sellingOptions: activeOptions,
      retiredSellingOptions: retiredOptions,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      version: row.version,
      isActive: row.isActive,
      deactivatedAt: row.deactivatedAt,
    );
  }
}

String? _normalizeOptional(String? value) {
  final normalized = value?.trim();
  return normalized == null || normalized.isEmpty ? null : normalized;
}
