import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/domain/product.dart';

enum CatalogConfidence {
  high,
  medium,
  low;

  static CatalogConfidence fromWire(String value) => switch (value) {
    'high' => CatalogConfidence.high,
    'medium' => CatalogConfidence.medium,
    'low' => CatalogConfidence.low,
    _ => throw FormatException('Unknown catalog confidence: $value'),
  };
}

final class CatalogSuggestion {
  const CatalogSuggestion({
    required this.catalogEntryId,
    required this.code,
    required this.suggestedName,
    this.brand,
    this.suggestedCategory,
    this.netContentValue,
    this.netContentUnit,
    required this.source,
    required this.confidence,
    this.lastVerifiedAt,
  });

  final String catalogEntryId;
  final String code;
  final String suggestedName;
  final String? brand;
  final String? suggestedCategory;
  final int? netContentValue;
  final BaseUnit? netContentUnit;
  final String source;
  final CatalogConfidence confidence;
  final DateTime? lastVerifiedAt;
}

sealed class BarcodeResolution {
  const BarcodeResolution();
}

final class StoreAssignmentResolution extends BarcodeResolution {
  const StoreAssignmentResolution(this.product, {this.sellingOptionId});
  final Product product;
  final String? sellingOptionId;
}

/// The store owns this code but the product is not currently active.
final class InactiveProductResolution extends BarcodeResolution {
  const InactiveProductResolution(this.product);
  final Product product;
}

/// The store owns this exact pack code but that option is not currently sold.
/// It never falls back to another option or a generic sale.
final class InactiveOptionResolution extends BarcodeResolution {
  const InactiveOptionResolution(this.product, {required this.sellingOptionId});
  final Product product;
  final String sellingOptionId;
}

final class CatalogSuggestionResolution extends BarcodeResolution {
  const CatalogSuggestionResolution(this.suggestion);
  final CatalogSuggestion suggestion;
}

final class UnknownBarcodeResolution extends BarcodeResolution {
  const UnknownBarcodeResolution();
}
