import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

import 'inventory_page_test.dart';

extension on WidgetTester {
  Future<void> pumpProductForm({
    FakeProductRepository? repository,
    Product? product,
  }) async {
    final repo = repository ?? FakeProductRepository();
    await pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(home: ProductFormPage(product: product)),
      ),
    );
    await pumpAndSettle();
  }

  Future<void> tapSaveProduct() async {
    await scrollUntilVisible(
      find.byKey(saveProductKey),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(find.byKey(saveProductKey));
  }
}

void main() {
  group('ProductFormPage UX Remediation', () {
    testWidgets(
      'new piece product displays no additional selling-option card and saves synthesized primary option',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        // Verify no selling option card is present by default
        expect(find.byKey(const ValueKey('edit-option-0')), findsNothing);
        expect(
          find.byKey(const ValueKey('add-selling-option')),
          findsOneWidget,
        );

        await tester.enterText(find.byKey(productNameKey), 'Biscuit');
        await tester.enterText(find.byKey(productSellingPriceKey), '10');
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        final draft = repo.createdDrafts.single;
        expect(draft.name, 'Biscuit');
        expect(draft.baseUnit, BaseUnit.piece);
        expect(draft.defaultSellingPricePaise, 1000);
        expect(draft.sellingOptions, hasLength(1));
        expect(draft.sellingOptions.first.label, 'piece');
        expect(draft.sellingOptions.first.baseUnitsPerInputUnit, 1);
        expect(draft.sellingOptions.first.pricedBaseQuantity, 1);
        expect(draft.sellingOptions.first.pricePaise, 1000);
      },
    );

    testWidgets(
      'selecting weight exposes friendly price-basis controls and ₹60 per 1 kg saves factor 1000',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Basmati Rice');
        await tester.ensureVisible(find.text('By weight'));
        await tester.tap(find.text('By weight'));
        await tester.pumpAndSettle();

        // Presets are visible
        expect(find.text('1 kg'), findsOneWidget);
        expect(find.text('500 g'), findsOneWidget);
        expect(find.text('250 g'), findsOneWidget);
        expect(find.text('100 g'), findsOneWidget);

        await tester.enterText(find.byKey(productSellingPriceKey), '60');
        await tester.enterText(find.byKey(productCostPriceKey), '42');
        await tester.enterText(find.byKey(productOpeningStockKey), '25');
        await tester.pumpAndSettle();

        // Interpretation summary
        expect(
          find.textContaining(
            'Customers enter quantity in kg · ₹60 per 1 kg · stock stored in grams',
          ),
          findsOneWidget,
        );

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        final draft = repo.createdDrafts.single;
        expect(draft.baseUnit, BaseUnit.gram);
        expect(draft.costPricePaise, 4200);
        expect(draft.defaultSellingPricePaise, 6000);
        expect(draft.openingStockBaseQuantity, 25000);
        expect(draft.sellingOptions.first.label, 'kg');
        expect(draft.sellingOptions.first.baseUnitsPerInputUnit, 1000);
        expect(draft.sellingOptions.first.pricedBaseQuantity, 1000);
        expect(draft.sellingOptions.first.pricePaise, 6000);
      },
    );

    testWidgets(
      'selecting volume exposes 1 litre basis and saves factor 1000',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Sunflower Oil');
        await tester.ensureVisible(find.text('By volume'));
        await tester.tap(find.text('By volume'));
        await tester.pumpAndSettle();

        expect(find.text('1 litre'), findsOneWidget);
        await tester.enterText(find.byKey(productSellingPriceKey), '140');
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Customers enter quantity in litre · ₹140 per 1 litre · stock stored in millilitres',
          ),
          findsOneWidget,
        );

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        final draft = repo.createdDrafts.single;
        expect(draft.baseUnit, BaseUnit.millilitre);
        expect(draft.sellingOptions.first.label, 'litre');
        expect(draft.sellingOptions.first.baseUnitsPerInputUnit, 1000);
        expect(draft.sellingOptions.first.pricedBaseQuantity, 1000);
      },
    );

    testWidgets(
      'adding and removing additional selling option via bottom sheet',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Atta');
        await tester.ensureVisible(find.text('By weight'));
        await tester.tap(find.text('By weight'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(productSellingPriceKey), '45');

        // Tap add pack size
        await tester.ensureVisible(
          find.byKey(const ValueKey('add-selling-option')),
        );
        await tester.tap(find.byKey(const ValueKey('add-selling-option')));
        await tester.pumpAndSettle();

        // In bottom sheet
        expect(find.text('Add pack size or selling option'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('option-sheet-name')),
          '5 kg bag',
        );
        await tester.enterText(
          find.byKey(const ValueKey('option-sheet-amount')),
          '5',
        );
        await tester.enterText(
          find.byKey(const ValueKey('option-sheet-price')),
          '215',
        );
        await tester.tap(find.byKey(const ValueKey('option-sheet-save')));
        await tester.pumpAndSettle();

        // Compact row rendered
        expect(find.text('5 kg bag'), findsOneWidget);
        expect(find.text('Contains 5 kg'), findsOneWidget);
        expect(find.text('₹215'), findsOneWidget);

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        final draft = repo.createdDrafts.single;
        expect(draft.sellingOptions, hasLength(2));
        expect(draft.sellingOptions[0].label, 'kg');
        expect(draft.sellingOptions[1].label, '5 kg bag');
        expect(draft.sellingOptions[1].baseUnitsPerInputUnit, 5000);
        expect(draft.sellingOptions[1].pricePaise, 21500);
      },
    );

    testWidgets(
      'base unit is locked when product has inventory ledger history',
      (tester) async {
        final existingProduct = product(name: 'Sugar', baseUnit: BaseUnit.gram);
        final repo = FakeProductRepository([existingProduct]);
        repo.transactionsByProduct[existingProduct.id] = [
          StockTransaction(
            id: 'tx-1',
            productId: existingProduct.id,
            type: StockTransactionType.addition,
            deltaBaseQuantity: 5000,
            createdAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpProductForm(
          repository: repo,
          product: existingProduct,
        );

        // Lock banner should be visible
        expect(find.byIcon(Icons.lock_outline), findsOneWidget);
        expect(
          find.textContaining(
            'Locked because this product already has stock history',
          ),
          findsOneWidget,
        );

        // Tap Why? dialog
        await tester.tap(find.text('Why?'));
        await tester.pumpAndSettle();
        expect(find.text('Why is this locked?'), findsOneWidget);
        expect(
          find.textContaining(
            'Previous stock and sales are recorded in this unit',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
