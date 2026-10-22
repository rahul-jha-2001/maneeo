import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/post_save_stock_sheet.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_identity_step.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/inventory/presentation/receive_stock_page.dart';

import 'inventory_page_test.dart';

import 'package:unknown/l10n/app_localizations_en.dart';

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

  Future<void> continueToSellingStep() async {
    final continueButton = find.widgetWithText(
      FilledButton,
      'Next: Selling options',
    );
    await ensureVisible(continueButton);
    await tap(continueButton);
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
  group('ProductFormPage steps', () {
    testWidgets('names the next step and tracks where the user is', (
      tester,
    ) async {
      await tester.pumpProductForm();

      expect(find.text('Step 1 of 2 · Product details'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Next: Selling options'),
        findsOneWidget,
      );
      expect(find.text('Continue'), findsNothing);

      await tester.enterText(find.byKey(productNameKey), 'Sugar');
      await tester.continueToSellingStep();

      expect(find.text('Step 2 of 2 · Selling options'), findsOneWidget);
      expect(find.text('Step 1 of 2 · Product details'), findsNothing);
    });
  });

  group('ProductFormPage unsaved changes', () {
    Future<void> openForm(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(
              FakeProductRepository(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const ProductFormPage()),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('an untouched form closes without asking', (tester) async {
      await openForm(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(ProductFormPage), findsNothing);
    });

    testWidgets('edits are kept on Keep editing and dropped on Discard', (
      tester,
    ) async {
      await openForm(tester);
      await tester.enterText(find.byKey(productNameKey), 'Sugar');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductFormPage), findsOneWidget);
      expect(find.text('Sugar'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductFormPage), findsNothing);
    });
  });

  group('ProductFormPage UX Remediation', () {
    testWidgets(
      'new piece product displays no additional selling-option card and saves synthesized primary option',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Biscuit');
        await tester.continueToSellingStep();

        // Verify no selling option card is present by default
        expect(find.byKey(const ValueKey('edit-option-0')), findsNothing);
        expect(
          find.byKey(const ValueKey('add-selling-option')),
          findsOneWidget,
        );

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

        await tester.continueToSellingStep();

        // Presets are visible on selling step
        expect(find.text('1 kg'), findsOneWidget);
        expect(find.text('500 g'), findsOneWidget);
        expect(find.text('250 g'), findsOneWidget);
        expect(find.text('100 g'), findsOneWidget);

        await tester.enterText(find.byKey(productSellingPriceKey), '60');
        await tester.enterText(find.byKey(productCostPriceKey), '42');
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
        expect(draft.openingStockBaseQuantity, 0);
        expect(draft.sellingOptions.first.label, 'kg');
        expect(draft.sellingOptions.first.baseUnitsPerInputUnit, 1);
        expect(draft.sellingOptions.first.pricedBaseQuantity, 1000);
        expect(draft.sellingOptions.first.pricePaise, 6000);
      },
    );

    testWidgets(
      'selecting volume on new product defaults to 1 litre fixed pack',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Sunflower Oil');
        await tester.ensureVisible(find.text('By volume'));
        await tester.tap(find.text('By volume'));
        await tester.pumpAndSettle();

        await tester.continueToSellingStep();

        expect(find.text('1 litre pack'), findsOneWidget);
        await tester.enterText(find.byKey(productSellingPriceKey), '140');
        await tester.enterText(
          find.byKey(const ValueKey('default-pack-barcode')),
          '890OIL1L',
        );
        await tester.pumpAndSettle();

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        final draft = repo.createdDrafts.single;
        expect(draft.baseUnit, BaseUnit.millilitre);
        expect(draft.sellingOptions.first.label, '1 litre pack');
        expect(draft.sellingOptions.first.baseUnitsPerInputUnit, 1000);
        expect(draft.sellingOptions.first.kind, SellingOptionKind.fixed);
        expect(draft.sellingOptions.first.barcode, '890OIL1L');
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

        await tester.continueToSellingStep();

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
        expect(find.textContaining('Contains 5 kg'), findsOneWidget);
        expect(find.textContaining('₹215'), findsOneWidget);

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

    testWidgets('base unit is locked when product is already saved', (
      tester,
    ) async {
      final existingProduct = product(name: 'Sugar', baseUnit: BaseUnit.gram);
      final repo = FakeProductRepository([existingProduct]);

      await tester.pumpProductForm(repository: repo, product: existingProduct);

      // Lock banner should be visible on step 1
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(
        find.textContaining('Locked because this product is already saved.'),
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
    });

    testWidgets('Continue and Back retains every step-1 value', (tester) async {
      final repo = FakeProductRepository();
      await tester.pumpProductForm(repository: repo);

      // Enter Step 1 fields
      await tester.enterText(find.byKey(productNameKey), 'Organic Honey');
      await tester.enterText(find.byKey(productBarcodeKey), '8901112223334');
      await tester.enterText(find.byKey(productCategoryKey), 'Natural Goods');
      await tester.tap(find.text('By weight'));
      await tester.pumpAndSettle();

      // Advance to Step 2
      await tester.tap(
        find.widgetWithText(FilledButton, 'Next: Selling options'),
      );
      await tester.pumpAndSettle();

      // On Step 2, enter selling price
      expect(find.byKey(productSellingPriceKey), findsOneWidget);
      await tester.enterText(find.byKey(productSellingPriceKey), '250');
      await tester.pumpAndSettle();

      // Navigate back to Step 1 via AppBar back arrow
      await tester.tap(find.byTooltip('Back to product details'));
      await tester.pumpAndSettle();

      // Verify Step 1 fields remain intact
      expect(find.text('Organic Honey'), findsOneWidget);
      expect(find.text('8901112223334'), findsOneWidget);
      expect(find.text('Natural Goods'), findsOneWidget);
      expect(find.text('Weight stores grams'), findsOneWidget);

      // Advance again to Step 2
      await tester.tap(
        find.widgetWithText(FilledButton, 'Next: Selling options'),
      );
      await tester.pumpAndSettle();

      // Selling price entered before is still intact
      expect(find.text('250'), findsOneWidget);
    });

    testWidgets('cancelling basis-change confirmation preserves prior state', (
      tester,
    ) async {
      // Create a form with existing draft packs
      var state = ProductFormState(
        name: 'Turmeric Powder',
        barcode: '',
        category: '',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: null,
        priceBasis: const QuantityEntry(
          amount: '1',
          unit: QuantityUnit.kilogram,
        ),
        defaultPack: null,
        sellingPrice: '120',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [
          PackEntry(
            id: null,
            name: '500g pouch',
            contains: QuantityEntry(amount: '500', unit: QuantityUnit.gram),
            price: '65',
            barcode: null,
            isActive: true,
          ),
        ],
        retiredPacks: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return ProductIdentityStep(
                    state: state,
                    isExistingProduct: false,
                    onStateChanged: (s) => setState(() => state = s),
                    onContinue: () {},
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Attempt to change unit to By item
      await tester.tap(find.text('By item'));
      await tester.pumpAndSettle();

      // Dialog appears
      expect(find.text('Change how stock is counted?'), findsOneWidget);
      expect(
        find.text(
          'The pack sizes and other ways to sell you added for this '
          'product will be removed.',
        ),
        findsOneWidget,
      );

      // Tap Cancel
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // State remains gram
      expect(state.baseUnit, BaseUnit.gram);
      expect(state.activePacks, hasLength(1));
    });

    testWidgets(
      'DuplicateBarcodeException on product barcode navigates to Step 0 and displays message',
      (tester) async {
        final repo = FakeProductRepository();
        repo.createError = const DuplicateBarcodeException(
          'Barcode is already in use in this store',
          {
            'product_id': 'prod-existing',
            'selling_option_id': null,
            'barcode': '890123',
          },
        );
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Test Soap');
        await tester.enterText(find.byKey(productBarcodeKey), '890123');
        await tester.continueToSellingStep();

        await tester.enterText(find.byKey(productSellingPriceKey), '25');
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        // Navigated back to Step 0
        expect(find.byKey(productNameKey), findsOneWidget);
        expect(
          find.text(AppLocalizationsEn().errDuplicateBarcode),
          findsOneWidget,
        );
        expect(find.text('Test Soap'), findsOneWidget);
        expect(find.text('890123'), findsOneWidget);
        final barcodeDecorator = tester.widget<InputDecorator>(
          find.descendant(
            of: find.byKey(productBarcodeKey),
            matching: find.byType(InputDecorator),
          ),
        );
        expect(
          barcodeDecorator.decoration.errorText,
          AppLocalizationsEn().errDuplicateBarcode,
        );
      },
    );

    testWidgets(
      'DuplicateBarcodeException on pack barcode stays on Step 1 and displays message',
      (tester) async {
        final repo = FakeProductRepository();
        repo.createError = const DuplicateBarcodeException(
          'Barcode is already in use in this store',
          {
            'product_id': 'prod-existing',
            'selling_option_id': 'opt-existing',
            'barcode': '890999',
          },
        );
        await tester.pumpProductForm(repository: repo);

        await tester.enterText(find.byKey(productNameKey), 'Test Soap');
        await tester.continueToSellingStep();
        await tester.enterText(find.byKey(productSellingPriceKey), '25');

        // Add a pack with duplicate barcode
        await tester.tap(find.byKey(const ValueKey('add-selling-option')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('option-sheet-name')),
          'Bundle of 3',
        );
        await tester.enterText(
          find.byKey(const ValueKey('option-sheet-amount')),
          '3',
        );
        await tester.enterText(
          find.byKey(const ValueKey('option-sheet-price')),
          '70',
        );
        await tester.enterText(
          find.byKey(const ValueKey('pack-sheet-barcode')),
          '890999',
        );
        await tester.tap(find.byKey(const ValueKey('option-sheet-save')));
        await tester.pumpAndSettle();

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        // Remains on Step 1
        expect(find.byKey(productSellingPriceKey), findsOneWidget);
        expect(
          find.text(AppLocalizationsEn().errDuplicateBarcode),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'BaseUnitLockedException returns to Step 0 and displays locked stock basis',
      (tester) async {
        final existing = product(name: 'Wheat Flour', baseUnit: BaseUnit.gram);
        final repo = FakeProductRepository([existing]);
        repo.updateError = const BaseUnitLockedException(
          'Base unit cannot be changed once transactions exist.',
        );

        await tester.pumpProductForm(repository: repo, product: existing);
        await tester.continueToSellingStep();

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        // Returns to Step 0
        expect(find.byKey(productNameKey), findsOneWidget);
        expect(
          find.text(AppLocalizationsEn().errBaseUnitLocked),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'VersionConflictException preserves input and prompts to retry',
      (tester) async {
        final existing = product(name: 'Sugar', baseUnit: BaseUnit.gram);
        final repo = FakeProductRepository([existing]);
        repo.updateError = const VersionConflictException();

        // Simulate another device changing the server copy before refresh.
        repo.products[0] = existing.copyWith(
          name: 'Sugar — server edit',
          defaultSellingPricePaise: 7200,
          version: existing.version + 1,
        );

        await tester.pumpProductForm(repository: repo, product: existing);
        await tester.enterText(find.byKey(productNameKey), 'Refined Sugar');
        await tester.continueToSellingStep();

        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Someone else changed this product. Review the latest saved '
            'version below, then save again.',
          ),
          findsOneWidget,
        );
        expect(find.text('Latest saved version'), findsOneWidget);
        expect(find.textContaining('Sugar — server edit'), findsOneWidget);
        expect(find.textContaining('₹72.00'), findsOneWidget);

        // Navigate back to Step 0 and verify input preserved
        await tester.tap(find.byTooltip('Back to product details'));
        await tester.pumpAndSettle();
        expect(find.text('Refined Sugar'), findsOneWidget);
      },
    );

    testWidgets(
      'uncertain retry retains idempotency key, but editing input generates a new key',
      (tester) async {
        final repo = FakeProductRepository();
        repo.createError = const NetworkUnavailableException();

        await tester.pumpProductForm(repository: repo);
        await tester.enterText(find.byKey(productNameKey), 'Shampoo');
        await tester.continueToSellingStep();
        await tester.enterText(find.byKey(productSellingPriceKey), '120');

        // First submit - fails with network error
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        expect(repo.createKeys, hasLength(1));
        final firstKey = repo.createKeys.first;
        expect(firstKey, isNotNull);

        // Retry without editing
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        expect(repo.createKeys, hasLength(2));
        expect(repo.createKeys[1], firstKey);

        // Edit input
        await tester.enterText(find.byKey(productSellingPriceKey), '125');
        await tester.pumpAndSettle();

        // Submit again
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        expect(repo.createKeys, hasLength(3));
        expect(repo.createKeys[2], isNot(firstKey));
      },
    );

    testWidgets('confirmed deactivation keeps the product and its stock', (
      tester,
    ) async {
      final existing = product(name: 'Old Detergent', stock: 7);
      final repo = FakeProductRepository([existing]);

      await tester.pumpProductForm(repository: repo, product: existing);

      await tester.tap(find.byKey(const ValueKey('deactivate-product-button')));
      await tester.pumpAndSettle();

      expect(find.text('Stop carrying product?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Make inactive'));
      await tester.pumpAndSettle();

      expect(repo.products.single.isActive, isFalse);
      expect(repo.products.single.stockBaseQuantity, 7);
    });

    testWidgets(
      'a failed deactivation explains why without losing form state',
      (tester) async {
        final existing = product(name: 'Active Product');
        final repo = FakeProductRepository([existing]);
        repo.deactivateError = const ValidationException(
          'This product cannot be made inactive right now.',
        );

        await tester.pumpProductForm(repository: repo, product: existing);
        await tester.enterText(
          find.byKey(productNameKey),
          'Active Product Modified',
        );

        await tester.tap(
          find.byKey(const ValueKey('deactivate-product-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Make inactive'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('cannot be made inactive right now'),
          findsOneWidget,
        );
        // Input retained, product untouched
        expect(find.text('Active Product Modified'), findsOneWidget);
        expect(repo.products.single.isActive, isTrue);

        // A stale version asks the user to review rather than overwriting.
        repo.deactivateError = const VersionConflictException('stale');
        await tester.tap(
          find.byKey(const ValueKey('deactivate-product-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Make inactive'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('changed since you opened it'),
          findsOneWidget,
        );
        expect(repo.products.single.isActive, isTrue);
      },
    );

    testWidgets(
      'retiring saved pack shows a one-second SnackBar without Undo',
      (tester) async {
        final savedOption = SellingOption(
          id: 'opt-box',
          productId: 'soap-id',
          label: 'Box of 6',
          baseUnitsPerInputUnit: 6,
          pricePaise: 15000,
          pricedBaseQuantity: 6,
          sortOrder: 1,
          kind: SellingOptionKind.fixed,
          isActive: true,
        );
        final existing = product(name: 'Soap').copyWith(
          sellingOptions: [
            ...product(name: 'Soap').sellingOptions,
            savedOption,
          ],
        );
        final repo = FakeProductRepository([existing]);

        await tester.pumpProductForm(repository: repo, product: existing);
        await tester.continueToSellingStep();

        // Box of 6 should be present
        expect(find.text('Box of 6'), findsOneWidget);

        // Turn the pack off; no confirmation dialog or recovery action.
        await tester.tap(find.byKey(const ValueKey('pack-active-switch-0')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AlertDialog), findsNothing);

        expect(find.text('Stopped selling Box of 6'), findsOneWidget);
        expect(find.byType(SnackBarAction), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Stopped selling Box of 6'), findsNothing);

        // The option stays in the list, switched off.
        expect(find.text('Box of 6'), findsOneWidget);
      },
    );

    testWidgets(
      'new product save displays post-save bottom sheet and Done returns product with 0 stock',
      (tester) async {
        final repo = FakeProductRepository();
        Product? returnedProduct;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [productRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              home: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    returnedProduct = await Navigator.of(context).push<Product>(
                      MaterialPageRoute(
                        builder: (_) => const ProductFormPage(),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(productNameKey), 'Salt');
        await tester.continueToSellingStep();
        await tester.enterText(find.byKey(productSellingPriceKey), '20');
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        expect(find.text('Product saved'), findsOneWidget);
        expect(
          find.text('Salt has zero stock until you record what arrived.'),
          findsOneWidget,
        );
        expect(find.byKey(postSaveAddStockKey), findsOneWidget);
        expect(find.byKey(postSaveDoneKey), findsOneWidget);

        await tester.tap(find.byKey(postSaveDoneKey));
        await tester.pumpAndSettle();

        expect(find.byType(ProductFormPage), findsNothing);
        expect(returnedProduct, isNotNull);
        expect(returnedProduct!.name, 'Salt');
        expect(returnedProduct!.stockBaseQuantity, 0);
      },
    );

    testWidgets(
      'new product save: tapping Add stock now pushes ReceiveStockPage and returns updated product',
      (tester) async {
        final repo = FakeProductRepository();
        Product? returnedProduct;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [productRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              home: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    returnedProduct = await Navigator.of(context).push<Product>(
                      MaterialPageRoute(
                        builder: (_) => const ProductFormPage(),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(productNameKey), 'Soap');
        await tester.continueToSellingStep();
        await tester.enterText(find.byKey(productSellingPriceKey), '30');
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(postSaveAddStockKey));
        await tester.pumpAndSettle();

        expect(find.byType(ReceiveStockPage), findsOneWidget);
        expect(find.text('Soap'), findsOneWidget);

        // Increment pack count to 5
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.byKey(receiveStockPackIncKey));
          await tester.pumpAndSettle();
        }

        await tester.enterText(find.byKey(receiveStockTotalCostKey), '100');
        await tester.enterText(find.byKey(receiveStockSellingPriceKey), '30');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
        await tester.tap(find.byKey(receiveStockSubmitKey));
        await tester.pumpAndSettle();

        expect(find.byType(ReceiveStockPage), findsNothing);
        expect(find.byType(ProductFormPage), findsNothing);
        expect(returnedProduct, isNotNull);
        expect(returnedProduct!.stockBaseQuantity, 5);
      },
    );

    testWidgets(
      'new product save: cancelling ReceiveStockPage preserves 0-stock product',
      (tester) async {
        final repo = FakeProductRepository();
        Product? returnedProduct;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [productRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              home: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    returnedProduct = await Navigator.of(context).push<Product>(
                      MaterialPageRoute(
                        builder: (_) => const ProductFormPage(),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(productNameKey), 'Sugar');
        await tester.continueToSellingStep();
        await tester.enterText(find.byKey(productSellingPriceKey), '40');
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(postSaveAddStockKey));
        await tester.pumpAndSettle();

        expect(find.byType(ReceiveStockPage), findsOneWidget);

        // Cancel / pop ReceiveStockPage via back button in AppBar
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        expect(find.byType(ReceiveStockPage), findsNothing);
        expect(find.byType(ProductFormPage), findsNothing);
        expect(returnedProduct, isNotNull);
        expect(returnedProduct!.name, 'Sugar');
        expect(returnedProduct!.stockBaseQuantity, 0);
      },
    );

    testWidgets('editing existing product bypasses post-save bottom sheet', (
      tester,
    ) async {
      final existing = product(name: 'Existing Shampoo', stock: 10);
      final repo = FakeProductRepository([existing]);
      Product? returnedProduct;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [productRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  returnedProduct = await Navigator.of(context).push<Product>(
                    MaterialPageRoute(
                      builder: (_) => ProductFormPage(product: existing),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.continueToSellingStep();
      await tester.enterText(find.byKey(productSellingPriceKey), '99');
      await tester.tapSaveProduct();
      await tester.pumpAndSettle();

      // Sheet does NOT appear
      expect(find.byKey(postSaveAddStockKey), findsNothing);
      expect(find.byType(ProductFormPage), findsNothing);
      expect(returnedProduct, isNotNull);
      expect(returnedProduct!.defaultSellingPricePaise, 9900);
    });

    testWidgets(
      'new volume product defaults to fixed pack only, disables loose volume and saves fixed pack',
      (tester) async {
        final repo = FakeProductRepository();
        await tester.pumpProductForm(repository: repo);

        // Step 0: Name and select By volume
        await tester.enterText(find.byKey(productNameKey), 'Coconut Oil');
        await tester.tap(find.text('By volume'));
        await tester.pumpAndSettle();
        await tester.continueToSellingStep();

        // Step 1: Ways to sell
        // Loose card is disabled
        expect(find.text('Loose quantity'), findsOneWidget);
        expect(
          find.text('Loose volume sales are not enabled yet'),
          findsOneWidget,
        );
        // Tapping loose card does not change mode
        await tester.tap(find.text('Loose quantity'));
        await tester.pumpAndSettle();

        // Default pack name is initialized to 1 litre pack
        expect(find.text('1 litre pack'), findsOneWidget);

        // Enter selling price and save
        await tester.enterText(find.byKey(productSellingPriceKey), '220');
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();

        final draft = repo.createdDrafts.single;
        expect(draft.name, 'Coconut Oil');
        expect(draft.baseUnit, BaseUnit.millilitre);
        expect(draft.sellingOptions, hasLength(1));
        final packOpt = draft.sellingOptions.single;
        expect(packOpt.kind, SellingOptionKind.fixed);
        expect(packOpt.label, '1 litre pack');
        expect(packOpt.baseUnitsPerInputUnit, 1000);
      },
    );
  });
}
