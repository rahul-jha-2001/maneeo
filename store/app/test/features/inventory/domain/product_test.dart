import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

void main() {
  group('SellingOptionKind', () {
    test('fromWire maps valid wire values and throws on unknown', () {
      expect(
        SellingOptionKind.fromWire('measured'),
        SellingOptionKind.measured,
      );
      expect(SellingOptionKind.fromWire('fixed'), SellingOptionKind.fixed);
      expect(
        () => SellingOptionKind.fromWire('other'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Product option collections and sorting', () {
    test(
      'activeSellingOptions sorts by sortOrder and excludes retired options',
      () {
        final opt1 = SellingOption(
          id: 'opt-1',
          productId: 'prod-1',
          label: '100 g',
          baseUnitsPerInputUnit: 100,
          pricePaise: 2000,
          pricedBaseQuantity: 100,
          sortOrder: 2,
          kind: SellingOptionKind.measured,
          isActive: true,
        );
        final opt2 = SellingOption(
          id: 'opt-2',
          productId: 'prod-1',
          label: '1 kg',
          baseUnitsPerInputUnit: 1000,
          pricePaise: 18000,
          pricedBaseQuantity: 1000,
          sortOrder: 1,
          kind: SellingOptionKind.measured,
          isActive: true,
        );
        final retired = SellingOption(
          id: 'opt-3',
          productId: 'prod-1',
          label: 'Old 500 g',
          baseUnitsPerInputUnit: 500,
          pricePaise: 9500,
          pricedBaseQuantity: 500,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
          isActive: false,
        );

        final product = Product(
          id: 'prod-1',
          name: 'Sugar',
          costPricePaise: 1000,
          defaultSellingPricePaise: 2000,
          baseUnit: BaseUnit.gram,
          stockBaseQuantity: 5000,
          sellingOptions: [opt1, opt2],
          retiredSellingOptions: [retired],
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        );

        expect(product.activeSellingOptions.map((o) => o.id), [
          'opt-2',
          'opt-1',
        ]);
        expect(product.allSellingOptions.map((o) => o.id), [
          'opt-2',
          'opt-1',
          'opt-3',
        ]);
      },
    );
  });

  group('Product.copyWith nullable clearing', () {
    test('clears costBasisBaseQuantity when null is explicitly passed', () {
      final product = Product(
        id: 'prod-1',
        name: 'Sugar',
        costPricePaise: 1000,
        costBasisBaseQuantity: 1000,
        defaultSellingPricePaise: 2000,
        baseUnit: BaseUnit.gram,
        stockBaseQuantity: 5000,
        sellingOptions: [],
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      expect(product.costBasisBaseQuantity, 1000);

      // Unprovided retains current value
      final untouched = product.copyWith(name: 'Brown Sugar');
      expect(untouched.costBasisBaseQuantity, 1000);

      // Explicit null clears it
      final cleared = product.copyWith(costBasisBaseQuantity: null);
      expect(cleared.costBasisBaseQuantity, isNull);
    });
  });

  group('Product.isLowStock', () {
    Product makeProduct({required int stock, int? threshold}) => Product(
      id: 'prod-1',
      name: 'Sugar',
      costPricePaise: 1000,
      defaultSellingPricePaise: 2000,
      baseUnit: BaseUnit.piece,
      stockBaseQuantity: stock,
      lowStockThresholdBaseQuantity: threshold,
      sellingOptions: const [],
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    test('returns true below zero even without a threshold', () {
      expect(makeProduct(stock: -1).isLowStock, isTrue);
      expect(makeProduct(stock: 0).isLowStock, isFalse);
    });

    test('checks threshold when non-negative and stays true below zero', () {
      expect(makeProduct(stock: -1, threshold: 5).isLowStock, isTrue);
      expect(makeProduct(stock: 5, threshold: 5).isLowStock, isTrue);
      expect(makeProduct(stock: 6, threshold: 5).isLowStock, isFalse);
    });
  });
}
