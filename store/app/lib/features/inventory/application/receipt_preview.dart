import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:maneeo/l10n/app_localizations.dart';

final class ReceiptPreview {
  const ReceiptPreview({
    required this.baseQuantity,
    required this.quantityText,
    required this.totalCostText,
    required this.costEstimateText,
  });

  final int baseQuantity;
  final String quantityText;
  final String? totalCostText;
  final String? costEstimateText;
}

ReceiptPreview previewPackReceipt({
  required Product product,
  required SellingOption option,
  required int packCount,
  required int? totalCostPaise,
  AppLocalizations? l10n,
}) {
  if (packCount <= 0) {
    throw const ValidationException('Pack count must be positive');
  }
  final baseQuantity = packCount * option.baseUnitsPerInputUnit;
  final quantityText = formatReceiptQuantity(
    baseQuantity,
    product.baseUnit,
    l10n: l10n,
  );
  final totalCostText = totalCostPaise != null
      ? '₹${formatPaiseToRupees(totalCostPaise)}'
      : null;
  final costEstimateText = _calculateCostEstimate(
    totalCostPaise: totalCostPaise,
    baseQuantity: baseQuantity,
    baseUnit: product.baseUnit,
    l10n: l10n,
  );

  return ReceiptPreview(
    baseQuantity: baseQuantity,
    quantityText: quantityText,
    totalCostText: totalCostText,
    costEstimateText: costEstimateText,
  );
}

ReceiptPreview previewCustomReceipt({
  required Product product,
  required String inputQuantity,
  required ReceiptInputUnit inputUnit,
  required int? totalCostPaise,
  AppLocalizations? l10n,
}) {
  final unitFactor = _validateAndGetUnitFactor(inputUnit, product.baseUnit);
  final baseQuantity = parseBaseQuantity(
    input: inputQuantity,
    baseUnitsPerInputUnit: unitFactor,
  );
  final quantityText = _formatCustomQuantityText(
    inputQuantity: inputQuantity.trim(),
    inputUnit: inputUnit,
    baseQuantity: baseQuantity,
    baseUnit: product.baseUnit,
    l10n: l10n,
  );
  final totalCostText = totalCostPaise != null
      ? '₹${formatPaiseToRupees(totalCostPaise)}'
      : null;
  final costEstimateText = _calculateCostEstimate(
    totalCostPaise: totalCostPaise,
    baseQuantity: baseQuantity,
    baseUnit: product.baseUnit,
    inputUnit: inputUnit,
    l10n: l10n,
  );

  return ReceiptPreview(
    baseQuantity: baseQuantity,
    quantityText: quantityText,
    totalCostText: totalCostText,
    costEstimateText: costEstimateText,
  );
}

int _validateAndGetUnitFactor(ReceiptInputUnit unit, BaseUnit baseUnit) {
  switch (baseUnit) {
    case BaseUnit.piece:
      if (unit == ReceiptInputUnit.piece) return 1;
      throw const ValidationException('Incompatible unit for piece product');
    case BaseUnit.gram:
      if (unit == ReceiptInputUnit.gram) return 1;
      if (unit == ReceiptInputUnit.kilogram) return 1000;
      throw const ValidationException('Incompatible unit for weight product');
    case BaseUnit.millilitre:
      if (unit == ReceiptInputUnit.millilitre) return 1;
      if (unit == ReceiptInputUnit.litre) return 1000;
      throw const ValidationException('Incompatible unit for volume product');
  }
}

