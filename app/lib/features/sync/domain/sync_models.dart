import 'dart:convert';
import 'dart:typed_data';

import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

/// Raised when a device sync payload cannot be trusted as-is.
///
/// Snapshot payloads are fully parsed and validated before any Drift
/// transaction opens. A thrown [SyncPayloadException] means the whole dataset
/// must be rejected and the previous complete snapshot retained.
class SyncPayloadException implements Exception {
  const SyncPayloadException(this.message, {this.field});

  final String message;
  final String? field;

  @override
  String toString() =>
      'SyncPayloadException: $message${field != null ? ' (field: $field)' : ''}';
}

/// One dataset the device cache stores and can refresh independently.
///
/// A confirmed remote mutation marks the datasets it can affect as stale
/// (spec §12.4). Marking a dataset stale never erases its valid cached rows; it
/// only records that a manifest confirmation check is due.
enum SyncDataset { catalog, stock, embeddings }

/// Wire encoding used for embedding vectors. Only little-endian Float32
/// Base64 is defined by the sync contract; anything else is rejected so a
/// future encoding is never silently misread as Float32 bytes.
enum EmbeddingEncoding {
  float32LeBase64;

  static EmbeddingEncoding fromWire(String value) => switch (value) {
    'float32_le_base64' => EmbeddingEncoding.float32LeBase64,
    _ => throw SyncPayloadException(
      'Unknown embedding encoding: "$value".',
      field: 'encoding',
    ),
  };

  String get wireValue => switch (this) {
    EmbeddingEncoding.float32LeBase64 => 'float32_le_base64',
  };
}

/// Embedding model descriptor advertised by the manifest (`embedding_model`).
final class SyncEmbeddingModel {
  const SyncEmbeddingModel({
    required this.id,
    required this.dimension,
    required this.encoding,
  });

  factory SyncEmbeddingModel.fromJson(Map<String, dynamic> json) {
    return SyncEmbeddingModel(
      id: _requireNonEmptyString(json, 'id'),
      dimension: _requirePositiveInt(json, 'dimension'),
      encoding: EmbeddingEncoding.fromWire(
        _requireNonEmptyString(json, 'encoding'),
      ),
    );
  }

  final String id;
  final int dimension;
  final EmbeddingEncoding encoding;

  @override
  bool operator ==(Object other) =>
      other is SyncEmbeddingModel &&
      other.id == id &&
      other.dimension == dimension &&
      other.encoding == encoding;

  @override
  int get hashCode => Object.hash(id, dimension, encoding);
}

/// `GET /api/v1/sync/manifest` response.
final class SyncManifest {
  const SyncManifest({
    required this.storeId,
    required this.catalogRevision,
    required this.stockRevision,
    required this.embeddingRevision,
    required this.embeddingModel,
    required this.generatedAt,
  });

  factory SyncManifest.fromJson(
    Map<String, dynamic> json, {
    required String expectedStoreId,
  }) {
    final modelJson = json['embedding_model'];
    if (modelJson is! Map<String, dynamic>) {
      throw const SyncPayloadException(
        'Missing "embedding_model".',
        field: 'embedding_model',
      );
    }
    return SyncManifest(
      storeId: _requireStoreId(json, expectedStoreId),
      catalogRevision: _requirePositiveInt(json, 'catalog_revision'),
      stockRevision: _requirePositiveInt(json, 'stock_revision'),
      embeddingRevision: _requirePositiveInt(json, 'embedding_revision'),
      embeddingModel: SyncEmbeddingModel.fromJson(modelJson),
      generatedAt: _requireUtcDateTime(json, 'generated_at'),
    );
  }

  final String storeId;
  final int catalogRevision;
  final int stockRevision;
  final int embeddingRevision;
  final SyncEmbeddingModel embeddingModel;
  final DateTime generatedAt;

  @override
  bool operator ==(Object other) =>
      other is SyncManifest &&
      other.storeId == storeId &&
      other.catalogRevision == catalogRevision &&
      other.stockRevision == stockRevision &&
      other.embeddingRevision == embeddingRevision &&
      other.embeddingModel == embeddingModel &&
      other.generatedAt == generatedAt;

  @override
  int get hashCode => Object.hash(
    storeId,
    catalogRevision,
    stockRevision,
    embeddingRevision,
    embeddingModel,
    generatedAt,
  );
}

/// One selling option inside a catalogue snapshot. Inactive options are kept
/// so the cache can preserve lifecycle state and historical references.
final class CatalogSellingOption {
  const CatalogSellingOption({
    required this.id,
    required this.productId,
    required this.label,
    required this.kind,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.sortOrder,
    required this.version,
    required this.isActive,
    this.barcode,
  });

