import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/billing/domain/quantity_preview.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

void main() {
  // --- Test fixtures ---

  SellingOption measured({
    int pricePaise = 6000,
    int pricedBaseQuantity = 1000,
    int baseUnitsPerInputUnit = 1,
    String label = 'Loose',
  }) => SellingOption(
    id: 'opt-m',
    productId: 'prod-1',
    label: label,
    baseUnitsPerInputUnit: baseUnitsPerInputUnit,
    pricePaise: pricePaise,
    pricedBaseQuantity: pricedBaseQuantity,
    sortOrder: 0,
    kind: SellingOptionKind.measured,
    isActive: true,
  );

  SellingOption fixedSack({
    int pricePaise = 135000,
    int pricedBaseQuantity = 25000,
    int baseUnitsPerInputUnit = 25000,
    String label = 'Sack (25 kg)',
  }) => SellingOption(
    id: 'opt-sack',
    productId: 'prod-1',
    label: label,
    baseUnitsPerInputUnit: baseUnitsPerInputUnit,
    pricePaise: pricePaise,
    pricedBaseQuantity: pricedBaseQuantity,
    sortOrder: 1,
    kind: SellingOptionKind.fixed,
    isActive: true,
  );

  SellingOption fixedSingleItem() => SellingOption(
    id: 'opt-item',
    productId: 'prod-2',
    label: 'Each',
    baseUnitsPerInputUnit: 1,
    pricePaise: 1000,
    pricedBaseQuantity: 1,
    sortOrder: 0,
    kind: SellingOptionKind.fixed,
    isActive: true,
  );

  group('previewLine', () {
    test('2500 g at ₹60/kg → 15000 paise', () {
      final preview = previewLine(
        option: measured(),
        baseQuantity: 2500,
        stockBaseQuantity: 50000,
      );
      expect(preview.baseQuantity, 2500);
      expect(preview.totalPaise, 15000);
      expect(preview.stockBaseQuantity, 50000);
      expect(preview.exceedsStock, false);
      expect(preview.projectedBaseQuantity, 47500);
    });

    test('2355 g at ₹60/kg → 14130 paise (half-up)', () {
      final preview = previewLine(
        option: measured(),
        baseQuantity: 2355,
        stockBaseQuantity: 50000,
      );
      expect(preview.totalPaise, 14130);
    });

    test('500 g at ₹9.99/kg → 500 paise (half-up rounding)', () {
      final preview = previewLine(
        option: measured(pricePaise: 999, pricedBaseQuantity: 1000),
        baseQuantity: 500,
        stockBaseQuantity: 50000,
      );
      // 500 * 999 / 1000 = 499.5, half-up → 500
      expect(preview.totalPaise, 500);
    });

    test('legacy conversion: 2500 g at ₹30/500g → 15000 paise', () {
      // Legacy: pricePaise=3000, pricedBaseQuantity=500
      // baseUnitsPerInputUnit=1000 (legacy kg conversion)
      final preview = previewLine(
        option: measured(
          pricePaise: 3000,
          pricedBaseQuantity: 500,
          baseUnitsPerInputUnit: 1000,
        ),
        baseQuantity: 2500,
        stockBaseQuantity: 50000,
      );
      expect(preview.totalPaise, 15000);
    });

    test('two 25 kg sacks → 270000 paise', () {
      final preview = previewLine(
        option: fixedSack(),
        baseQuantity: 50000, // 2 sacks × 25000 g
        stockBaseQuantity: 100000,
      );
      expect(preview.totalPaise, 270000);
      expect(preview.exceedsStock, false);
      expect(preview.projectedBaseQuantity, 50000);
    });

    test('over-stock projection returns negative remaining stock', () {
      final preview = previewLine(
        option: measured(),
        baseQuantity: 60000,
        stockBaseQuantity: 50000,
      );
      expect(preview.exceedsStock, true);
      expect(preview.projectedBaseQuantity, -10000);
    });

    test('projection subtracts from negative stock without flooring', () {
      final preview = previewLine(
        option: measured(),
        baseQuantity: 500,
        stockBaseQuantity: -1000,
      );
      expect(preview.exceedsStock, true);
      expect(preview.projectedBaseQuantity, -1500);
    });

    test('invalid fixed multiple throws ArgumentError', () {
      expect(
        () => previewLine(
          option: fixedSack(),
          baseQuantity: 30000, // not a multiple of 25000
          stockBaseQuantity: 100000,
        ),
        throwsArgumentError,
      );
    });

    test('non-positive baseQuantity throws ArgumentError', () {
      expect(
        () => previewLine(
          option: measured(),
          baseQuantity: 0,
          stockBaseQuantity: 50000,
        ),
        throwsArgumentError,
      );

      expect(
        () => previewLine(
          option: measured(),
          baseQuantity: -1,
          stockBaseQuantity: 50000,
        ),
        throwsArgumentError,
      );
    });

    test('inactive option throws ArgumentError', () {
      final inactive = measured().copyWith(isActive: false);
      expect(
        () => previewLine(
          option: inactive,
          baseQuantity: 1000,
          stockBaseQuantity: 50000,
        ),
        throwsArgumentError,
      );
    });
  });

  group('QuantityPreview', () {
    test(
      'projectedBaseQuantity returns stock minus quantity when in stock',
      () {
        const preview = QuantityPreview(
          baseQuantity: 1000,
          totalPaise: 6000,
          stockBaseQuantity: 5000,
          exceedsStock: false,
        );
        expect(preview.projectedBaseQuantity, 4000);
      },
    );

    test('projectedBaseQuantity returns negative when exceeds stock', () {
      const preview = QuantityPreview(
        baseQuantity: 6000,
        totalPaise: 36000,
        stockBaseQuantity: 5000,
        exceedsStock: true,
      );
      expect(preview.projectedBaseQuantity, -1000);
    });
  });

  group('formatOptionPrice', () {
    test('measured ₹60 per 1000g → ₹60/kg', () {
      final result = formatOptionPrice(measured(), BaseUnit.gram);
      expect(result, '₹60/kg');
    });

    test('measured ₹8 per 100g → ₹8 per 100 g', () {
      final result = formatOptionPrice(
        measured(pricePaise: 800, pricedBaseQuantity: 100),
        BaseUnit.gram,
      );
      expect(result, '₹8 per 100 g');
    });

    test('measured ₹50 per 1000ml → ₹50/L', () {
      final result = formatOptionPrice(
        measured(pricePaise: 5000, pricedBaseQuantity: 1000),
        BaseUnit.millilitre,
      );
      expect(result, '₹50/L');
    });

    test('measured ₹10 per 250ml → ₹10 per 250 ml', () {
      final result = formatOptionPrice(
        measured(pricePaise: 1000, pricedBaseQuantity: 250),
        BaseUnit.millilitre,
      );
      expect(result, '₹10 per 250 ml');
    });

    test('fixed pack → ₹1,350 per sack', () {
      final result = formatOptionPrice(fixedSack(label: 'sack'), BaseUnit.gram);
      expect(result, '₹1,350 per sack');
    });

    test('fixed single item ₹10 → ₹10 per Each', () {
      final result = formatOptionPrice(fixedSingleItem(), BaseUnit.piece);
      expect(result, '₹10 per Each');
    });

    test('measured ₹0 per 1000g → ₹0/kg', () {
      final result = formatOptionPrice(measured(pricePaise: 0), BaseUnit.gram);
      expect(result, '₹0/kg');
    });
  });

  group('quickBaseQuantities', () {
    test('gram → [500, 1000, 2000]', () {
      expect(quickBaseQuantities(BaseUnit.gram), [500, 1000, 2000]);
    });

    test('millilitre → [250, 500, 1000]', () {
      expect(quickBaseQuantities(BaseUnit.millilitre), [250, 500, 1000]);
    });

    test('piece → []', () {
      expect(quickBaseQuantities(BaseUnit.piece), isEmpty);
    });
  });
}
