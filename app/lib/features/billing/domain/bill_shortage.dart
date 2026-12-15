import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/billing/domain/bill.dart';

/// A product on a draft bill whose summed line quantities exceed the phone's
/// locally cached stock.
final class BillLineShortage {
  const BillLineShortage({
    required this.productId,
    required this.productName,
    required this.baseUnit,
    required this.requiredBaseQuantity,
    required this.availableBaseQuantity,
  });

  final String productId;
  final String productName;
  final BaseUnit baseUnit;
  final int requiredBaseQuantity;
  final int availableBaseQuantity;

  StockShortage toStockShortage() => StockShortage(
    productId: productId,
    availableBaseQuantity: availableBaseQuantity,
    requiredBaseQuantity: requiredBaseQuantity,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillLineShortage &&
          runtimeType == other.runtimeType &&
          productId == other.productId &&
          productName == other.productName &&
          baseUnit == other.baseUnit &&
          requiredBaseQuantity == other.requiredBaseQuantity &&
          availableBaseQuantity == other.availableBaseQuantity;

  @override
  int get hashCode => Object.hash(
    productId,
    productName,
    baseUnit,
    requiredBaseQuantity,
    availableBaseQuantity,
  );
}

/// Returns every product in [lines] whose summed [BillLine.baseQuantity]
/// exceeds its cached stock in [stockByProductId].
///
/// Products absent from [stockByProductId] are ignored.
List<BillLineShortage> findBillShortages(
  List<BillLine> lines,
  Map<String, int> stockByProductId,
) {
  if (lines.isEmpty || stockByProductId.isEmpty) return const [];

  final requiredByProduct = <String, int>{};
  final firstLineByProduct = <String, BillLine>{};
  for (final line in lines) {
    if (!stockByProductId.containsKey(line.productId)) continue;
    firstLineByProduct.putIfAbsent(line.productId, () => line);
    requiredByProduct[line.productId] =
        (requiredByProduct[line.productId] ?? 0) + line.baseQuantity;
  }

  final shortages = <BillLineShortage>[];
  for (final entry in requiredByProduct.entries) {
    final available = stockByProductId[entry.key]!;
    if (entry.value > available) {
      final line = firstLineByProduct[entry.key]!;
      shortages.add(
        BillLineShortage(
          productId: entry.key,
          productName: line.productName,
          baseUnit: line.productBaseUnit,
          requiredBaseQuantity: entry.value,
          availableBaseQuantity: available,
        ),
      );
    }
  }
  return shortages;
}
