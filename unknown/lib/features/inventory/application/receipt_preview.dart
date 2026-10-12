import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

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
}) {
  if (packCount <= 0) {
    throw const ValidationException('Pack count must be positive');
  }
  final baseQuantity = packCount * option.baseUnitsPerInputUnit;
  final quantityText = _formatBaseQuantityForProduct(
    baseQuantity,
    product.baseUnit,
  );
  final totalCostText = totalCostPaise != null
      ? '₹${formatPaiseToRupees(totalCostPaise)}'
      : null;
  final costEstimateText = _calculateCostEstimate(
    totalCostPaise: totalCostPaise,
    baseQuantity: baseQuantity,
    baseUnit: product.baseUnit,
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
  );
  final totalCostText = totalCostPaise != null
      ? '₹${formatPaiseToRupees(totalCostPaise)}'
      : null;
  final costEstimateText = _calculateCostEstimate(
    totalCostPaise: totalCostPaise,
    baseQuantity: baseQuantity,
    baseUnit: product.baseUnit,
    inputUnit: inputUnit,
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

String _formatBaseQuantityForProduct(int baseQuantity, BaseUnit baseUnit) {
  switch (baseUnit) {
    case BaseUnit.piece:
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
        return '${baseQuantity ~/ 1000} litre';
      } else if (baseQuantity >= 1000) {
        return '${formatQuantity(baseQuantity: baseQuantity, baseUnitsPerInputUnit: 1000)} litre';
      }
      return '$baseQuantity ml';
  }
}

String _formatCustomQuantityText({
  required String inputQuantity,
  required ReceiptInputUnit inputUnit,
  required int baseQuantity,
  required BaseUnit baseUnit,
}) {
  switch (inputUnit) {
    case ReceiptInputUnit.piece:
      final count = int.tryParse(inputQuantity) ?? baseQuantity;
      return count == 1 ? '1 item' : '$count items';
    case ReceiptInputUnit.kilogram:
      return '$inputQuantity kg';
    case ReceiptInputUnit.gram:
      return '$inputQuantity g';
    case ReceiptInputUnit.litre:
      return '$inputQuantity litre';
    case ReceiptInputUnit.millilitre:
      return '$inputQuantity ml';
  }
}

String? _calculateCostEstimate({
  required int? totalCostPaise,
  required int baseQuantity,
  required BaseUnit baseUnit,
  ReceiptInputUnit? inputUnit,
}) {
  if (totalCostPaise == null || baseQuantity <= 0) return null;

  switch (baseUnit) {
    case BaseUnit.piece:
      if (totalCostPaise % baseQuantity == 0) {
        final perUnitPaise = totalCostPaise ~/ baseQuantity;
        return '₹${formatPaiseToRupees(perUnitPaise)}/item';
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
          return '₹${formatPaiseToRupees(perLitrePaise)}/litre';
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