/// A stock quantity with its unit, for example `1 item`, `2.5 kg` or
/// `3 litre`. Pass [l10n] on screens so item and litre follow the app language.
String formatReceiptQuantity(
  int baseQuantity,
  BaseUnit baseUnit, {
  AppLocalizations? l10n,
}) {
  // Stock can be below zero: format the size, then put the sign in front, so
  // -2300 g reads "-2.3 kg" and -1 piece reads "-1 item".
  if (baseQuantity < 0) {
    return '-${formatReceiptQuantity(-baseQuantity, baseUnit, l10n: l10n)}';
  }
  final litre = l10n?.inventoryUnitLitre ?? 'litre';
  switch (baseUnit) {
    case BaseUnit.piece:
      if (l10n != null) return l10n.inventoryItemCount(baseQuantity);
      return baseQuantity == 1 ? '1 item' : '$baseQuantity items';
    case BaseUnit.gram:
      if (baseQuantity >= 1000 && baseQuantity % 1000 == 0) {
        return '${baseQuantity ~/ 1000} kg';
      } else if (baseQuantity >= 1000) {
        return '${formatQuantity(baseQuantity: baseQuantity, baseUnitsPerInputUnit: 1000)} kg';
      }
      return '$baseQuantity g';
    case BaseUnit.millilitre:
      if (baseQuantity >= 1000 && baseQuantity % 1000 == 0) {
        return '${baseQuantity ~/ 1000} $litre';
      } else if (baseQuantity >= 1000) {
        return '${formatQuantity(baseQuantity: baseQuantity, baseUnitsPerInputUnit: 1000)} $litre';
      }
      return '$baseQuantity ml';
  }
}

String _formatCustomQuantityText({
  required String inputQuantity,
  required ReceiptInputUnit inputUnit,
  required int baseQuantity,
  required BaseUnit baseUnit,
  AppLocalizations? l10n,
}) {
  switch (inputUnit) {
    case ReceiptInputUnit.piece:
      final count = int.tryParse(inputQuantity) ?? baseQuantity;
      if (l10n != null) return l10n.inventoryItemCount(count);
      return count == 1 ? '1 item' : '$count items';
    case ReceiptInputUnit.kilogram:
      return '$inputQuantity kg';
    case ReceiptInputUnit.gram:
      return '$inputQuantity g';
    case ReceiptInputUnit.litre:
      return '$inputQuantity ${l10n?.inventoryUnitLitre ?? 'litre'}';
    case ReceiptInputUnit.millilitre:
      return '$inputQuantity ml';
  }
}

String? _calculateCostEstimate({
  required int? totalCostPaise,
  required int baseQuantity,
  required BaseUnit baseUnit,
  ReceiptInputUnit? inputUnit,
  AppLocalizations? l10n,
}) {
  if (totalCostPaise == null || baseQuantity <= 0) return null;

  switch (baseUnit) {
    case BaseUnit.piece:
      if (totalCostPaise % baseQuantity == 0) {
        final perUnitPaise = totalCostPaise ~/ baseQuantity;
        final price = '₹${formatPaiseToRupees(perUnitPaise)}';
        return l10n?.inventoryCostPerItem(price) ?? '$price/item';
      }
      return null;
    case BaseUnit.gram:
      final isKg =
          inputUnit == ReceiptInputUnit.kilogram ||
          (inputUnit == null && baseQuantity >= 1000);
      if (isKg) {
        if ((totalCostPaise * 1000) % baseQuantity == 0) {
          final perKgPaise = (totalCostPaise * 1000) ~/ baseQuantity;
          return '₹${formatPaiseToRupees(perKgPaise)}/kg';
        }
      } else {
        if (totalCostPaise % baseQuantity == 0) {
          final perGPaise = totalCostPaise ~/ baseQuantity;
          return '₹${formatPaiseToRupees(perGPaise)}/g';
        }
      }
      return null;
    case BaseUnit.millilitre:
      final isLitre =
          inputUnit == ReceiptInputUnit.litre ||
          (inputUnit == null && baseQuantity >= 1000);
      if (isLitre) {
        if ((totalCostPaise * 1000) % baseQuantity == 0) {
          final perLitrePaise = (totalCostPaise * 1000) ~/ baseQuantity;
          final price = '₹${formatPaiseToRupees(perLitrePaise)}';
          return l10n?.inventoryCostPerLitre(price) ?? '$price/litre';
        }
      } else {
        if (totalCostPaise % baseQuantity == 0) {
          final perMlPaise = totalCostPaise ~/ baseQuantity;
          return '₹${formatPaiseToRupees(perMlPaise)}/ml';
        }
      }
      return null;
  }
}
