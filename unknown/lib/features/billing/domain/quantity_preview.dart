import 'package:unknown/l10n/app_localizations_en.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';

/// An exact, integer-only preview of a bill line quantity and total.
///
/// All amounts are in paise (money) or base units (quantity).
/// No doubles, no rounding ambiguity.
final class QuantityPreview {
  const QuantityPreview({
    required this.baseQuantity,
    required this.totalPaise,
    required this.stockBaseQuantity,
    required this.exceedsStock,
  });

  final int baseQuantity;
  final int totalPaise;
  final int stockBaseQuantity;
  final bool exceedsStock;

  /// Display-only projected stock after checkout. Floors at zero.
  int get projectedBaseQuantity =>
      exceedsStock ? 0 : stockBaseQuantity - baseQuantity;
}

/// Compute an exact preview for a bill line.
///
/// Delegates pricing to [priceForBaseQuantity] — the same integer half-up
/// formula the backend uses. No second pricing formula exists.
///
/// Throws [ArgumentError] if:
/// - [baseQuantity] is non-positive
/// - [option] is inactive
/// - [option] is fixed and [baseQuantity] is not divisible by
///   [option.baseUnitsPerInputUnit]
QuantityPreview previewLine({
  required SellingOption option,
  required int baseQuantity,
  required int stockBaseQuantity,
}) {
  if (baseQuantity <= 0) {
    throw ArgumentError.value(baseQuantity, 'baseQuantity', 'must be positive');
  }
  if (!option.isActive) {
    throw ArgumentError.value(option.id, 'option', 'must be active');
  }
  if (option.kind == SellingOptionKind.fixed &&
      baseQuantity % option.baseUnitsPerInputUnit != 0) {
    throw ArgumentError.value(
      baseQuantity,
      'baseQuantity',
      'must be a multiple of ${option.baseUnitsPerInputUnit} '
          'for fixed option "${option.label}"',
    );
  }

  final totalPaise = priceForBaseQuantity(
    baseQuantity: baseQuantity,
    pricePaise: option.pricePaise,
    pricedBaseQuantity: option.pricedBaseQuantity,
  );

  final exceedsStock = baseQuantity > stockBaseQuantity;

  return QuantityPreview(
    baseQuantity: baseQuantity,
    totalPaise: totalPaise,
    stockBaseQuantity: stockBaseQuantity,
    exceedsStock: exceedsStock,
  );
}

/// Format the price of a selling option for display.
///
/// Examples:
/// - Measured ₹60 per 1000 g → `₹60/kg`
/// - Measured ₹8 per 100 g → `₹8 per 100 g`
/// - Measured ₹50 per 1000 ml → `₹50/L`
/// - Fixed pack → `₹1,350 per sack`
String formatOptionPrice(
  SellingOption option,
  BaseUnit baseUnit, [
  AppLocalizations? l10n,
]) {
  final strings = l10n ?? AppLocalizationsEn();
  final priceStr = Money.fromPaise(option.pricePaise).format();
  // Remove trailing .00 for cleaner display
  final cleanPrice = priceStr.endsWith('.00')
      ? priceStr.substring(0, priceStr.length - 3)
      : priceStr;

  if (option.kind == SellingOptionKind.fixed) {
    return strings.billingPricePerPack(cleanPrice, option.label);
  }

  // Measured option: check for natural large-unit shorthand
  final shorthand = _naturalUnitShorthand(baseUnit, option.pricedBaseQuantity);
  if (shorthand != null) {
    return '$cleanPrice/$shorthand';
  }

  // Fallback: "₹8 per 100 g"
  final qtyLabel = formatBaseQuantity(baseUnit, option.pricedBaseQuantity);
  return strings.billingPricePerQuantity(cleanPrice, qtyLabel);
}

/// Quick-select base quantities for a given base unit.
///
/// Returns empty for piece-counted products (integer stepper is used instead).
List<int> quickBaseQuantities(BaseUnit baseUnit) => switch (baseUnit) {
  BaseUnit.gram => const [500, 1000, 2000],
  BaseUnit.millilitre => const [250, 500, 1000],
  BaseUnit.piece => const [],
};

/// Returns a short unit label if the priced quantity maps to exactly one
/// natural large unit (e.g., 1000 g → `kg`, 1000 ml → `L`).
String? _naturalUnitShorthand(BaseUnit baseUnit, int pricedBaseQuantity) {
  return switch ((baseUnit, pricedBaseQuantity)) {
    (BaseUnit.gram, 1000) => 'kg',
    (BaseUnit.millilitre, 1000) => 'L',
    _ => null,
  };
}
