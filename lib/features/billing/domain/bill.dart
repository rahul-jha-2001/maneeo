import 'package:unknown/features/inventory/domain/product.dart';

enum BillStatus { draft, completed, cancelled }

final class Bill {
  const Bill({
    required this.id,
    required this.number,
    required this.status,
    required this.lines,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.version = 1,
  });

  final String id;
  final int number;
  final BillStatus status;
  final List<BillLine> lines;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final int version;

  int get totalPaise =>
      lines.fold(0, (total, line) => total + line.lineTotalPaise);
}

final class BillLine {
  const BillLine({
    required this.id,
    required this.billId,
    required this.productId,
    required this.productName,
    required this.sellingOptionId,
    required this.sellingOptionLabel,
    required this.baseUnitsPerInputUnit,
    required this.baseQuantity,
    required this.unitPricePaise,
    required this.pricedBaseQuantity,
    required this.lineTotalPaise,
    required this.createdAt,
  });

  final String id;
  final String billId;
  final String productId;
  final String productName;
  final String sellingOptionId;
  final String sellingOptionLabel;
  final int baseUnitsPerInputUnit;
  final int baseQuantity;
  final int unitPricePaise;
  final int pricedBaseQuantity;
  final int lineTotalPaise;
  final DateTime createdAt;
}

final class AddBillLine {
  const AddBillLine({
    required this.billId,
    required this.product,
    required this.sellingOption,
    required this.baseQuantity,
  });

  final String billId;
  final Product product;
  final SellingOption sellingOption;
  final int baseQuantity;
}
