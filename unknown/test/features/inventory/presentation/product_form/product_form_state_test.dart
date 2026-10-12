import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

void main() {
  group('ProductFormState', () {
    test(
      'blank state defaults to piece/item and has no packs or opening stock',
      () {
        final state = ProductFormState.blank(initialBarcode: '8901234567890');

        expect(state.name, '');
        expect(state.barcode, '8901234567890');
        expect(state.category, '');
        expect(state.selectedImagePath, isNull);
        expect(state.catalogEntryId, isNull);
        expect(state.baseUnit, BaseUnit.piece);
        expect(state.saleMode, DefaultSaleMode.item);
        expect(state.defaultOptionId, isNull);
        expect(state.priceBasis.amount, '1');
        expect(state.priceBasis.unit, QuantityUnit.item);
        expect(state.defaultPack, isNull);
        expect(state.sellingPrice, '');
        expect(state.costPrice, '');
        expect(state.costBasisBaseQuantity, isNull);
        expect(state.lowStockAlert, isNull);
        expect(state.activePacks, isEmpty);
        expect(state.retiredPacks, isEmpty);
        expect(state.needsCostBasisConfirmation, isFalse);
      },
    );

    test(
      'blank with suggestion prefills identity and editable stock-basis hint',
      () {
        const suggestion = CatalogSuggestion(
          catalogEntryId: 'cat-entry-1',
          code: '8901111222233',
          suggestedName: 'Basmati Rice 5kg',
          brand: 'Heritage',
          suggestedCategory: 'Grains',
          netContentValue: 5000,
          netContentUnit: BaseUnit.gram,
          source: 'open_food_repo',
          confidence: CatalogConfidence.high,
        );

        final state = ProductFormState.blank(suggestion: suggestion);

        expect(state.name, 'Basmati Rice 5kg');
        expect(state.barcode, '8901111222233');
        expect(state.category, 'Grains');
        expect(state.catalogEntryId, 'cat-entry-1');
        expect(state.baseUnit, BaseUnit.gram);
        expect(state.saleMode, DefaultSaleMode.looseQuantity);
        expect(state.priceBasis.unit, QuantityUnit.kilogram);
        expect(state.priceBasis.amount, '1');
        expect(state.sellingPrice, '');
        expect(state.costPrice, '');
        expect(state.activePacks, isEmpty);
        expect(state.retiredPacks, isEmpty);
      },
    );

    test(
      'reconstructs measured default and active packs from existing product',
      () {
        final product = Product(
          id: 'prod-1',
          name: 'Loose Wheat Flour',
          barcode: '8903333444455',
          category: 'Flour',
          costPricePaise: 4200,
          costBasisBaseQuantity: 1000,
          defaultSellingPricePaise: 6000,
          baseUnit: BaseUnit.gram,
          stockBaseQuantity: 15000,
          lowStockThresholdBaseQuantity: 2000,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 2),
          sellingOptions: [
            const SellingOption(
              id: 'opt-loose',
              productId: 'prod-1',
              label: 'Loose 1 kg',
              baseUnitsPerInputUnit: 1,
              pricePaise: 6000,
              pricedBaseQuantity: 1000,
              sortOrder: 0,
              kind: SellingOptionKind.measured,
              isActive: true,
            ),
            const SellingOption(
              id: 'opt-pack-10',
              productId: 'prod-1',
              label: '10 kg Bag',
              baseUnitsPerInputUnit: 10000,
              pricePaise: 55000,
              pricedBaseQuantity: 10000,
              sortOrder: 1,
              kind: SellingOptionKind.fixed,
              isActive: true,
              barcode: '8903333444456',
            ),
          ],
          retiredSellingOptions: [
            const SellingOption(
              id: 'opt-pack-5-retired',
              productId: 'prod-1',
              label: '5 kg Bag (Retired)',
              baseUnitsPerInputUnit: 5000,
              pricePaise: 29000,
              pricedBaseQuantity: 5000,
              sortOrder: 2,
              kind: SellingOptionKind.fixed,
              isActive: false,
            ),
          ],
        );

        final state = ProductFormState.fromProduct(product);

        expect(state.name, 'Loose Wheat Flour');
        expect(state.barcode, '8903333444455');
        expect(state.category, 'Flour');
        expect(state.baseUnit, BaseUnit.gram);
        expect(state.saleMode, DefaultSaleMode.looseQuantity);
        expect(state.defaultOptionId, 'opt-loose');
        expect(state.priceBasis.amount, '1');
        expect(state.priceBasis.unit, QuantityUnit.kilogram);
        expect(state.sellingPrice, '60');
        expect(state.costPrice, '42');
        expect(state.costBasisBaseQuantity, 1000);
        expect(state.needsCostBasisConfirmation, isFalse);

        expect(state.lowStockAlert?.amount, '2');
        expect(state.lowStockAlert?.unit, QuantityUnit.kilogram);

        expect(state.activePacks, hasLength(1));
        expect(state.activePacks[0].id, 'opt-pack-10');
        expect(state.activePacks[0].name, '10 kg Bag');
        expect(state.activePacks[0].contains.amount, '10');
        expect(state.activePacks[0].contains.unit, QuantityUnit.kilogram);
        expect(state.activePacks[0].price, '550');
        expect(state.activePacks[0].barcode, '8903333444456');
        expect(state.activePacks[0].isActive, isTrue);

        expect(state.retiredPacks, hasLength(1));
        expect(state.retiredPacks[0].id, 'opt-pack-5-retired');
        expect(state.retiredPacks[0].name, '5 kg Bag (Retired)');
        expect(state.retiredPacks[0].contains.amount, '5');
        expect(state.retiredPacks[0].contains.unit, QuantityUnit.kilogram);
        expect(state.retiredPacks[0].price, '290');
        expect(state.retiredPacks[0].isActive, isFalse);
      },
    );

    test('reconstructs fixed pack only default option correctly', () {
      final product = Product(
        id: 'prod-oil',
        name: 'Mustard Oil Tin',
        costPricePaise: 18000,
        costBasisBaseQuantity: 1000,
        defaultSellingPricePaise: 21000,
        baseUnit: BaseUnit.millilitre,
        stockBaseQuantity: 50000,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 2),
        sellingOptions: [
          const SellingOption(
            id: 'opt-tin-1l',
            productId: 'prod-oil',
            label: '1 Litre Tin',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 21000,
            pricedBaseQuantity: 1000,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
          const SellingOption(
            id: 'opt-tin-5l',
            productId: 'prod-oil',
            label: '5 Litre Can',
            baseUnitsPerInputUnit: 5000,
            pricePaise: 99000,
            pricedBaseQuantity: 5000,
            sortOrder: 1,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
      );

      final state = ProductFormState.fromProduct(product);

      expect(state.baseUnit, BaseUnit.millilitre);
      expect(state.saleMode, DefaultSaleMode.fixedPackOnly);
      expect(state.defaultPack?.id, 'opt-tin-1l');
      expect(state.defaultPack?.name, '1 Litre Tin');
      expect(state.defaultPack?.contains.amount, '1');
      expect(state.defaultPack?.contains.unit, QuantityUnit.litre);
      expect(state.defaultPack?.price, '210');

      expect(state.activePacks, hasLength(1));
      expect(state.activePacks[0].id, 'opt-tin-5l');
    });

    test('legacy nonzero cost with null basis is marked unconfirmed rather than inferred', () {
      final legacyProduct = Product(
        id: 'prod-legacy',
        name: 'Legacy Biscuit',
        costPricePaise: 1500,
        costBasisBaseQuantity: null, // Legacy: no cost basis recorded!
        defaultSellingPricePaise: 2000,
        baseUnit: BaseUnit.piece,
        stockBaseQuantity: 10,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 2),
        sellingOptions: [
          const SellingOption(
            id: 'opt-1',
            productId: 'prod-legacy',
            label: '1 pc',
            baseUnitsPerInputUnit: 1,
            pricePaise: 2000,
            pricedBaseQuantity: 1,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
      );

      final state = ProductFormState.fromProduct(legacyProduct);

      expect(state.costPrice, '15');
      expect(state.costBasisBaseQuantity, isNull);
      expect(state.needsCostBasisConfirmation, isTrue);
    });
  });
}
