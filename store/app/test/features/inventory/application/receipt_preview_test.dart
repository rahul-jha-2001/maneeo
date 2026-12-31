import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/application/receipt_preview.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

void main() {
  group('ReceiptPreview', () {
    final now = DateTime.utc(2026, 10, 1);

    final riceProduct = Product(
      id: 'prod-rice',
      name: 'Basmati Rice',
      baseUnit: BaseUnit.gram,
      costPricePaise: 4000,
      costBasisBaseQuantity: 1000,
      defaultSellingPricePaise: 6000,
      stockBaseQuantity: 0,
      sellingOptions: [
        SellingOption(
          id: 'opt-sack-25kg',
          productId: 'prod-rice',
          label: '25 kg sack',
          baseUnitsPerInputUnit: 25000,
          pricePaise: 150000,
          pricedBaseQuantity: 25000,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
          isActive: true,
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );

    final itemProduct = Product(
      id: 'prod-soap',
      name: 'Bath Soap',
      baseUnit: BaseUnit.piece,
      costPricePaise: 800,
      costBasisBaseQuantity: 1,
      defaultSellingPricePaise: 1000,
      stockBaseQuantity: 0,
      sellingOptions: [
        SellingOption(
          id: 'opt-piece',
          productId: 'prod-soap',
          label: 'piece',
          baseUnitsPerInputUnit: 1,
          pricePaise: 1000,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
          isActive: true,
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );

    test('two 25 kg sacks -> 50 kg with exact ₹42/kg', () {
      final preview = previewPackReceipt(
        product: riceProduct,
        option: riceProduct.sellingOptions.first,
        packCount: 2,
        totalCostPaise: 210000, // ₹2100
      );

      expect(preview.baseQuantity, 50000);
      expect(preview.quantityText, '50 kg');
      expect(preview.totalCostText, '₹2100');
      expect(preview.costEstimateText, '₹42/kg');
    });

    test('custom 7.5 kg -> 7.5 kg and exact baseQuantity 7500', () {
      final preview = previewCustomReceipt(
        product: riceProduct,
        inputQuantity: '7.5',
        inputUnit: ReceiptInputUnit.kilogram,
        totalCostPaise: 31500, // ₹315 -> 315 / 7.5 = ₹42/kg
      );

      expect(preview.baseQuantity, 7500);
      expect(preview.quantityText, '7.5 kg');
      expect(preview.totalCostText, '₹315');
      expect(preview.costEstimateText, '₹42/kg');
    });

    test('120 items preview for piece product', () {
      final preview = previewPackReceipt(
        product: itemProduct,
        option: itemProduct.sellingOptions.first,
        packCount: 120,
        totalCostPaise: 96000, // ₹960 -> 960 / 120 = ₹8/item
      );

      expect(preview.baseQuantity, 120);
      expect(preview.quantityText, '120 items');
      expect(preview.totalCostText, '₹960');
      expect(preview.costEstimateText, '₹8/item');
    });

    test('nondivisible cost omits per-unit estimate while preserving total cost text', () {
      final preview = previewCustomReceipt(
        product: riceProduct,
        inputQuantity: '3',
        inputUnit: ReceiptInputUnit.kilogram,
        totalCostPaise: 10000, // ₹100 for 3 kg (33.333... paise per gram)
      );

      expect(preview.baseQuantity, 3000);
      expect(preview.quantityText, '3 kg');
      expect(preview.totalCostText, '₹100');
      expect(preview.costEstimateText, isNull);
    });

    test('null total cost gives null cost text and null estimate', () {
      final preview = previewPackReceipt(
        product: riceProduct,
        option: riceProduct.sellingOptions.first,
        packCount: 1,
        totalCostPaise: null,
      );

      expect(preview.baseQuantity, 25000);
      expect(preview.quantityText, '25 kg');
      expect(preview.totalCostText, isNull);
      expect(preview.costEstimateText, isNull);
    });

    test('incompatible unit is rejected with ValidationException', () {
      expect(
        () => previewCustomReceipt(
          product: riceProduct, // weight (gram)
          inputQuantity: '5',
          inputUnit: ReceiptInputUnit.litre, // volume
          totalCostPaise: null,
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(
        () => previewCustomReceipt(
          product: itemProduct, // item
          inputQuantity: '5',
          inputUnit: ReceiptInputUnit.kilogram, // weight
          totalCostPaise: null,
        ),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('formatReceiptQuantity below zero', () {
    test('keeps the unit size and puts the sign in front', () {
      expect(formatReceiptQuantity(-2300, BaseUnit.gram), '-2.3 kg');
      expect(formatReceiptQuantity(-3000, BaseUnit.gram), '-3 kg');
      expect(formatReceiptQuantity(-250, BaseUnit.gram), '-250 g');
      expect(formatReceiptQuantity(-1500, BaseUnit.millilitre), '-1.5 litre');
    });

    test('one piece below zero is singular', () {
      expect(formatReceiptQuantity(-1, BaseUnit.piece), '-1 item');
      expect(formatReceiptQuantity(-4, BaseUnit.piece), '-4 items');
    });
  });
}
