import 'dart:async';

import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:uuid/uuid.dart';

class RemoteProductRepository implements ProductRepository {
  RemoteProductRepository({required this.apiClient, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final ApiClient apiClient;
  final Uuid _uuid;

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool _isValidUuid(String? id) {
    if (id == null) return false;
    return _uuidRegex.hasMatch(id.trim());
  }

  @override
  Stream<List<Product>> watchProducts({String query = ''}) {
    // For backwards compatibility if any legacy code calls watchProducts,
    // though the UI will use listProducts / FutureProvider.
    return Stream.fromFuture(listProducts(query: query));
  }

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async {
    final queryParams = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
      if (query.trim().isNotEmpty) 'query': query.trim(),
      if (status != ProductListStatus.active) 'status': status.name,
    };

    final response = await apiClient.get(
      '/api/v1/products',
      queryParams: queryParams,
    );
    if (response is Map<String, dynamic> && response['items'] is List) {
      final items = response['items'] as List<dynamic>;
      return items
          .map((json) => _mapProductFromJson(json as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  @override
  Future<Product?> findByBarcode(String barcode) async {
    final normalized = barcode.trim();
    if (normalized.isEmpty) return null;

    try {
      final response = await apiClient.get(
        '/api/v1/products/by-barcode/$normalized',
      );
      if (response is Map<String, dynamic>) {
        return _mapProductFromJson(response);
      }
      return null;
    } on NotFoundException {
      return null;
    }
  }

  @override
  Future<Product?> getById(String id) async {
    try {
      final response = await apiClient.get('/api/v1/products/$id');
      if (response is Map<String, dynamic>) {
        return _mapProductFromJson(response);
      }
      return null;
    } on NotFoundException {
      return null;
    }
  }

  @override
  Future<Product> createProduct(
    ProductDraft draft, {
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();
    final body = {
      'name': draft.name,
      'barcode': draft.barcode?.trim().isEmpty == true
          ? null
          : draft.barcode?.trim(),
      'catalog_entry_id': draft.catalogEntryId,
      'image_key': null, // Photo upload deferred per spec section 3.4
      'category': draft.category?.trim().isEmpty == true
          ? null
          : draft.category?.trim(),
      'hsn_code': draft.hsnCode?.trim().isEmpty == true
          ? null
          : draft.hsnCode?.trim(),
      'cost_price_paise': draft.costPricePaise,
      'cost_basis_base_quantity': draft.costBasisBaseQuantity,
      'default_selling_price_paise': draft.defaultSellingPricePaise,
      'base_unit': draft.baseUnit.name,
      'opening_stock_base_quantity': draft.openingStockBaseQuantity,
      'low_stock_threshold': draft.lowStockThresholdBaseQuantity,
      'selling_options': draft.sellingOptions
          .asMap()
          .entries
          .map(
            (entry) => {
              'label': entry.value.label,
              'base_units_per_input_unit': entry.value.baseUnitsPerInputUnit,
              'price_paise': entry.value.pricePaise,
              'priced_base_quantity': entry.value.pricedBaseQuantity,
              'sort_order': entry.key,
              'kind': entry.value.kind.name,
              'barcode': entry.value.barcode?.trim().isEmpty == true
                  ? null
                  : entry.value.barcode?.trim(),
            },
          )
          .toList(),
    };

    final response = await apiClient.post(
      '/api/v1/products',
      body: body,
      idempotencyKey: key,
    );
    return _mapProductFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Product> updateProduct(
    Product product, {
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();
    final body = {
      'name': product.name,
      'barcode': product.barcode?.trim().isEmpty == true
          ? null
          : product.barcode?.trim(),
      'image_key': null,
      'category': product.category?.trim().isEmpty == true
          ? null
          : product.category?.trim(),
      'hsn_code': product.hsnCode?.trim().isEmpty == true
          ? null
          : product.hsnCode?.trim(),
      'cost_price_paise': product.costPricePaise,
      'cost_basis_base_quantity': product.costBasisBaseQuantity,
      'default_selling_price_paise': product.defaultSellingPricePaise,
      'base_unit': product.baseUnit.name,
      'low_stock_threshold': product.lowStockThresholdBaseQuantity,
      'selling_options': product.allSellingOptions
          .map(
            (option) => {
              'id': _isValidUuid(option.id) ? option.id : null,
              'label': option.label,
              'base_units_per_input_unit': option.baseUnitsPerInputUnit,
              'price_paise': option.pricePaise,
              'priced_base_quantity': option.pricedBaseQuantity,
              'sort_order': option.sortOrder,
              'kind': option.kind.name,
              'barcode': option.barcode?.trim().isEmpty == true
                  ? null
                  : option.barcode?.trim(),
              // Always explicit. A not-yet-saved option (no real id) is new and
              // therefore active.
              'is_active': _isValidUuid(option.id) ? option.isActive : true,
            },
          )
          .toList(),
    };

    try {
      final response = await apiClient.patch(
        '/api/v1/products/${product.id}',
        body: body,
        idempotencyKey: key,
        ifMatch: product.version,
      );
      return _mapProductFromJson(response as Map<String, dynamic>);
    } on VersionConflictException {
      try {
        await getById(product.id);
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();
    final body = {
      'delta_base_quantity': adjustment.deltaBaseQuantity,
      'type': adjustment.type == StockTransactionType.addition
          ? 'addition'
          : 'correction',
      'reason': adjustment.reason?.trim().isEmpty == true
          ? null
          : adjustment.reason?.trim(),
    };

    final response = await apiClient.post(
      '/api/v1/products/${adjustment.productId}/stock-adjustments',
      body: body,
      idempotencyKey: key,
    );

    // Stock adjustment endpoint returns StockAdjustmentResponse.
    // Fetch latest product representation per section 6.3.
    final updatedProduct = await getById(adjustment.productId);
    if (updatedProduct != null) {
      return updatedProduct;
    }

    // Fallback if fetch fails
    final resp = response as Map<String, dynamic>;
    final newStock = resp['new_stock_base_quantity'] as int;
    final current = await getById(adjustment.productId);
    if (current != null) {
      return current.copyWith(stockBaseQuantity: newStock);
    }
    throw const NotFoundException('Product not found after stock adjustment');
  }

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) async {
    final Map<String, dynamic> receiptPayload = switch (receipt) {
      PackStockReceipt pack => {
        'kind': 'pack',
        'selling_option_id': pack.sellingOptionId,
        'pack_count': pack.packCount,
        'total_cost_paise': pack.totalCostPaise ?? 0,
        'selling_price_paise': pack.sellingPricePaise,
      },
      CustomStockReceipt custom => {
        'kind': 'custom',
        'input_quantity': custom.inputQuantity,
        'input_unit': custom.inputUnit.name,
        'total_cost_paise': custom.totalCostPaise ?? 0,
        'selling_price_paise': custom.sellingPricePaise,
      },
    };

    final body = {'type': 'addition', 'receipt': receiptPayload};

    await apiClient.post(
      '/api/v1/products/$productId/stock-adjustments',
      body: body,
      idempotencyKey: idempotencyKey,
    );

    final updatedProduct = await getById(productId);
    if (updatedProduct != null) {
      return updatedProduct;
    }
    throw const NotFoundException('Product not found after stock receipt');
  }

  @override
  Future<List<StockTransaction>> listStockTransactions(String productId) async {
    final response = await apiClient.get('/api/v1/products/$productId/ledger');
    if (response is List) {
      return response
          .map((json) => _mapLedgerEntryFromJson(json as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      return const UnknownBarcodeResolution();
    }

    final response = await apiClient.get(
      '/api/v1/barcodes/resolve',
      queryParams: {'code': trimmed},
    );

    if (response is! Map<String, dynamic>) {
      throw FormatException(
        'Unexpected response from barcode resolve: $response',
      );
    }

    final resolution = response['resolution'] as String?;
    switch (resolution) {
      case 'store_assignment':
        final productJson = response['product'];
        if (productJson is! Map<String, dynamic>) {
          throw const FormatException('store_assignment missing product');
        }
        return StoreAssignmentResolution(
          _mapProductFromJson(productJson),
          sellingOptionId: response['selling_option_id'] as String?,
        );
      case 'inactive_product':
        final productJson = response['product'];
        if (productJson is! Map<String, dynamic>) {
          throw const FormatException('inactive_product missing product');
        }
        return InactiveProductResolution(_mapProductFromJson(productJson));
      case 'inactive_option':
        final productJson = response['product'];
        final optionId = response['selling_option_id'];
        if (productJson is! Map<String, dynamic> || optionId is! String) {
          throw const FormatException(
            'inactive_option missing product or selling_option_id',
          );
        }
        return InactiveOptionResolution(
          _mapProductFromJson(productJson),
          sellingOptionId: optionId,
        );
      case 'catalog_suggestion':
        final suggestionJson = response['suggestion'];
        if (suggestionJson is! Map<String, dynamic>) {
          throw const FormatException(
            'catalog_suggestion missing suggestion payload',
          );
        }
        return CatalogSuggestionResolution(
          _mapCatalogSuggestionFromJson(suggestionJson),
        );
      case 'unknown':
        return const UnknownBarcodeResolution();
      default:
        throw FormatException('Unknown barcode resolution: $resolution');
    }
  }

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) => _setLifecycle(product, 'deactivate', idempotencyKey);

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) => _setLifecycle(product, 'restore', idempotencyKey);

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    await apiClient.delete(
      '/api/v1/products/${product.id}',
      ifMatch: product.version,
      idempotencyKey: idempotencyKey,
    );
  }

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) async {
    final response = await apiClient.put(
      '/api/v1/products/${product.id}/barcode',
      body: {'code': code, 'selling_option_id': ?sellingOptionId},
      ifMatch: product.version,
      idempotencyKey: idempotencyKey,
    );
    return _mapProductFromJson(response as Map<String, dynamic>);
  }

  Future<Product> _setLifecycle(
    Product product,
    String action,
    String idempotencyKey,
  ) async {
    final response = await apiClient.post(
      '/api/v1/products/${product.id}/$action',
      ifMatch: product.version,
      idempotencyKey: idempotencyKey,
    );
    return _mapProductFromJson(response as Map<String, dynamic>);
  }

  CatalogSuggestion _mapCatalogSuggestionFromJson(Map<String, dynamic> json) {
    final netUnitStr = json['net_content_unit'] as String?;
    final confStr = json['confidence'] as String;
    final lastVerified = json['last_verified_at'] as String?;

    return CatalogSuggestion(
      catalogEntryId: json['catalog_entry_id'] as String,
      code: json['code'] as String,
      suggestedName: json['suggested_name'] as String,
      brand: json['brand'] as String?,
      suggestedCategory: json['suggested_category'] as String?,
      netContentValue: (json['net_content_value'] as num?)?.toInt(),
      netContentUnit: netUnitStr == null ? null : BaseUnit.fromWire(netUnitStr),
      source: json['source'] as String,
      confidence: CatalogConfidence.fromWire(confStr),
      lastVerifiedAt: lastVerified == null
          ? null
          : DateTime.parse(lastVerified).toUtc(),
    );
  }

  Product _mapProductFromJson(Map<String, dynamic> json) {
    final baseUnitStr = json['base_unit'] as String;
    final baseUnit = switch (baseUnitStr) {
      'piece' => BaseUnit.piece,
      'gram' => BaseUnit.gram,
      'millilitre' => BaseUnit.millilitre,
      _ => throw FormatException('Unknown base unit: $baseUnitStr'),
    };

    // The API returns every option in one list; the domain keeps the sellable
    // ones apart from the ones the shopkeeper has switched off.
    final rawOptions = json['selling_options'] as List<dynamic>? ?? [];
    final mapped = rawOptions
        .map(
          (optJson) => _mapSellingOptionFromJson(
            optJson as Map<String, dynamic>,
            json['id'] as String,
          ),
        )
        .toList();
    final options = mapped.where((o) => o.isActive).toList();
    final retiredOptions = mapped.where((o) => !o.isActive).toList();
    final deactivatedAt = json['deactivated_at'] as String?;

    return Product(
      id: json['id'] as String,
      barcode: json['barcode'] as String?,
      name: json['name'] as String,
      imagePath: null,
      category: json['category'] as String?,
      hsnCode: json['hsn_code'] as String?,
      costPricePaise: json['cost_price_paise'] as int,
      costBasisBaseQuantity: json['cost_basis_base_quantity'] as int?,
      defaultSellingPricePaise: json['default_selling_price_paise'] as int,
      baseUnit: baseUnit,
      stockBaseQuantity: json['stock_base_quantity'] as int,
      lowStockThresholdBaseQuantity: json['low_stock_threshold'] as int?,
      sellingOptions: options,
      retiredSellingOptions: retiredOptions,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
      version: json['version'] as int? ?? 1,
      isActive: json['is_active'] as bool? ?? true,
      deactivatedAt: deactivatedAt == null
          ? null
          : DateTime.parse(deactivatedAt).toUtc(),
      primaryImageId: json['primary_image_id'] as String?,
      imageCount: json['image_count'] as int? ?? 0,
    );
  }

  SellingOption _mapSellingOptionFromJson(
    Map<String, dynamic> json,
    String productId,
  ) {
    final active = json['is_active'];
    if (active is! bool) {
      throw FormatException('Unexpected selling option lifecycle: $active');
    }
    return SellingOption(
      id: json['id'] as String,
      productId: productId,
      label: json['label'] as String,
      baseUnitsPerInputUnit: json['base_units_per_input_unit'] as int,
      pricePaise: json['price_paise'] as int,
      pricedBaseQuantity: json['priced_base_quantity'] as int,
      sortOrder: json['sort_order'] as int,
      kind: SellingOptionKind.fromWire(json['kind'] as String),
      isActive: active,
      barcode: json['barcode'] as String?,
      version: json['version'] as int? ?? 1,
    );
  }

  StockTransaction _mapLedgerEntryFromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String;
    final type = StockTransactionType.fromWire(typeStr);

    final receiptKindStr = json['receipt_kind'] as String?;
    final receiptKind = receiptKindStr == null
        ? null
        : StockReceiptKind.fromWire(receiptKindStr);

    final receiptUnitStr = json['receipt_input_unit'] as String?;
    final receiptInputUnit = receiptUnitStr == null
        ? null
        : ReceiptInputUnit.fromWire(receiptUnitStr);

    return StockTransaction(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      deltaBaseQuantity: json['delta_base_quantity'] as int,
      type: type,
      reason: json['reason'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      receiptKind: receiptKind,
      receiptSellingOptionId: json['receipt_selling_option_id'] as String?,
      receiptInputQuantity: json['receipt_input_quantity'] as String?,
      receiptInputUnit: receiptInputUnit,
      receiptUnitLabel: json['receipt_unit_label'] as String?,
      receiptUnitBaseQuantity: (json['receipt_unit_base_quantity'] as num?)
          ?.toInt(),
      receiptTotalCostPaise: (json['receipt_total_cost_paise'] as num?)
          ?.toInt(),
      receiptSellingPricePaise: (json['receipt_selling_price_paise'] as num?)
          ?.toInt(),
      receiptSellingPriceBasisBaseQuantity:
          (json['receipt_selling_price_basis_base_quantity'] as num?)?.toInt(),
      receiptPrimarySellingOptionId:
          json['receipt_primary_selling_option_id'] as String?,
    );
  }
}
