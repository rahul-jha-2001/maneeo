import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/receive_stock_page.dart';
import 'package:unknown/features/inventory/presentation/stock_correction_sheet.dart';

import 'inventory_page_test.dart';

import 'package:unknown/l10n/app_localizations_en.dart';

void main() {
  final now = DateTime.utc(2026, 10, 1);

  final riceProduct = Product(
    id: 'prod-rice',
    name: 'Basmati Rice',
    baseUnit: BaseUnit.gram,
    costPricePaise: 4000,
    costBasisBaseQuantity: 1000,
    defaultSellingPricePaise: 6000,
    stockBaseQuantity: 5000, // 5 kg current stock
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
      SellingOption(
        id: 'opt-bag-10kg',
        productId: 'prod-rice',
        label: '10 kg bag',
        baseUnitsPerInputUnit: 10000,
        pricePaise: 65000,
        pricedBaseQuantity: 10000,
        sortOrder: 1,
        kind: SellingOptionKind.fixed,
        isActive: true,
      ),
      SellingOption(
        id: 'opt-loose-kg',
        productId: 'prod-rice',
        label: 'kg',
        baseUnitsPerInputUnit: 1000,
        pricePaise: 6000,
        pricedBaseQuantity: 1000,
        sortOrder: 2,
        kind: SellingOptionKind.measured, // Measured option - should be excluded from pack receipts
        isActive: true,
      ),
      SellingOption(
        id: 'opt-old-5kg',
        productId: 'prod-rice',
        label: 'Old 5 kg pouch',
        baseUnitsPerInputUnit: 5000,
        pricePaise: 30000,
        pricedBaseQuantity: 5000,
        sortOrder: 3,
        kind: SellingOptionKind.fixed,
        isActive: false, // Inactive option - should be excluded
      ),
    ],
    createdAt: now,
    updatedAt: now,
  );

  final pieceProductNoPacks = Product(
    id: 'prod-soap',
    name: 'Handmade Soap',
    baseUnit: BaseUnit.piece,
    costPricePaise: 3000,
    costBasisBaseQuantity: 1,
    defaultSellingPricePaise: 4500,
    stockBaseQuantity: 12,
    sellingOptions: [
      SellingOption(
        id: 'opt-single',
        productId: 'prod-soap',
        label: 'piece',
        baseUnitsPerInputUnit: 1,
        pricePaise: 4500,
        pricedBaseQuantity: 1,
        sortOrder: 0,
        kind: SellingOptionKind.measured,
        isActive: true,
      ),
    ],
    createdAt: now,
    updatedAt: now,
  );

  Widget createTestWidget({
    required Product product,
    String? preselectedSellingOptionId,
    FakeProductRepository? repository,
  }) {
    final repo = repository ?? FakeProductRepository([product]);
    return ProviderScope(
      overrides: [productRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: ReceiveStockPage(
          product: product,
          preselectedSellingOptionId: preselectedSellingOptionId,
        ),
      ),
    );
  }

  Future<void> enterRequiredPricing(
    WidgetTester tester, {
    String totalCost = '100',
    String sellingPrice = '1500',
  }) async {
    await tester.enterText(find.byKey(receiveStockTotalCostKey), totalCost);
    await tester.enterText(
      find.byKey(receiveStockSellingPriceKey),
      sellingPrice,
    );
    await tester.pumpAndSettle();
  }

  group('ReceiveStockPage widget selection & preview', () {
    testWidgets('displays product name and formatted current stock', (
      tester,
    ) async {
      await tester.pumpWidget(createTestWidget(product: riceProduct));
      await tester.pumpAndSettle();

      expect(find.text('Receive stock'), findsOneWidget);
      expect(find.text('Basmati Rice'), findsOneWidget);
      expect(find.textContaining('Current stock: 5 kg'), findsOneWidget);
      expect(find.text('Selling price for 25 kg sack (25 kg)'), findsOneWidget);
    });

    testWidgets(
      'default selection selects first active fixed pack (25 kg sack)',
      (tester) async {
        await tester.pumpWidget(createTestWidget(product: riceProduct));
        await tester.pumpAndSettle();

        expect(find.text('25 kg sack'), findsOneWidget);
        expect(find.text('10 kg bag'), findsOneWidget);
        // Measured option excluded
        expect(find.text('kg'), findsNothing);
        // Inactive option excluded
        expect(find.text('Old 5 kg pouch'), findsNothing);

        // Button says Receive 25 kg for stepper = 1
        expect(
          find.widgetWithText(FilledButton, 'Receive 25 kg'),
          findsOneWidget,
        );
      },
    );

    testWidgets('explicit valid preselection selects that pack', (
      tester,
    ) async {
      await tester.pumpWidget(
        createTestWidget(
          product: riceProduct,
          preselectedSellingOptionId: 'opt-bag-10kg',
        ),
      );
      await tester.pumpAndSettle();

      // Button says Receive 10 kg
      expect(
        find.widgetWithText(FilledButton, 'Receive 10 kg'),
        findsOneWidget,
      );
    });

    testWidgets('stepper increments and decrements with min 1', (tester) async {
      await tester.pumpWidget(createTestWidget(product: riceProduct));
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Receive 25 kg'),
        findsOneWidget,
      );

      // Tap + button
      await tester.tap(find.byKey(receiveStockPackIncKey));
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Receive 50 kg'),
        findsOneWidget,
      );

      // Tap - button
      await tester.tap(find.byKey(receiveStockPackDecKey));
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Receive 25 kg'),
        findsOneWidget,
      );

      // Tap - button again -> stays 1
      await tester.tap(find.byKey(receiveStockPackDecKey));
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
    });

    testWidgets(
      'switching to custom amount presents exact input and unit selector',
      (tester) async {
        await tester.pumpWidget(createTestWidget(product: riceProduct));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(receiveStockCustomCardKey));
        await tester.pumpAndSettle();

        expect(find.byKey(receiveStockQuantityKey), findsOneWidget);
        expect(find.byKey(receiveStockUnitKey), findsOneWidget);

        await tester.enterText(find.byKey(receiveStockQuantityKey), '7.5');
        await tester.pumpAndSettle();

        expect(
          find.widgetWithText(FilledButton, 'Receive 7.5 kg'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'entering total purchase cost updates preview with cost estimate',
      (tester) async {
        await tester.pumpWidget(createTestWidget(product: riceProduct));
        await tester.pumpAndSettle();

        // 2 sacks of 25 kg = 50 kg
        await tester.tap(find.byKey(receiveStockPackIncKey));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(receiveStockTotalCostKey), '2100');
        await tester.pumpAndSettle();

        expect(find.text('Selling price: ₹1,500.00 for 25 kg'), findsOneWidget);

        expect(find.textContaining('Total cost: ₹2100'), findsOneWidget);
        expect(find.textContaining('₹42/kg'), findsOneWidget);
      },
    );

    testWidgets(
      'product with no active fixed packs defaults directly to Custom amount',
      (tester) async {
        await tester.pumpWidget(createTestWidget(product: pieceProductNoPacks));
        await tester.pumpAndSettle();

        // No pack selector cards
        expect(find.byKey(receiveStockPackIncKey), findsNothing);
        expect(find.byKey(receiveStockQuantityKey), findsOneWidget);
      },
    );
  });

  group('ReceiveStockPage mutations & idempotency', () {
    testWidgets('requires receipt cost and selling price before submission', (
      tester,
    ) async {
      var called = false;
      final repo = FakeProductRepository([riceProduct]);
      repo.onReceiveStock =
          ({
            required String productId,
            required StockReceipt receipt,
            required String idempotencyKey,
          }) async {
            called = true;
            return riceProduct;
          };

      await tester.pumpWidget(
        createTestWidget(product: riceProduct, repository: repo),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(receiveStockSellingPriceKey), '');
      await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
      await tester.tap(find.byKey(receiveStockSubmitKey));
      await tester.pumpAndSettle();

      expect(called, isFalse);
      expect(find.text('Total purchase cost is required'), findsOneWidget);
      expect(find.text('Selling price is required'), findsOneWidget);
    });

    testWidgets(
      'submitting two sacks sends PackStockReceipt without client delta',
      (tester) async {
        Product? receivedProduct;
        PackStockReceipt? sentReceipt;
        String? sentIdempKey;

        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              sentReceipt = receipt as PackStockReceipt;
              sentIdempKey = idempotencyKey;
              receivedProduct = riceProduct.copyWith(stockBaseQuantity: 55000);
              return receivedProduct!;
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();

        // 2 sacks
        await tester.tap(find.byKey(receiveStockPackIncKey));
        await tester.enterText(find.byKey(receiveStockTotalCostKey), '2100');
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(sentReceipt, isNotNull);
        expect(sentReceipt!.sellingOptionId, 'opt-sack-25kg');
        expect(sentReceipt!.packCount, 2);
        expect(sentReceipt!.totalCostPaise, 210000);
        expect(sentReceipt!.sellingPricePaise, 150000);
        expect(sentIdempKey, isNotNull);
      },
    );

    testWidgets(
      'submitting custom quantity sends CustomStockReceipt with exact string',
      (tester) async {
        CustomStockReceipt? sentReceipt;
        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              sentReceipt = receipt as CustomStockReceipt;
              return riceProduct.copyWith(stockBaseQuantity: 12500);
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(receiveStockCustomCardKey));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(receiveStockQuantityKey), '7.5');
        await enterRequiredPricing(tester);

        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(sentReceipt, isNotNull);
        expect(sentReceipt!.inputQuantity, '7.5');
        expect(sentReceipt!.inputUnit, ReceiptInputUnit.kilogram);
        expect(sentReceipt!.totalCostPaise, 10000);
        expect(sentReceipt!.sellingPricePaise, 150000);
      },
    );

    testWidgets(
      'uncertain network retry reuses idempotency key, while editing input generates a new key',
      (tester) async {
        final keys = <String>[];
        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              keys.add(idempotencyKey);
              throw const NetworkUnavailableException();
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();
        await enterRequiredPricing(tester);

        // First submit
        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(keys, hasLength(1));
        final firstKey = keys.first;
        expect(
          find.text(AppLocalizationsEn().errNetworkUnavailable),
          findsOneWidget,
        );

        // Retry without editing
        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(keys, hasLength(2));
        expect(keys[1], firstKey);

        // Edit input (increment stepper)
        await tester.tap(find.byKey(receiveStockPackIncKey));
        await tester.pumpAndSettle();

        // Submit again
        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(keys, hasLength(3));
        expect(keys[2], isNot(firstKey));
      },
    );

    testWidgets(
      'definite validation error clears idempotency key and displays message inline',
      (tester) async {
        final keys = <String>[];
        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              keys.add(idempotencyKey);
              throw const SellingOptionInactiveException(
                'Selling option is inactive.',
              );
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();
        await enterRequiredPricing(tester);

        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(keys, hasLength(1));
        expect(
          find.text(AppLocalizationsEn().errSellingOptionInactive),
          findsOneWidget,
        );

        // Submitting again after definite error generates a fresh key
        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(keys, hasLength(2));
        expect(keys[1], isNot(keys[0]));
      },
    );

    testWidgets(
      'rejects excessive decimals in purchase cost and prevents submission',
      (tester) async {
        var called = false;
        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              called = true;
              return riceProduct;
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(receiveStockTotalCostKey), '12.345');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(called, isFalse);
        expect(
          find.text('Cost cannot have more than 2 decimal places'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'rejects invalid characters in purchase cost and prevents submission',
      (tester) async {
        var called = false;
        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              called = true;
              return riceProduct;
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(receiveStockTotalCostKey), 'abc');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(called, isFalse);
        expect(find.text('Enter a valid non-negative amount'), findsOneWidget);
      },
    );

    testWidgets('rejects very large purchase cost and prevents submission', (
      tester,
    ) async {
      var called = false;
      final repo = FakeProductRepository([riceProduct]);
      repo.onReceiveStock =
          ({
            required String productId,
            required StockReceipt receipt,
            required String idempotencyKey,
          }) async {
            called = true;
            return riceProduct;
          };

      await tester.pumpWidget(
        createTestWidget(product: riceProduct, repository: repo),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(receiveStockTotalCostKey),
        '12345678901',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(receiveStockSubmitKey));
      await tester.pumpAndSettle();

      expect(called, isFalse);
      expect(find.text('Amount is too large'), findsOneWidget);
    });

    testWidgets(
      'inactive pack failure reloads product and updates selected pack choice',
      (tester) async {
        final repo = FakeProductRepository([riceProduct]);
        repo.onReceiveStock =
            ({
              required String productId,
              required StockReceipt receipt,
              required String idempotencyKey,
            }) async {
              // Server deactivated opt-sack-25kg; update repo's copy of product
              final updatedSellingOptions = riceProduct.sellingOptions
                  .map(
                    (opt) => opt.id == 'opt-sack-25kg'
                        ? opt.copyWith(isActive: false)
                        : opt,
                  )
                  .toList();
              repo.products[0] = riceProduct.copyWith(
                sellingOptions: updatedSellingOptions,
              );
              throw const SellingOptionInactiveException(
                'This pack is no longer active.',
              );
            };

        await tester.pumpWidget(
          createTestWidget(product: riceProduct, repository: repo),
        );
        await tester.pumpAndSettle();

        // Initially 25 kg sack is selected
        expect(find.text('25 kg sack'), findsOneWidget);

        await enterRequiredPricing(tester);
        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        // Displays error message
        expect(
          find.text(AppLocalizationsEn().errSellingOptionInactive),
          findsOneWidget,
        );
        // Switched to remaining active pack (10 kg bag)
        expect(find.text('10 kg bag'), findsOneWidget);
      },
    );
  });

  group('ReceiveStockPage compact device accessibility', () {
    testWidgets(
      'fits on 360x640 at 200% text scale without overflow and submit remains reachable',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2.0),
              viewInsets: EdgeInsets.only(bottom: 300), // 300px keyboard inset
            ),
            child: createTestWidget(product: riceProduct),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(receiveStockSubmitKey), findsOneWidget);
      },
    );

    testWidgets(
      'Correct stock instead button opens StockCorrectionSheet and pops on success',
      (tester) async {
        final repository = FakeProductRepository([riceProduct]);
        Product? poppedProduct;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              productRepositoryProvider.overrideWithValue(repository),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => ElevatedButton(
                  key: const ValueKey('open-receive-stock'),
                  onPressed: () async {
                    final result = await Navigator.of(context).push<Product>(
                      MaterialPageRoute(
                        builder: (_) => ReceiveStockPage(product: riceProduct),
                      ),
                    );
                    poppedProduct = result;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('open-receive-stock')));
        await tester.pumpAndSettle();

        expect(find.byKey(receiveStockCorrectInsteadKey), findsOneWidget);
        await tester.ensureVisible(find.byKey(receiveStockCorrectInsteadKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(receiveStockCorrectInsteadKey));
        await tester.pumpAndSettle();

        // Verify correction sheet is open
        expect(find.text('Correct stock'), findsOneWidget);

        // Perform a correction: enter quantity and reason
        await tester.enterText(
          find.descendant(
            of: find.byKey(correctionQuantityKey),
            matching: find.byType(TextField),
          ),
          '1',
        );
        await tester.enterText(find.byKey(correctionReasonKey), 'Audit fix');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(correctionSubmitKey));
        await tester.pumpAndSettle();

        // Both sheet and ReceiveStockPage should be popped
        expect(find.byType(ReceiveStockPage), findsNothing);
        expect(poppedProduct, isNotNull);
        expect(poppedProduct!.stockBaseQuantity, 6000);
      },
    );
  });
}
