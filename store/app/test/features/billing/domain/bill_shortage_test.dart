import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/bill_shortage.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

BillLine _line(
  String id, {
  required String productId,
  required String productName,
  required int baseQuantity,
  BaseUnit baseUnit = BaseUnit.piece,
}) {
  return BillLine(
    id: id,
    billId: 'bill-1',
    productId: productId,
    productName: productName,
    sellingOptionId: 'opt-$id',
    sellingOptionLabel: baseUnit == BaseUnit.gram ? 'kg' : 'item',
    baseUnitsPerInputUnit: baseUnit == BaseUnit.gram ? 1000 : 1,
    baseQuantity: baseQuantity,
    unitPricePaise: 1000,
    pricedBaseQuantity: baseUnit == BaseUnit.gram ? 1000 : 1,
    lineTotalPaise: 1000,
    createdAt: DateTime.utc(2026, 12, 7),
    sellingOptionKind: baseUnit == BaseUnit.gram
        ? SellingOptionKind.measured
        : SellingOptionKind.fixed,
    productBaseUnit: baseUnit,
  );
}

void main() {
  group('findBillShortages', () {
    test('sums quantities per product before comparing with stock', () {
      final lines = [
        _line(
          'l-1',
          productId: 'rice',
          productName: 'Rice',
          baseQuantity: 25000,
          baseUnit: BaseUnit.gram,
        ),
        _line(
          'l-2',
          productId: 'rice',
          productName: 'Rice',
          baseQuantity: 5000,
          baseUnit: BaseUnit.gram,
        ),
        _line('l-3', productId: 'soap', productName: 'Soap', baseQuantity: 2),
        _line('l-4', productId: 'soap', productName: 'Soap', baseQuantity: 3),
      ];

      final shortages = findBillShortages(lines, {'rice': 25000, 'soap': 5});

      expect(shortages, [
        const BillLineShortage(
          productId: 'rice',
          productName: 'Rice',
          baseUnit: BaseUnit.gram,
          requiredBaseQuantity: 30000,
          availableBaseQuantity: 25000,
        ),
      ]);
    });

    test('returns every short product, not only the first', () {
      final lines = [
        _line(
          'l-1',
          productId: 'sanitizer',
          productName: 'Apollo Hand Sanitizer',
          baseQuantity: 4,
        ),
        _line(
          'l-2',
          productId: 'sugar',
          productName: 'Sugar',
          baseQuantity: 2000,
          baseUnit: BaseUnit.gram,
        ),
        _line(
          'l-3',
          productId: 'oil',
          productName: 'Cooking Oil',
          baseQuantity: 1500,
          baseUnit: BaseUnit.millilitre,
        ),
      ];

      final shortages = findBillShortages(lines, {
        'sanitizer': 0,
        'sugar': 5000,
        'oil': -500,
      });

      expect(shortages, [
        const BillLineShortage(
          productId: 'sanitizer',
          productName: 'Apollo Hand Sanitizer',
          baseUnit: BaseUnit.piece,
          requiredBaseQuantity: 4,
          availableBaseQuantity: 0,
        ),
        const BillLineShortage(
          productId: 'oil',
          productName: 'Cooking Oil',
          baseUnit: BaseUnit.millilitre,
          requiredBaseQuantity: 1500,
          availableBaseQuantity: -500,
        ),
      ]);
    });

    test('ignores products absent from the stock map', () {
      final lines = [
        _line(
          'l-1',
          productId: 'unknown',
          productName: 'Unrecognized Item',
          baseQuantity: 10,
        ),
        _line(
          'l-2',
          productId: 'known-ok',
          productName: 'Biscuit',
          baseQuantity: 2,
        ),
      ];

      final shortages = findBillShortages(lines, {'known-ok': 2});

      expect(shortages, isEmpty);
    });
  });
}