  factory CatalogSellingOption.fromJson(
    Map<String, dynamic> json, {
    required String productId,
  }) {
    return CatalogSellingOption(
      id: _requireNonEmptyString(json, 'id'),
      productId: productId,
      label: _requireNonEmptyString(json, 'label'),
      kind: _parseSellingOptionKind(json['kind']),
      baseUnitsPerInputUnit: _requirePositiveInt(
        json,
        'base_units_per_input_unit',
      ),
      pricePaise: _requireNonNegativeInt(json, 'price_paise'),
      pricedBaseQuantity: _requirePositiveInt(json, 'priced_base_quantity'),
      sortOrder: _requireInt(json, 'sort_order'),
      version: _requirePositiveInt(json, 'version'),
      isActive: _requireBool(json, 'is_active'),
      barcode: _optionalString(json, 'barcode'),
    );
  }

  final String id;
  final String productId;
  final String label;
  final SellingOptionKind kind;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final int sortOrder;
  final int version;
  final bool isActive;
  final String? barcode;

  @override
  bool operator ==(Object other) =>
      other is CatalogSellingOption &&
      other.id == id &&
      other.productId == productId &&
      other.label == label &&
      other.kind == kind &&
      other.baseUnitsPerInputUnit == baseUnitsPerInputUnit &&
      other.pricePaise == pricePaise &&
      other.pricedBaseQuantity == pricedBaseQuantity &&
      other.sortOrder == sortOrder &&
      other.version == version &&
      other.isActive == isActive &&
      other.barcode == barcode;

  @override
  int get hashCode => Object.hash(
    id,
    productId,
    label,
    kind,
    baseUnitsPerInputUnit,
    pricePaise,
    pricedBaseQuantity,
    sortOrder,
    version,
    isActive,
    barcode,
  );
}

/// One product inside a catalogue snapshot.
///
/// [sellingOptions] holds every option in the order returned by the backend,
/// including inactive ones; the lifecycle-splitting getters mirror the
/// inventory product domain rules instead of inventing a second meaning.
final class CatalogProduct {
  const CatalogProduct({
    required this.id,
    required this.name,
    required this.baseUnit,
    required this.costPricePaise,
    required this.defaultSellingPricePaise,
    required this.sellingOptions,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    required this.isActive,
    this.barcode,
    this.category,
    this.hsnCode,
    this.costBasisBaseQuantity,
    this.lowStockThresholdBaseQuantity,
    this.deactivatedAt,
    this.primaryImageId,
    this.imageCount = 0,
  });

  factory CatalogProduct.fromJson(Map<String, dynamic> json) {
    final id = _requireNonEmptyString(json, 'id');
    final options = <CatalogSellingOption>[];
    for (final optionJson in _requireObjectList(json, 'selling_options')) {
      options.add(CatalogSellingOption.fromJson(optionJson, productId: id));
    }
    return CatalogProduct(
      id: id,
      name: _requireNonEmptyString(json, 'name'),
      baseUnit: _parseBaseUnit(json['base_unit']),
      costPricePaise: _requireNonNegativeInt(json, 'cost_price_paise'),
      defaultSellingPricePaise: _requireNonNegativeInt(
        json,
        'default_selling_price_paise',
      ),
      sellingOptions: options,
      createdAt: _requireUtcDateTime(json, 'created_at'),
      updatedAt: _requireUtcDateTime(json, 'updated_at'),
      version: _requirePositiveInt(json, 'version'),
      isActive: _optionalBool(json, 'is_active') ?? true,
      barcode: _optionalString(json, 'barcode'),
      category: _optionalString(json, 'category'),
      hsnCode: _optionalString(json, 'hsn_code'),
      costBasisBaseQuantity: _optionalInt(json, 'cost_basis_base_quantity'),
      lowStockThresholdBaseQuantity: _optionalInt(json, 'low_stock_threshold'),
      deactivatedAt: _optionalUtcDateTime(json, 'deactivated_at'),
      primaryImageId: _optionalString(json, 'primary_image_id'),
      imageCount: _optionalInt(json, 'image_count') ?? 0,
    );
  }

  final String id;
  final String name;
  final BaseUnit baseUnit;
  final int costPricePaise;
  final int defaultSellingPricePaise;
  final List<CatalogSellingOption> sellingOptions;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool isActive;
  final String? barcode;
  final String? category;
  final String? hsnCode;
  final int? costBasisBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final DateTime? deactivatedAt;
  final String? primaryImageId;
  final int imageCount;

