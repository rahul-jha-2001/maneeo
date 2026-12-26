import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

void main() {
  late AppDatabase database;
  late DriftProductRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftProductRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('creates and reloads a product with its selling options', () async {
    final created = await repository.createProduct(
      riceDraft(barcode: '8901234567890', openingStock: 25000),
    );

    final loaded = await repository.getById(created.id);

    expect(loaded, isNotNull);
    expect(loaded!.name, 'Rice');
    expect(loaded.barcode, '8901234567890');
    expect(loaded.baseUnit, BaseUnit.gram);
    expect(loaded.stockBaseQuantity, 25000);
    expect(loaded.sellingOptions, hasLength(2));
    expect(loaded.sellingOptions[0].label, 'kg');
    expect(loaded.sellingOptions[0].baseUnitsPerInputUnit, 1000);
    expect(loaded.sellingOptions[1].label, 'sack');
  });

  group('changeBarcode', () {
    test(
      'replaces a product barcode and the old one stops resolving',
      () async {
        final created = await repository.createProduct(
          riceDraft(barcode: 'old-code', openingStock: 0),
        );

        final changed = await repository.changeBarcode(
          created,
          code: 'new-code',
          idempotencyKey: 'k1',
        );

        expect(changed.barcode, 'new-code');
        expect(
          await repository.resolveBarcode('old-code'),
          isA<UnknownBarcodeResolution>(),
        );
        expect(
          await repository.resolveBarcode('new-code'),
          isA<StoreAssignmentResolution>(),
        );
      },
    );

    test('can clear it', () async {
      final created = await repository.createProduct(
        riceDraft(barcode: 'old-code', openingStock: 0),
      );

      final changed = await repository.changeBarcode(
        created,
        code: null,
        idempotencyKey: 'k1',
      );

      expect(changed.barcode, isNull);
    });

    test('refuses a code another product owns and changes nothing', () async {
      final first = await repository.createProduct(
        riceDraft(barcode: 'code-a', openingStock: 0),
      );
      await repository.createProduct(
        riceDraft(barcode: 'code-b', openingStock: 0),
      );

      await expectLater(
        repository.changeBarcode(first, code: 'code-b', idempotencyKey: 'k'),
        throwsA(isA<ValidationException>()),
      );
      expect((await repository.getById(first.id))!.barcode, 'code-a');
    });
  });

  group('lifecycle', () {
    test('deactivating hides the product from the default list only', () async {
      final kept = await repository.createProduct(
        riceDraft(barcode: 'kept-1', openingStock: 1000),
      );
      final dropped = await repository.createProduct(
        riceDraft(barcode: 'dropped-1', openingStock: 2000),
      );

      final off = await repository.deactivateProduct(
        dropped,
        idempotencyKey: 'k-off',
      );

      expect(off.isActive, isFalse);
      expect(off.deactivatedAt, isNotNull);
      expect(off.stockBaseQuantity, 2000);
      expect(off.barcode, 'dropped-1');
      expect(off.sellingOptions, hasLength(2));
      final active = await repository.listProducts();
      final inactive = await repository.listProducts(
        status: ProductListStatus.inactive,
      );
      final all = await repository.listProducts(status: ProductListStatus.all);
      expect(active.map((p) => p.id), [kept.id]);
      expect(inactive.map((p) => p.id), [dropped.id]);
      expect(all.map((p) => p.id).toSet(), {kept.id, dropped.id});
      expect((await repository.getById(dropped.id))!.isActive, isFalse);
    });

    test('negative status lists only active products below zero ascending by stock', () async {
      final zero = await repository.createProduct(
        pieceDraft(name: 'Zero', barcode: 'z-1', openingStock: 0),
      );
      final positive = await repository.createProduct(
        pieceDraft(name: 'Positive', barcode: 'p-1', openingStock: 5),
      );
      final mild = await repository.createProduct(
        pieceDraft(name: 'Mild', barcode: 'm-1', openingStock: 0),
      );
      final deep = await repository.createProduct(
        pieceDraft(name: 'Deep', barcode: 'd-1', openingStock: 0),
      );
      final inactiveNeg = await repository.createProduct(
        pieceDraft(name: 'Inactive Neg', barcode: 'in-1', openingStock: 0),
      );
      await repository.deactivateProduct(
        inactiveNeg,
        idempotencyKey: 'k-inact-neg',
      );

      for (final entry in [
        (mild.id, -2),
        (deep.id, -7),
        (inactiveNeg.id, -9),
      ]) {
        await (database.update(database.products)
              ..where((t) => t.id.equals(entry.$1)))
            .write(ProductsCompanion(stockBaseQuantity: Value(entry.$2)));
      }

      final negative = await repository.listProducts(
        status: ProductListStatus.negative,
      );

      expect(negative.map((p) => p.id), [deep.id, mild.id]);
      expect(negative.map((p) => p.id), isNot(contains(zero.id)));
      expect(negative.map((p) => p.id), isNot(contains(positive.id)));
      expect(negative.map((p) => p.id), isNot(contains(inactiveNeg.id)));
    });

    test('restoring returns the same product active', () async {
      final created = await repository.createProduct(
        riceDraft(barcode: 'r-1', openingStock: 500),
      );
      final off = await repository.deactivateProduct(
        created,
        idempotencyKey: 'k-off',
      );

      final on = await repository.restoreProduct(off, idempotencyKey: 'k-on');

      expect(on.id, created.id);
      expect(on.isActive, isTrue);
      expect(on.deactivatedAt, isNull);
      expect(on.stockBaseQuantity, 500);
      expect((await repository.listProducts()).map((p) => p.id), [created.id]);
    });

    test('resolving reports an inactive product, never unknown', () async {
      final created = await repository.createProduct(
        riceDraft(barcode: 'res-1', openingStock: 0),
      );
      await repository.deactivateProduct(created, idempotencyKey: 'k-off');

      final resolution = await repository.resolveBarcode('res-1');

      expect(resolution, isA<InactiveProductResolution>());
      expect((resolution as InactiveProductResolution).product.id, created.id);
    });

    test('resolving a pack code reports whether the pack is sold', () async {
      final created = await repository.createProduct(
        ProductDraft(
          name: 'Choco Pie',
          barcode: 'pie-1',
          costPricePaise: 1000,
          defaultSellingPricePaise: 1500,
          baseUnit: BaseUnit.piece,
          sellingOptions: const [
            SellingOptionDraft(
              label: 'Single',
              baseUnitsPerInputUnit: 1,
              pricePaise: 1500,
              pricedBaseQuantity: 1,
              kind: SellingOptionKind.fixed,
            ),
            SellingOptionDraft(
              label: 'Box of 12',
              baseUnitsPerInputUnit: 12,
              pricePaise: 16000,
              pricedBaseQuantity: 12,
              kind: SellingOptionKind.fixed,
              barcode: 'box-1',
            ),
          ],
        ),
      );
      final box = created.sellingOptions.firstWhere(
        (o) => o.label == 'Box of 12',
      );
      final single = created.sellingOptions.firstWhere(
        (o) => o.label == 'Single',
      );

      final active = await repository.resolveBarcode('box-1');
      expect(active, isA<StoreAssignmentResolution>());
      expect((active as StoreAssignmentResolution).sellingOptionId, box.id);

      await repository.updateProduct(
        created.copyWith(
          sellingOptions: [single],
          retiredSellingOptions: [box.copyWith(isActive: false)],
        ),
      );

      final inactive = await repository.resolveBarcode('box-1');
      expect(inactive, isA<InactiveOptionResolution>());
      expect((inactive as InactiveOptionResolution).sellingOptionId, box.id);
      expect(inactive.product.isActive, isTrue);
    });

    test('an inactive product keeps its barcode reserved', () async {
      final created = await repository.createProduct(
        riceDraft(barcode: 'reserved-1', openingStock: 0),
      );
      await repository.deactivateProduct(created, idempotencyKey: 'k-off');

      await expectLater(
        repository.createProduct(riceDraft(barcode: 'reserved-1')),
        throwsA(isA<ValidationException>()),
      );
    });

    test('an inactive product cannot receive stock', () async {
      final created = await repository.createProduct(
        riceDraft(barcode: 'ns-1', openingStock: 0),
      );
      final off = await repository.deactivateProduct(
        created,
        idempotencyKey: 'k-off',
      );

      await expectLater(
        repository.adjustStock(
          StockAdjustment(
            productId: off.id,
            deltaBaseQuantity: 1000,
            type: StockTransactionType.addition,
          ),
        ),
        throwsA(isA<ProductInactiveException>()),
      );
    });
  });

  test('creates a searchable product without a barcode', () async {
    final created = await repository.createProduct(
      riceDraft(barcode: null, openingStock: 1000),
    );

    expect(created.barcode, isNull);
    expect(await repository.findByBarcode(''), isNull);
    expect(await repository.getById(created.id), isNotNull);
  });

  test('searches product names case-insensitively', () async {
    await repository.createProduct(riceDraft(barcode: '111'));
    await repository.createProduct(
      pieceDraft(name: 'Bath Soap', barcode: '222'),
    );

    final matches = await repository.watchProducts(query: 'RICE').first;

    expect(matches.map((product) => product.name), ['Rice']);
  });

  test('finds a product by a trimmed barcode', () async {
    final created = await repository.createProduct(
      pieceDraft(name: 'Soap', barcode: '  12345  '),
    );

    final found = await repository.findByBarcode(' 12345 ');

    expect(found?.id, created.id);
    expect(found?.barcode, '12345');
  });

  test('rejects duplicate non-empty barcodes with a typed error', () async {
    await repository.createProduct(pieceDraft(name: 'Soap', barcode: '123'));

    expect(
      () => repository.createProduct(
        pieceDraft(name: 'Other soap', barcode: '123'),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('rejects blank names and negative prices with typed errors', () async {
    expect(
      () => repository.createProduct(pieceDraft(name: '   ')),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => repository.createProduct(
        pieceDraft(name: 'Soap', defaultSellingPricePaise: -1),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => repository.createProduct(
        pieceDraft(
          name: 'Soap',
          options: const [
            SellingOptionDraft(
              label: 'piece',
              baseUnitsPerInputUnit: 1,
              pricePaise: -1,
              pricedBaseQuantity: 1,
              kind: SellingOptionKind.fixed,
            ),
          ],
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('records opening stock, additions, and signed corrections', () async {
    final product = await repository.createProduct(
      pieceDraft(name: 'Soap', openingStock: 10),
    );

    final afterAddition = await repository.adjustStock(
      StockAdjustment(
        productId: product.id,
        deltaBaseQuantity: 5,
        type: StockTransactionType.addition,
        reason: 'New carton',
      ),
    );
    final afterCorrection = await repository.adjustStock(
      StockAdjustment(
        productId: product.id,
        deltaBaseQuantity: -3,
        type: StockTransactionType.correction,
        reason: 'Damaged pieces',
      ),
    );
    final transactions = await repository.listStockTransactions(product.id);

    expect(afterAddition.stockBaseQuantity, 15);
    expect(afterCorrection.stockBaseQuantity, 12);
    expect(transactions.map((entry) => entry.type), [
      StockTransactionType.opening,
      StockTransactionType.addition,
      StockTransactionType.correction,
    ]);
    expect(transactions.map((entry) => entry.deltaBaseQuantity), [10, 5, -3]);
  });

  test('rejects stock changes below zero and leaves stock unchanged', () async {
    final product = await repository.createProduct(
      pieceDraft(name: 'Soap', openingStock: 2),
    );

    expect(
      () => repository.adjustStock(
        StockAdjustment(
          productId: product.id,
          deltaBaseQuantity: -3,
          type: StockTransactionType.correction,
          reason: 'Count correction',
        ),
      ),
      throwsA(isA<InsufficientStockException>()),
    );

    expect((await repository.getById(product.id))!.stockBaseQuantity, 2);
    expect(await repository.listStockTransactions(product.id), hasLength(1));
  });

  test(
    'allows receipt onto negative stock while refusing removal past zero',
    () async {
      final product = await repository.createProduct(
        pieceDraft(name: 'Soap', openingStock: 0),
      );
      await (database.update(database.products)
            ..where((t) => t.id.equals(product.id)))
          .write(const ProductsCompanion(stockBaseQuantity: Value(-3)));

      final partial = await repository.adjustStock(
        StockAdjustment(
          productId: product.id,
          deltaBaseQuantity: 2,
          type: StockTransactionType.addition,
          reason: 'Partial delivery',
        ),
      );
      expect(partial.stockBaseQuantity, -1);

      await expectLater(
        repository.adjustStock(
          StockAdjustment(
            productId: product.id,
            deltaBaseQuantity: -1,
            type: StockTransactionType.correction,
            reason: 'Shrinkage',
          ),
        ),
        throwsA(isA<InsufficientStockException>()),
      );
      expect((await repository.getById(product.id))!.stockBaseQuantity, -1);

      final replenished = await repository.adjustStock(
        StockAdjustment(
          productId: product.id,
          deltaBaseQuantity: 5,
          type: StockTransactionType.addition,
          reason: 'Restock',
        ),
      );
      expect(replenished.stockBaseQuantity, 4);
    },
  );

  test('blocks permanent deletion when stock is below zero', () async {
    final product = await repository.createProduct(
      pieceDraft(name: 'Negative Soap', openingStock: 0),
    );
    await (database.update(database.products)
          ..where((t) => t.id.equals(product.id)))
        .write(const ProductsCompanion(stockBaseQuantity: Value(-1)));

    await expectLater(
      repository.permanentlyDeleteUnusedProduct(
        product,
        idempotencyKey: 'del-neg',
      ),
      throwsA(
        isA<ProductNotDeletableException>().having(
          (e) => e.reasons,
          'reasons',
          contains('nonzero_stock'),
        ),
      ),
    );
    expect(await repository.getById(product.id), isNotNull);
  });

  test('updates product details and replaces selling options', () async {
    final product = await repository.createProduct(
      riceDraft(openingStock: 5000),
    );
    final updated = await repository.updateProduct(
      product.copyWith(
        name: 'Premium Rice',
        sellingOptions: [
          SellingOption(
            id: product.sellingOptions.first.id,
            productId: product.id,
            label: '500 g',
            baseUnitsPerInputUnit: 500,
            pricePaise: 3000,
            pricedBaseQuantity: 500,
            sortOrder: 0,
            kind: SellingOptionKind.measured,
            isActive: true,
          ),
        ],
      ),
    );

    expect(updated.name, 'Premium Rice');
    expect(updated.stockBaseQuantity, 5000);
    expect(updated.sellingOptions, hasLength(1));
    expect(updated.sellingOptions.single.label, '500 g');
  });

  test('data remains available through a reconstructed repository', () async {
    final created = await repository.createProduct(
      pieceDraft(name: 'Matches', barcode: '555', openingStock: 20),
    );

    final reconstructed = DriftProductRepository(database);
    final loaded = await reconstructed.getById(created.id);

    expect(loaded?.name, 'Matches');
    expect(loaded?.stockBaseQuantity, 20);
    expect(await reconstructed.listStockTransactions(created.id), hasLength(1));
  });

  test('round-trips cost basis, active measured and retired fixed options with barcodes', () async {
    final created = await repository.createProduct(
      ProductDraft(
        barcode: '8900000000000',
        name: 'Whole Grains',
        costPricePaise: 1000,
        costBasisBaseQuantity: 1000,
        defaultSellingPricePaise: 2000,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 5000,
        sellingOptions: const [
          SellingOptionDraft(
            label: '100g Loose',
            baseUnitsPerInputUnit: 100,
            pricePaise: 200,
            pricedBaseQuantity: 100,
            kind: SellingOptionKind.measured,
            barcode: '8901111111111',
          ),
        ],
      ),
    );

    expect(created.costBasisBaseQuantity, 1000);
    expect(created.sellingOptions.single.barcode, '8901111111111');
    expect(created.sellingOptions.single.kind, SellingOptionKind.measured);

    // Update product with an active option and a retired option
    final activeOption = created.sellingOptions.single;
    const retiredOption = SellingOption(
      id: 'retired-opt-1',
      productId: '',
      label: 'Old 500g Pack',
      baseUnitsPerInputUnit: 500,
      pricePaise: 900,
      pricedBaseQuantity: 500,
      sortOrder: 1,
      kind: SellingOptionKind.fixed,
      isActive: false,
      barcode: '8902222222222',
    );

    await repository.updateProduct(
      created.copyWith(
        costBasisBaseQuantity: 2000,
        sellingOptions: [activeOption],
        retiredSellingOptions: [retiredOption.copyWith(productId: created.id)],
      ),
    );

    final loaded = await repository.getById(created.id);
    expect(loaded, isNotNull);
    expect(loaded!.costBasisBaseQuantity, 2000);
    expect(loaded.activeSellingOptions.length, 1);
    expect(loaded.activeSellingOptions.first.kind, SellingOptionKind.measured);
    expect(loaded.activeSellingOptions.first.isActive, isTrue);
    expect(loaded.activeSellingOptions.first.barcode, '8901111111111');

    expect(loaded.retiredSellingOptions.length, 1);
    expect(loaded.retiredSellingOptions.first.id, 'retired-opt-1');
    expect(loaded.retiredSellingOptions.first.kind, SellingOptionKind.fixed);
    expect(loaded.retiredSellingOptions.first.isActive, isFalse);
    expect(loaded.retiredSellingOptions.first.barcode, '8902222222222');

    expect(loaded.allSellingOptions.length, 2);
  });
}

ProductDraft riceDraft({String? barcode, int openingStock = 0}) {
  return ProductDraft(
    barcode: barcode,
    name: 'Rice',
    category: 'Grains',
    costPricePaise: 100000,
    defaultSellingPricePaise: 125000,
    baseUnit: BaseUnit.gram,
    openingStockBaseQuantity: openingStock,
    lowStockThresholdBaseQuantity: 5000,
    sellingOptions: const [
      SellingOptionDraft(
        label: 'kg',
        baseUnitsPerInputUnit: 1000,
        pricePaise: 5000,
        pricedBaseQuantity: 1000,
        kind: SellingOptionKind.measured,
      ),
      SellingOptionDraft(
        label: 'sack',
        baseUnitsPerInputUnit: 25000,
        pricePaise: 125000,
        pricedBaseQuantity: 25000,
        kind: SellingOptionKind.fixed,
      ),
    ],
  );
}

ProductDraft pieceDraft({
  required String name,
  String? barcode,
  int openingStock = 0,
  int defaultSellingPricePaise = 1000,
  List<SellingOptionDraft> options = const [
    SellingOptionDraft(
      label: 'piece',
      baseUnitsPerInputUnit: 1,
      pricePaise: 1000,
      pricedBaseQuantity: 1,
      kind: SellingOptionKind.fixed,
    ),
  ],
}) {
  return ProductDraft(
    barcode: barcode,
    name: name,
    costPricePaise: 800,
    defaultSellingPricePaise: defaultSellingPricePaise,
    baseUnit: BaseUnit.piece,
    openingStockBaseQuantity: openingStock,
    sellingOptions: options,
  );
}
