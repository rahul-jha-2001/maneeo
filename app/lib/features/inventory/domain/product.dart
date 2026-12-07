import 'package:maneeo/core/models/quantity.dart';

enum StockTransactionType {
  opening,
  addition,
  correction,
  sale;

  static StockTransactionType fromWire(String value) => switch (value) {
    'opening' => StockTransactionType.opening,
    'addition' => StockTransactionType.addition,
    'correction' => StockTransactionType.correction,
    'sale' => StockTransactionType.sale,
    _ => throw FormatException('Unknown stock transaction type: $value'),
  };
}

enum ReceiptInputUnit {
  piece,
  gram,
  kilogram,
  millilitre,
  litre;

  static ReceiptInputUnit fromWire(String value) => switch (value) {
    'piece' => ReceiptInputUnit.piece,
    'gram' => ReceiptInputUnit.gram,
    'kilogram' => ReceiptInputUnit.kilogram,
    'millilitre' => ReceiptInputUnit.millilitre,
    'litre' => ReceiptInputUnit.litre,
    _ => throw FormatException('Unknown receipt input unit: $value'),
  };
}

enum StockReceiptKind {
  pack,
  custom;

  static StockReceiptKind fromWire(String value) => switch (value) {
    'pack' => StockReceiptKind.pack,
    'custom' => StockReceiptKind.custom,
    _ => throw FormatException('Unknown stock receipt kind: $value'),
  };
}

sealed class StockReceipt {
  const StockReceipt({
    required this.totalCostPaise,
    required this.sellingPricePaise,
  });
  final int totalCostPaise;
  final int sellingPricePaise;
}

final class PackStockReceipt extends StockReceipt {
  const PackStockReceipt({
    required this.sellingOptionId,
    required this.packCount,
    required super.totalCostPaise,
    required super.sellingPricePaise,
  });
  final String sellingOptionId;
  final int packCount;
}

final class CustomStockReceipt extends StockReceipt {
  const CustomStockReceipt({
    required this.inputQuantity,
    required this.inputUnit,
    required super.totalCostPaise,
    required super.sellingPricePaise,
  });
  final String inputQuantity;
  final ReceiptInputUnit inputUnit;
}

enum SellingOptionKind {
  measured,
  fixed;

  static SellingOptionKind fromWire(String value) => switch (value) {
    'measured' => SellingOptionKind.measured,
    'fixed' => SellingOptionKind.fixed,
    _ => throw FormatException('Unknown selling option kind: $value'),
  };
}

final class ProductDraft {
  const ProductDraft({
    this.barcode,
    this.catalogEntryId,
    required this.name,
    this.imagePath,
    this.category,
    this.hsnCode,
    required this.costPricePaise,
    this.costBasisBaseQuantity,
    required this.defaultSellingPricePaise,
    required this.baseUnit,
    this.openingStockBaseQuantity = 0,
    this.lowStockThresholdBaseQuantity,
    required this.sellingOptions,
  });

  final String? barcode;
  final String? catalogEntryId;
  final String name;
  final String? imagePath;
  final String? category;
  final String? hsnCode;
  final int costPricePaise;
  final int? costBasisBaseQuantity;
  final int defaultSellingPricePaise;
  final BaseUnit baseUnit;
  final int openingStockBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final List<SellingOptionDraft> sellingOptions;
}

final class SellingOptionDraft {
  const SellingOptionDraft({
    this.id,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.kind,
    this.barcode,
  });

  final String? id;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final SellingOptionKind kind;
  final String? barcode;
}

final class SellingOption {
  const SellingOption({
    required this.id,
    required this.productId,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.sortOrder,
    required this.kind,
    required this.isActive,
    this.barcode,
    this.version = 1,
  });

  final String id;
  final String productId;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final int sortOrder;
  final SellingOptionKind kind;
  final bool isActive;
  final String? barcode;
  final int version;

  SellingOption copyWith({
    String? id,
    String? productId,
    String? label,
    int? baseUnitsPerInputUnit,
    int? pricePaise,
    int? pricedBaseQuantity,
    int? sortOrder,
    SellingOptionKind? kind,
    bool? isActive,
    Object? barcode = _notProvided,
    int? version,
  }) {
    return SellingOption(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      label: label ?? this.label,
      baseUnitsPerInputUnit:
          baseUnitsPerInputUnit ?? this.baseUnitsPerInputUnit,
      pricePaise: pricePaise ?? this.pricePaise,
      pricedBaseQuantity: pricedBaseQuantity ?? this.pricedBaseQuantity,
      sortOrder: sortOrder ?? this.sortOrder,
      kind: kind ?? this.kind,
      isActive: isActive ?? this.isActive,
      barcode: identical(barcode, _notProvided)
          ? this.barcode
          : (barcode as String?),
      version: version ?? this.version,
    );
  }
}

const _notProvided = Object();

/// Which products a list request returns. The default is active only.
enum ProductListStatus { active, inactive, negative, all }