  List<CatalogSellingOption> get activeSellingOptions => [
    for (final option in sellingOptions)
      if (option.isActive) option,
  ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  List<CatalogSellingOption> get inactiveSellingOptions => [
    for (final option in sellingOptions)
      if (!option.isActive) option,
  ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
}

/// `GET /api/v1/sync/catalog` response.
final class CatalogSnapshot {
  const CatalogSnapshot({
    required this.storeId,
    required this.revision,
    required this.products,
  });

  factory CatalogSnapshot.fromJson(
    Map<String, dynamic> json, {
    required String expectedStoreId,
  }) {
    final products = <CatalogProduct>[
      for (final productJson in _requireObjectList(json, 'products'))
        CatalogProduct.fromJson(productJson),
    ];
    return CatalogSnapshot(
      storeId: _requireStoreId(json, expectedStoreId),
      revision: _requirePositiveInt(json, 'revision'),
      products: products,
    );
  }

  final String storeId;
  final int revision;
  final List<CatalogProduct> products;
}

/// One product's stock inside a stock snapshot.
final class StockItem {
  const StockItem({
    required this.productId,
    required this.stockBaseQuantity,
    this.committedBaseQuantity = 0,
    required this.productVersion,
    required this.updatedAt,
  });

  factory StockItem.fromJson(Map<String, dynamic> json) {
    return StockItem(
      productId: _requireNonEmptyString(json, 'product_id'),
      stockBaseQuantity: _requireInt(json, 'stock_base_quantity'),
      committedBaseQuantity: json['committed_base_quantity'] == null
          ? 0
          : _requireInt(json, 'committed_base_quantity'),
      productVersion: _requirePositiveInt(json, 'product_version'),
      updatedAt: _requireUtcDateTime(json, 'updated_at'),
    );
  }

  final String productId;
  final int stockBaseQuantity;

  /// Base units held for accepted orders; 0 from servers that do not send it.
  final int committedBaseQuantity;
  final int productVersion;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) =>
      other is StockItem &&
      other.productId == productId &&
      other.stockBaseQuantity == stockBaseQuantity &&
      other.committedBaseQuantity == committedBaseQuantity &&
      other.productVersion == productVersion &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    productId,
    stockBaseQuantity,
    committedBaseQuantity,
    productVersion,
    updatedAt,
  );
}

/// `GET /api/v1/sync/stock` response. Includes every current product,
/// including inactive ones, so it is authoritative without tombstones.
final class StockSnapshot {
  const StockSnapshot({
    required this.storeId,
    required this.revision,
    required this.items,
  });

  factory StockSnapshot.fromJson(
    Map<String, dynamic> json, {
    required String expectedStoreId,
  }) {
    final items = <StockItem>[
      for (final itemJson in _requireObjectList(json, 'items'))
        StockItem.fromJson(itemJson),
    ];
    return StockSnapshot(
      storeId: _requireStoreId(json, expectedStoreId),
      revision: _requirePositiveInt(json, 'revision'),
      items: items,
    );
  }

  final String storeId;
  final int revision;
  final List<StockItem> items;
}

/// One image vector inside an embedding snapshot. The decoded bytes stay a
/// [Uint8List]; they are never converted into a JSON list.
final class EmbeddingItem {
  const EmbeddingItem({
    required this.imageId,
    required this.productId,
    required this.vectorBytes,
  });

  factory EmbeddingItem.fromJson(
    Map<String, dynamic> json, {
    required int dimension,
  }) {
    final imageId = _requireNonEmptyString(json, 'image_id');
    final vector = _requireNonEmptyString(json, 'vector');
    final Uint8List bytes;
    try {
      bytes = base64Decode(vector);
    } on FormatException {
      throw SyncPayloadException(
        'Embedding vector for image "$imageId" is not valid Base64.',
        field: 'vector',
      );
    }
    final expectedLength = dimension * 4;
    if (bytes.length != expectedLength) {
      throw SyncPayloadException(
        'Embedding vector for image "$imageId" is ${bytes.length} bytes '
        'but dimension $dimension requires $expectedLength.',
        field: 'vector',
      );
    }
    return EmbeddingItem(
      imageId: imageId,
      productId: _requireNonEmptyString(json, 'product_id'),
      vectorBytes: bytes,
    );
  }

  final String imageId;
  final String productId;
  final Uint8List vectorBytes;
}

/// `GET /api/v1/sync/embeddings` response.
final class EmbeddingSnapshot {
  const EmbeddingSnapshot({
    required this.storeId,
    required this.revision,
    required this.modelId,
    required this.dimension,
    required this.encoding,
    required this.items,
  });

