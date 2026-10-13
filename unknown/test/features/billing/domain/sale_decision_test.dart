import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/sale_decision.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  Product makeProduct({
    required BaseUnit baseUnit,
    required List<SellingOption> activeOptions,
    List<SellingOption> retiredOptions = const [],
  }) {
    return Product(
      id: 'prod-1',
      name: 'Test Product',
      costPricePaise: 100,
      defaultSellingPricePaise: 200,
      baseUnit: baseUnit,
      stockBaseQuantity: 1000,
      sellingOptions: activeOptions,
      retiredSellingOptions: retiredOptions,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
  }

  final optItem = const SellingOption(
    id: 'opt-item',
    productId: 'prod-1',
    label: 'piece',
    kind: SellingOptionKind.fixed,
    baseUnitsPerInputUnit: 1,
    pricePaise: 1000,
    pricedBaseQuantity: 1,
    sortOrder: 0,
    isActive: true,
  );

  final optPacket = const SellingOption(
    id: 'opt-packet',
    productId: 'prod-1',
    label: 'packet',
    kind: SellingOptionKind.fixed,
    baseUnitsPerInputUnit: 12,
    pricePaise: 10000,
    pricedBaseQuantity: 12,
    sortOrder: 1,
    isActive: true,
  );

  final optKg = const SellingOption(
    id: 'opt-kg',
    productId: 'prod-1',
    label: 'kg',
    kind: SellingOptionKind.measured,
    baseUnitsPerInputUnit: 1000,
    pricePaise: 5000,
    pricedBaseQuantity: 1000,
    sortOrder: 0,
    isActive: true,
  );

  final optSack = const SellingOption(
    id: 'opt-sack',
    productId: 'prod-1',
    label: 'sack',
    kind: SellingOptionKind.fixed,
    baseUnitsPerInputUnit: 25000,
    pricePaise: 100000,
    pricedBaseQuantity: 25000,
    sortOrder: 1,
    isActive: true,
  );

  final optRetiredSack = const SellingOption(
    id: 'opt-retired-sack',
    productId: 'prod-1',
    label: 'sack',
    kind: SellingOptionKind.fixed,
    baseUnitsPerInputUnit: 25000,
    pricePaise: 100000,
    pricedBaseQuantity: 25000,
    sortOrder: 1,
    isActive: false,
  );

  group('decideSale table tests', () {
    test('piece, fixed 1 without scanned option -> DirectAdd(option, 1)', () {
      final p = makeProduct(baseUnit: BaseUnit.piece, activeOptions: [optItem]);
      final decision = decideSale(p);
      expect(decision, equals(DirectAdd(optItem, 1)));
    });

    test('only a 25 kg sack -> DirectAdd(sack, 25000)', () {
      final p = makeProduct(baseUnit: BaseUnit.gram, activeOptions: [optSack]);
      expect(decideSale(p), equals(DirectAdd(optSack, 25000)));
    });

    test('only a pack of 10 cigarettes -> DirectAdd(pack, 10)', () {
      const pack10 = SellingOption(
        id: 'opt-pack10',
        productId: 'prod-1',
        label: 'Pack of 10',
        kind: SellingOptionKind.fixed,
        baseUnitsPerInputUnit: 10,
        pricePaise: 12000,
        pricedBaseQuantity: 10,
        sortOrder: 0,
        isActive: true,
      );
      final p = makeProduct(baseUnit: BaseUnit.piece, activeOptions: [pack10]);
      expect(decideSale(p), equals(DirectAdd(pack10, 10)));
    });

    test('one measured option still asks for the amount', () {
      final p = makeProduct(baseUnit: BaseUnit.gram, activeOptions: [optKg]);
      expect(decideSale(p), equals(NeedsSheet(optKg)));
    });

    test('a switched-off option does not count towards the decision', () {
      final p = makeProduct(
        baseUnit: BaseUnit.gram,
        activeOptions: [optSack],
        retiredOptions: [optKg.copyWith(isActive: false)],
      );
      expect(decideSale(p), equals(DirectAdd(optSack, 25000)));
    });

    test(
      'piece, item + packet 12 without scanned option -> NeedsSheet(item)',
      () {
        final p = makeProduct(
          baseUnit: BaseUnit.piece,
          activeOptions: [optItem, optPacket],
        );
        final decision = decideSale(p);
        expect(decision, equals(NeedsSheet(optItem)));
      },
    );

    test(
      'piece, item + packet 12 with packet scanned -> DirectAdd(packet, 12)',
      () {
        final p = makeProduct(
          baseUnit: BaseUnit.piece,
          activeOptions: [optItem, optPacket],
        );
        final decision = decideSale(p, scannedOptionId: 'opt-packet');
        expect(decision, equals(DirectAdd(optPacket, 12)));
      },
    );

    test(
      'gram, measured only without scanned option -> NeedsSheet(measured)',
      () {
        final p = makeProduct(baseUnit: BaseUnit.gram, activeOptions: [optKg]);
        final decision = decideSale(p);
        expect(decision, equals(NeedsSheet(optKg)));
      },
    );

    test(
      'gram, measured + sack with sack scanned -> DirectAdd(sack, 25000)',
      () {
        final p = makeProduct(
          baseUnit: BaseUnit.gram,
          activeOptions: [optKg, optSack],
        );
        final decision = decideSale(p, scannedOptionId: 'opt-sack');
        expect(decision, equals(DirectAdd(optSack, 25000)));
      },
    );

    test(
      'gram, measured + sack with measured ID scanned -> InvalidScannedOption',
      () {
        final p = makeProduct(
          baseUnit: BaseUnit.gram,
          activeOptions: [optKg, optSack],
        );
        final decision = decideSale(p, scannedOptionId: 'opt-kg');
        expect(decision, equals(const InvalidScannedOption('opt-kg')));
      },
    );

    test('gram, measured + retired sack with retired ID scanned -> InvalidScannedOption', () {
      final p = makeProduct(
        baseUnit: BaseUnit.gram,
        activeOptions: [optKg],
        retiredOptions: [optRetiredSack],
      );
      final decision = decideSale(p, scannedOptionId: 'opt-retired-sack');
      expect(decision, equals(const InvalidScannedOption('opt-retired-sack')));
    });

    test('any active options with unknown ID -> InvalidScannedOption', () {
      final p = makeProduct(baseUnit: BaseUnit.piece, activeOptions: [optItem]);
      final decision = decideSale(p, scannedOptionId: 'opt-unknown');
      expect(decision, equals(const InvalidScannedOption('opt-unknown')));
    });

    test('all options retired without scanned option -> NoActiveOption', () {
      final p = makeProduct(
        baseUnit: BaseUnit.piece,
        activeOptions: [],
        retiredOptions: [optItem.copyWith(isActive: false)],
      );
      final decision = decideSale(p);
      expect(decision, equals(const NoActiveOption()));
    });
  });
}
