import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';

void main() {
  group('parseBaseQuantity', () {
    test('converts whole kilograms to grams', () {
      expect(parseBaseQuantity(input: '5', baseUnitsPerInputUnit: 1000), 5000);
    });

    test('converts decimal kilograms without binary floating point', () {
      expect(parseBaseQuantity(input: '0.5', baseUnitsPerInputUnit: 1000), 500);
    });

    test('converts one packet to its piece count', () {
      expect(parseBaseQuantity(input: '1', baseUnitsPerInputUnit: 20), 20);
    });

    for (final invalid in ['', ' ', '0', '-1', 'one']) {
      test('rejects invalid quantity "$invalid"', () {
        expect(
          () => parseBaseQuantity(input: invalid, baseUnitsPerInputUnit: 1000),
          throwsArgumentError,
        );
      });
    }

    test('rejects decimal precision smaller than the base unit', () {
      expect(
        () => parseBaseQuantity(input: '0.0001', baseUnitsPerInputUnit: 1000),
        throwsArgumentError,
      );
    });

    test('rejects a non-positive conversion factor', () {
      expect(
        () => parseBaseQuantity(input: '1', baseUnitsPerInputUnit: 0),
        throwsArgumentError,
      );
    });
  });

  group('formatQuantity', () {
    test('formats whole numbers without decimal points', () {
      expect(formatQuantity(baseQuantity: 2, baseUnitsPerInputUnit: 1), '2');
      expect(
        formatQuantity(baseQuantity: 2000, baseUnitsPerInputUnit: 1000),
        '2',
      );
    });

    test('formats fractional values stripping trailing zeroes', () {
      expect(
        formatQuantity(baseQuantity: 500, baseUnitsPerInputUnit: 1000),
        '0.5',
      );
      expect(
        formatQuantity(baseQuantity: 250, baseUnitsPerInputUnit: 1000),
        '0.25',
      );
      expect(
        formatQuantity(baseQuantity: 1500, baseUnitsPerInputUnit: 1000),
        '1.5',
      );
    });
  });

  group('priceForBaseQuantity', () {
    test('calculates a proportional loose-sale price', () {
      expect(
        priceForBaseQuantity(
          baseQuantity: 500,
          pricePaise: 5300,
          pricedBaseQuantity: 1000,
        ),
        2650,
      );
    });

    test('rounds a half paise upward', () {
      expect(
        priceForBaseQuantity(
          baseQuantity: 1,
          pricePaise: 1,
          pricedBaseQuantity: 2,
        ),
        1,
      );
    });

    test('rejects non-positive quantities and pricing units', () {
      expect(
        () => priceForBaseQuantity(
          baseQuantity: 0,
          pricePaise: 100,
          pricedBaseQuantity: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => priceForBaseQuantity(
          baseQuantity: 1,
          pricePaise: 100,
          pricedBaseQuantity: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('SaleUnit', () {
    test('retains an exact pricing and conversion definition', () {
      final kilogram = SaleUnit(
        label: 'kg',
        baseUnit: BaseUnit.gram,
        baseUnitsPerInputUnit: 1000,
        pricePaise: 5300,
        pricedBaseQuantity: 1000,
      );

      expect(kilogram.label, 'kg');
      expect(kilogram.baseUnit, BaseUnit.gram);
      expect(kilogram.baseUnitsPerInputUnit, 1000);
      expect(kilogram.pricePaise, 5300);
      expect(kilogram.pricedBaseQuantity, 1000);
    });

    test('rejects a blank label or invalid numeric fields', () {
      expect(
        () => SaleUnit(
          label: ' ',
          baseUnit: BaseUnit.piece,
          baseUnitsPerInputUnit: 1,
          pricePaise: 100,
          pricedBaseQuantity: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => SaleUnit(
          label: 'piece',
          baseUnit: BaseUnit.piece,
          baseUnitsPerInputUnit: -1,
          pricePaise: 100,
          pricedBaseQuantity: 1,
        ),
        throwsArgumentError,
      );
    });
  });
}
