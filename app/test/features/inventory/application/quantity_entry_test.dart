import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

void main() {
  group('QuantityEntry primitives', () {
    test('QuantityUnit properties and rules map correctly', () {
      expect(QuantityUnit.item.baseUnit, BaseUnit.piece);
      expect(QuantityUnit.item.baseUnitsPerInputUnit, 1);
      expect(QuantityUnit.item.receiptInputUnit, ReceiptInputUnit.piece);

      expect(QuantityUnit.gram.baseUnit, BaseUnit.gram);
      expect(QuantityUnit.gram.baseUnitsPerInputUnit, 1);
      expect(QuantityUnit.gram.receiptInputUnit, ReceiptInputUnit.gram);

      expect(QuantityUnit.kilogram.baseUnit, BaseUnit.gram);
      expect(QuantityUnit.kilogram.baseUnitsPerInputUnit, 1000);
      expect(QuantityUnit.kilogram.receiptInputUnit, ReceiptInputUnit.kilogram);

      expect(QuantityUnit.millilitre.baseUnit, BaseUnit.millilitre);
      expect(QuantityUnit.millilitre.baseUnitsPerInputUnit, 1);
      expect(
        QuantityUnit.millilitre.receiptInputUnit,
        ReceiptInputUnit.millilitre,
      );

      expect(QuantityUnit.litre.baseUnit, BaseUnit.millilitre);
      expect(QuantityUnit.litre.baseUnitsPerInputUnit, 1000);
      expect(QuantityUnit.litre.receiptInputUnit, ReceiptInputUnit.litre);
    });

    test('quantityEntryToBaseQuantity converts 2.5 kg to 2500 grams', () {
      const entry = QuantityEntry(amount: '2.5', unit: QuantityUnit.kilogram);
      final base = quantityEntryToBaseQuantity(
        entry,
        expectedBaseUnit: BaseUnit.gram,
      );
      expect(base, 2500);
    });

    test('quantityEntryToBaseQuantity rejects 0.0005 kg as unrepresentable in grams', () {
      const entry = QuantityEntry(
        amount: '0.0005',
        unit: QuantityUnit.kilogram,
      );
      expect(
        () =>
            quantityEntryToBaseQuantity(entry, expectedBaseUnit: BaseUnit.gram),
        throwsA(isA<ValidationException>()),
      );
    });

    test('quantityEntryToBaseQuantity rejects fractional items (1.5 item)', () {
      const entry = QuantityEntry(amount: '1.5', unit: QuantityUnit.item);
      expect(
        () => quantityEntryToBaseQuantity(
          entry,
          expectedBaseUnit: BaseUnit.piece,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test(
      'quantityEntryToBaseQuantity rejects cross-family unit (litre on gram)',
      () {
        const entry = QuantityEntry(amount: '1', unit: QuantityUnit.litre);
        expect(
          () => quantityEntryToBaseQuantity(
            entry,
            expectedBaseUnit: BaseUnit.gram,
          ),
          throwsA(isA<ValidationException>()),
        );
      },
    );

    test('quantityEntryToBaseQuantity returns null for empty amount when emptyIsNull is true', () {
      const entry = QuantityEntry(amount: '  ', unit: QuantityUnit.kilogram);
      final base = quantityEntryToBaseQuantity(
        entry,
        expectedBaseUnit: BaseUnit.gram,
        emptyIsNull: true,
      );
      expect(base, isNull);
    });

    test('quantityEntryToBaseQuantity throws ValidationException for empty amount when emptyIsNull is false', () {
      const entry = QuantityEntry(amount: '', unit: QuantityUnit.gram);
      expect(
        () => quantityEntryToBaseQuantity(
          entry,
          expectedBaseUnit: BaseUnit.gram,
          emptyIsNull: false,
        ),
        throwsA(isA<ValidationException>()),
      );
    });

    test(
      'quantityEntryToBaseQuantity rejects zero and negative quantities',
      () {
        const zeroEntry = QuantityEntry(amount: '0', unit: QuantityUnit.item);
        expect(
          () => quantityEntryToBaseQuantity(
            zeroEntry,
            expectedBaseUnit: BaseUnit.piece,
          ),
          throwsA(isA<ValidationException>()),
        );

        const negEntry = QuantityEntry(amount: '-5', unit: QuantityUnit.gram);
        expect(
          () => quantityEntryToBaseQuantity(
            negEntry,
            expectedBaseUnit: BaseUnit.gram,
          ),
          throwsA(isA<ValidationException>()),
        );
      },
    );

    test('formatBaseQuantity formats grams using quotient and remainder arithmetic', () {
      expect(formatBaseQuantity(BaseUnit.gram, 2500), '2.5 kg');
      expect(formatBaseQuantity(BaseUnit.gram, 2000), '2 kg');
      expect(formatBaseQuantity(BaseUnit.gram, 2050), '2.05 kg');
      expect(formatBaseQuantity(BaseUnit.gram, 500), '500 g');
      expect(formatBaseQuantity(BaseUnit.gram, 0), '0 g');
    });

    test('formatBaseQuantity formats millilitres using quotient and remainder arithmetic', () {
      expect(formatBaseQuantity(BaseUnit.millilitre, 500), '500 ml');
      expect(formatBaseQuantity(BaseUnit.millilitre, 1000), '1 L');
      expect(formatBaseQuantity(BaseUnit.millilitre, 2500), '2.5 L');
      expect(formatBaseQuantity(BaseUnit.millilitre, 750), '750 ml');
    });

    test(
      'formatBaseQuantity formats pieces as items without double conversion',
      () {
        expect(formatBaseQuantity(BaseUnit.piece, 1), '1 item');
        expect(formatBaseQuantity(BaseUnit.piece, 12), '12 items');
        expect(formatBaseQuantity(BaseUnit.piece, 0), '0 items');
      },
    );

    test(
      'formatBaseQuantity formats negative quantities with leading minus',
      () {
        expect(formatBaseQuantity(BaseUnit.gram, -2300), '-2.3 kg');
        expect(formatBaseQuantity(BaseUnit.gram, -2000), '-2 kg');
        expect(formatBaseQuantity(BaseUnit.gram, -2050), '-2.05 kg');
        expect(formatBaseQuantity(BaseUnit.gram, -500), '-500 g');
        expect(formatBaseQuantity(BaseUnit.millilitre, -1500), '-1.5 L');
        expect(formatBaseQuantity(BaseUnit.millilitre, -1200), '-1.2 L');
        expect(formatBaseQuantity(BaseUnit.millilitre, -500), '-500 ml');
        expect(formatBaseQuantity(BaseUnit.piece, -1), '-1 item');
        expect(formatBaseQuantity(BaseUnit.piece, -2), '-2 items');
      },
    );
  });
}