final class Product {
  const Product({
    required this.id,
    this.barcode,
    required this.name,
    this.imagePath,
    this.category,
    this.hsnCode,
    required this.costPricePaise,
    this.costBasisBaseQuantity,
    required this.defaultSellingPricePaise,
    required this.baseUnit,
    required this.stockBaseQuantity,
    this.committedBaseQuantity = 0,
    this.lowStockThresholdBaseQuantity,
    required this.sellingOptions,
    this.retiredSellingOptions = const [],
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
    this.isActive = true,
    this.deactivatedAt,
    this.primaryImageId,
    this.imageCount = 0,
  });

  final String id;
  final String? barcode;
  final String name;
  final String? imagePath;
  final String? category;
  final String? hsnCode;
  final int costPricePaise;
  final int? costBasisBaseQuantity;
  final int defaultSellingPricePaise;
  final BaseUnit baseUnit;
  final int stockBaseQuantity;

  /// Base units held for accepted orders (synced); not part of the stock edit
  /// flow, so [copyWith] carries it over unchanged.
  final int committedBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final List<SellingOption> sellingOptions;
  final List<SellingOption> retiredSellingOptions;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  /// False when the shopkeeper stopped carrying the product. An inactive
  /// product keeps its stock, options and barcode ownership.
  final bool isActive;
  final DateTime? deactivatedAt;

  /// The photo shown in lists, or null when the product has none.
  final String? primaryImageId;
  final int imageCount;

  List<SellingOption> get activeSellingOptions =>
      ([...sellingOptions]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  List<SellingOption> get allSellingOptions => [
    ...activeSellingOptions,
    ...([...retiredSellingOptions]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder))),
  ];

  bool get isLowStock {
    if (stockBaseQuantity < 0) return true;
    final threshold = lowStockThresholdBaseQuantity;
    return threshold != null && stockBaseQuantity <= threshold;
  }

  Product copyWith({
    String? barcode,
    String? name,
    String? imagePath,
    String? category,
    Object? hsnCode = _notProvided,
    int? costPricePaise,
    Object? costBasisBaseQuantity = _notProvided,
    int? defaultSellingPricePaise,
    BaseUnit? baseUnit,
    int? stockBaseQuantity,
    int? lowStockThresholdBaseQuantity,
    List<SellingOption>? sellingOptions,
    List<SellingOption>? retiredSellingOptions,
    DateTime? updatedAt,
    int? version,
    bool? isActive,
    Object? deactivatedAt = _notProvided,
    Object? primaryImageId = _notProvided,
    int? imageCount,
  }) {
    return Product(
      id: id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      category: category ?? this.category,
      hsnCode: identical(hsnCode, _notProvided)
          ? this.hsnCode
          : hsnCode as String?,
      costPricePaise: costPricePaise ?? this.costPricePaise,
      costBasisBaseQuantity: identical(costBasisBaseQuantity, _notProvided)
          ? this.costBasisBaseQuantity
          : costBasisBaseQuantity as int?,
      defaultSellingPricePaise:
          defaultSellingPricePaise ?? this.defaultSellingPricePaise,
      baseUnit: baseUnit ?? this.baseUnit,
      stockBaseQuantity: stockBaseQuantity ?? this.stockBaseQuantity,
      committedBaseQuantity: committedBaseQuantity,
      lowStockThresholdBaseQuantity:
          lowStockThresholdBaseQuantity ?? this.lowStockThresholdBaseQuantity,
      sellingOptions: sellingOptions ?? this.sellingOptions,
      retiredSellingOptions:
          retiredSellingOptions ?? this.retiredSellingOptions,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      isActive: isActive ?? this.isActive,
      deactivatedAt: identical(deactivatedAt, _notProvided)
          ? this.deactivatedAt
          : deactivatedAt as DateTime?,
      primaryImageId: identical(primaryImageId, _notProvided)
          ? this.primaryImageId
          : primaryImageId as String?,
      imageCount: imageCount ?? this.imageCount,
    );
  }
}

final class StockAdjustment {
  const StockAdjustment({
    required this.productId,
    required this.deltaBaseQuantity,
    required this.type,
    this.reason,
  });

  final String productId;
  final int deltaBaseQuantity;
  final StockTransactionType type;
  final String? reason;
}

final class StockTransaction {
  const StockTransaction({
    required this.id,
    required this.productId,
    required this.deltaBaseQuantity,
    required this.type,
    this.reason,
    required this.createdAt,
    this.receiptKind,
    this.receiptSellingOptionId,
    this.receiptInputQuantity,
    this.receiptInputUnit,
    this.receiptUnitLabel,
    this.receiptUnitBaseQuantity,
    this.receiptTotalCostPaise,
    this.receiptSellingPricePaise,
    this.receiptSellingPriceBasisBaseQuantity,
    this.receiptPrimarySellingOptionId,
  });

  final String id;
  final String productId;
  final int deltaBaseQuantity;
  final StockTransactionType type;
  final String? reason;
  final DateTime createdAt;
  final StockReceiptKind? receiptKind;
  final String? receiptSellingOptionId;
  final String? receiptInputQuantity;
  final ReceiptInputUnit? receiptInputUnit;
  final String? receiptUnitLabel;
  final int? receiptUnitBaseQuantity;
  final int? receiptTotalCostPaise;
  final int? receiptSellingPricePaise;
  final int? receiptSellingPriceBasisBaseQuantity;
  final String? receiptPrimarySellingOptionId;
}
