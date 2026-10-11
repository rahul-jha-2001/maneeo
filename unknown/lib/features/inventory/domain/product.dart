import 'package:unknown/core/models/quantity.dart';

enum StockTransactionType { opening, addition, correction, sale }

final class ProductDraft {
  const ProductDraft({
    this.barcode,
    required this.name,
    this.imagePath,
    this.category,
    required this.costPricePaise,
    required this.defaultSellingPricePaise,
    required this.baseUnit,
    this.openingStockBaseQuantity = 0,
    this.lowStockThresholdBaseQuantity,
    required this.sellingOptions,
  });

  final String? barcode;
  final String name;
  final String? imagePath;
  final String? category;
  final int costPricePaise;
  final int defaultSellingPricePaise;
  final BaseUnit baseUnit;
  final int openingStockBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final List<SellingOptionDraft> sellingOptions;
}

final class SellingOptionDraft {
  const SellingOptionDraft({
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
  });

  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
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
    this.version = 1,
  });

  final String id;
  final String productId;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final int sortOrder;
  final int version;
}

final class Product {
  const Product({
    required this.id,
    this.barcode,
    required this.name,
    this.imagePath,
    this.category,
    required this.costPricePaise,
    required this.defaultSellingPricePaise,
    required this.baseUnit,
    required this.stockBaseQuantity,
    this.lowStockThresholdBaseQuantity,
    required this.sellingOptions,
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
  });

  final String id;
  final String? barcode;
  final String name;
  final String? imagePath;
  final String? category;
  final int costPricePaise;
  final int defaultSellingPricePaise;
  final BaseUnit baseUnit;
  final int stockBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final List<SellingOption> sellingOptions;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  bool get isLowStock {
    final threshold = lowStockThresholdBaseQuantity;
    return threshold != null && stockBaseQuantity <= threshold;
  }

  Product copyWith({
    String? barcode,
    String? name,
    String? imagePath,
    String? category,
    int? costPricePaise,
    int? defaultSellingPricePaise,
    BaseUnit? baseUnit,
    int? stockBaseQuantity,
    int? lowStockThresholdBaseQuantity,
    List<SellingOption>? sellingOptions,
    DateTime? updatedAt,
    int? version,
  }) {
    return Product(
      id: id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      category: category ?? this.category,
      costPricePaise: costPricePaise ?? this.costPricePaise,
      defaultSellingPricePaise:
          defaultSellingPricePaise ?? this.defaultSellingPricePaise,
      baseUnit: baseUnit ?? this.baseUnit,
      stockBaseQuantity: stockBaseQuantity ?? this.stockBaseQuantity,
      lowStockThresholdBaseQuantity:
          lowStockThresholdBaseQuantity ?? this.lowStockThresholdBaseQuantity,
      sellingOptions: sellingOptions ?? this.sellingOptions,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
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
  });

  final String id;
  final String productId;
  final int deltaBaseQuantity;
  final StockTransactionType type;
  final String? reason;
  final DateTime createdAt;
}
