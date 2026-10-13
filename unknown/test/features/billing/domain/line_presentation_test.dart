import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/line_presentation.dart';
import 'package:unknown/features/inventory/domain/product.dart';

BillLine line({
  String productName = 'Basmati Rice',
  String label = 'per kg',
  int baseUnitsPerInputUnit = 1000,
  int baseQuantity = 2500,
  int unitPricePaise = 6000,
  int pricedBaseQuantity = 1000,
  int lineTotalPaise = 15000,
  SellingOptionKind kind = SellingOptionKind.measured,
  BaseUnit baseUnit = BaseUnit.gram,
}) {
  return BillLine(
    id: 'l-1',
    billId: 'b-1',
    productId: 'p-1',
    productName: productName,
    sellingOptionId: 'o-1',
    sellingOptionLabel: label,
    baseUnitsPerInputUnit: baseUnitsPerInputUnit,
    baseQuantity: baseQuantity,
    unitPricePaise: unitPricePaise,
    pricedBaseQuantity: pricedBaseQuantity,
    lineTotalPaise: lineTotalPaise,
    createdAt: DateTime.utc(2026, 10, 12),
    sellingOptionKind: kind,
    productBaseUnit: baseUnit,
  );
}

void main() {
  group('presentLine', () {
    test('measured gram line shows exact weight at price per kg', () {
      final p = presentLine(line());

      expect(p.title, 'Basmati Rice');
      expect(p.quantityLabel, '2.5 kg');
      expect(p.detail, '2.5 kg at ₹60/kg');
      expect(p.usesStepper, isFalse);
    });

    test('measured millilitre line shows volume at price per litre', () {
      final p = presentLine(
        line(
          productName: 'Mustard Oil',
          label: 'per L',
          baseQuantity: 250,
          unitPricePaise: 5000,
          lineTotalPaise: 1250,
          baseUnit: BaseUnit.millilitre,
        ),
      );

      expect(p.quantityLabel, '250 ml');
      expect(p.detail, '250 ml at ₹50/L');
      expect(p.usesStepper, isFalse);
    });

    test('measured line with non-natural price basis spells the basis', () {
      final p = presentLine(
        line(
          baseQuantity: 300,
          unitPricePaise: 800,
          pricedBaseQuantity: 100,
          lineTotalPaise: 2400,
        ),
      );

      expect(p.detail, '300 g at ₹8 per 100 g');
    });

    test('one fixed sack names the pack and the stock it uses', () {
      final p = presentLine(
        line(
          label: 'sack',
          baseUnitsPerInputUnit: 25000,
          baseQuantity: 25000,
          unitPricePaise: 135000,
          pricedBaseQuantity: 25000,
          lineTotalPaise: 135000,
          kind: SellingOptionKind.fixed,
        ),
      );

      expect(p.quantityLabel, '1');
      expect(p.detail, '1 sack · uses 25 kg from stock');
      expect(p.usesStepper, isTrue);
    });

    test('two fixed sacks multiply the pack and the stock use', () {
      final p = presentLine(
        line(
          label: 'sack',
          baseUnitsPerInputUnit: 25000,
          baseQuantity: 50000,
          unitPricePaise: 135000,
          pricedBaseQuantity: 25000,
          lineTotalPaise: 270000,
          kind: SellingOptionKind.fixed,
        ),
      );

      expect(p.quantityLabel, '2');
      expect(p.detail, '2 × sack · uses 50 kg from stock');
    });

    test(
      'fixed pack whose label starts with its size keeps the × separator',
      () {
        final p = presentLine(
          line(
            label: '25 kg sack',
            baseUnitsPerInputUnit: 25000,
            baseQuantity: 25000,
            unitPricePaise: 135000,
            pricedBaseQuantity: 25000,
            lineTotalPaise: 135000,
            kind: SellingOptionKind.fixed,
          ),
        );

        expect(p.detail, '1 × 25 kg sack · uses 25 kg from stock');
      },
    );

    test('fixed single items show count times unit price', () {
      final p = presentLine(
        line(
          productName: 'Soap',
          label: '1 pc',
          baseUnitsPerInputUnit: 1,
          baseQuantity: 2,
          unitPricePaise: 1000,
          pricedBaseQuantity: 1,
          lineTotalPaise: 2000,
          kind: SellingOptionKind.fixed,
          baseUnit: BaseUnit.piece,
        ),
      );

      expect(p.quantityLabel, '2');
      expect(p.detail, '2 × ₹10');
      expect(p.usesStepper, isTrue);
    });

    test('output comes from the line snapshot, not a renamed live option', () {
      final before = presentLine(
        line(
          label: 'sack',
          kind: SellingOptionKind.fixed,
          baseUnitsPerInputUnit: 25000,
          baseQuantity: 25000,
          unitPricePaise: 135000,
          pricedBaseQuantity: 25000,
          lineTotalPaise: 135000,
        ),
      );
      final renamedLater = presentLine(
        line(
          label: 'sack',
          kind: SellingOptionKind.fixed,
          baseUnitsPerInputUnit: 25000,
          baseQuantity: 25000,
          unitPricePaise: 135000,
          pricedBaseQuantity: 25000,
          lineTotalPaise: 135000,
        ),
      );

      expect(renamedLater.detail, before.detail);
      expect(before.detail, startsWith('1 sack'));
    });
  });
}