  factory EmbeddingSnapshot.fromJson(
    Map<String, dynamic> json, {
    required String expectedStoreId,
    int? expectedDimension,
  }) {
    final dimension = _requirePositiveInt(json, 'dimension');
    if (expectedDimension != null && dimension != expectedDimension) {
      throw SyncPayloadException(
        'Embedding dimension $dimension does not match the advertised '
        'dimension $expectedDimension.',
        field: 'dimension',
      );
    }
    final items = <EmbeddingItem>[
      for (final itemJson in _requireObjectList(json, 'items'))
        EmbeddingItem.fromJson(itemJson, dimension: dimension),
    ];
    return EmbeddingSnapshot(
      storeId: _requireStoreId(json, expectedStoreId),
      revision: _requirePositiveInt(json, 'revision'),
      modelId: _requireNonEmptyString(json, 'model_id'),
      dimension: dimension,
      encoding: EmbeddingEncoding.fromWire(
        _requireNonEmptyString(json, 'encoding'),
      ),
      items: items,
    );
  }

  final String storeId;
  final int revision;
  final String modelId;
  final int dimension;
  final EmbeddingEncoding encoding;
  final List<EmbeddingItem> items;
}

// --- Shared parsing helpers -------------------------------------------------

/// Rejects an empty selection or a snapshot that belongs to another store.
String _requireStoreId(Map<String, dynamic> json, String expectedStoreId) {
  final expected = expectedStoreId.trim();
  if (expected.isEmpty) {
    throw const SyncPayloadException(
      'Selected store id is empty.',
      field: 'store_id',
    );
  }
  final storeId = _requireNonEmptyString(json, 'store_id');
  if (storeId != expected) {
    throw SyncPayloadException(
      'Snapshot store id "$storeId" does not match selected store '
      '"$expected".',
      field: 'store_id',
    );
  }
  return storeId;
}

String _requireNonEmptyString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw SyncPayloadException('Missing or empty "$key".', field: key);
  }
  return value;
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw SyncPayloadException('"$key" must be a string.', field: key);
  }
  return value;
}

int _requireInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw SyncPayloadException('Missing or non-integer "$key".', field: key);
  }
  return value;
}

int? _optionalInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! int) {
    throw SyncPayloadException('"$key" must be an integer.', field: key);
  }
  return value;
}

int _requirePositiveInt(Map<String, dynamic> json, String key) {
  final value = _requireInt(json, key);
  if (value <= 0) {
    throw SyncPayloadException('"$key" must be positive.', field: key);
  }
  return value;
}

int _requireNonNegativeInt(Map<String, dynamic> json, String key) {
  final value = _requireInt(json, key);
  if (value < 0) {
    throw SyncPayloadException('"$key" must not be negative.', field: key);
  }
  return value;
}

bool _requireBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw SyncPayloadException('Missing or non-boolean "$key".', field: key);
  }
  return value;
}

bool? _optionalBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! bool) {
    throw SyncPayloadException('"$key" must be a boolean.', field: key);
  }
  return value;
}

DateTime _requireUtcDateTime(Map<String, dynamic> json, String key) {
  final raw = _requireNonEmptyString(json, key);
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw SyncPayloadException('"$key" is not a valid timestamp.', field: key);
  }
  return parsed.toUtc();
}

DateTime? _optionalUtcDateTime(Map<String, dynamic> json, String key) {
  final raw = _optionalString(json, key);
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw SyncPayloadException('"$key" is not a valid timestamp.', field: key);
  }
  return parsed.toUtc();
}

List<Map<String, dynamic>> _requireObjectList(
  Map<String, dynamic> json,
  String key,
) {
  final value = json[key];
  if (value is! List) {
    throw SyncPayloadException('Missing or invalid "$key" list.', field: key);
  }
  final result = <Map<String, dynamic>>[];
  for (final entry in value) {
    if (entry is! Map<String, dynamic>) {
      throw SyncPayloadException(
        'Each entry in "$key" must be an object.',
        field: key,
      );
    }
    result.add(entry);
  }
  return result;
}

/// Reuses the inventory domain's canonical wire-to-domain interpretation.
BaseUnit _parseBaseUnit(Object? raw) {
  if (raw is! String || raw.isEmpty) {
    throw const SyncPayloadException('Missing base unit.', field: 'base_unit');
  }
  try {
    return BaseUnit.fromWire(raw);
  } on FormatException {
    throw SyncPayloadException(
      'Unknown base unit: "$raw".',
      field: 'base_unit',
    );
  }
}

/// Reuses the inventory domain's canonical option-kind interpretation.
SellingOptionKind _parseSellingOptionKind(Object? raw) {
  if (raw is! String || raw.isEmpty) {
    throw const SyncPayloadException(
      'Missing selling option kind.',
      field: 'kind',
    );
  }
  try {
    return SellingOptionKind.fromWire(raw);
  } on FormatException {
    throw SyncPayloadException(
      'Unknown selling option kind: "$raw".',
      field: 'kind',
    );
  }
}
