import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/billing/presentation/quantity_sheet.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

void main() {
  Product createProduct({
    String id = 'prod-1',
    String name = 'Basmati Rice',
    BaseUnit baseUnit = BaseUnit.gram,
    int stockBaseQuantity = 50000,
    List<SellingOption>? sellingOptions,
  }) {
    return Product(
      id: id,
      name: name,
      costPricePaise: 4000,
      defaultSellingPricePaise: 6000,
      baseUnit: baseUnit,
      stockBaseQuantity: stockBaseQuantity,
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
      sellingOptions:
          sellingOptions ??
          [
            SellingOption(
              id: 'opt-loose',
              productId: id,
              label: 'Loose',
              baseUnitsPerInputUnit: 1000,
              pricePaise: 6000, // ₹60/kg
              pricedBaseQuantity: 1000,
              sortOrder: 0,
              kind: SellingOptionKind.measured,
              isActive: true,
            ),
            SellingOption(
              id: 'opt-sack',
              productId: id,
              label: 'Sack (25 kg)',
              baseUnitsPerInputUnit: 25000,
              pricePaise: 135000, // ₹1,350 per sack
              pricedBaseQuantity: 25000,
              sortOrder: 1,
              kind: SellingOptionKind.fixed,
              isActive: true,
            ),
            SellingOption(
              id: 'opt-retired',
              productId: id,
              label: 'Old Sack',
              baseUnitsPerInputUnit: 25000,
              pricePaise: 120000,
              pricedBaseQuantity: 25000,
              sortOrder: 2,
              kind: SellingOptionKind.fixed,
              isActive: false,
            ),
          ],
    );
  }

  Widget buildTestHost({
    required Product product,
    SellingOption? preselected,
    int? initialBaseQuantity,
    int? billNumber = 24,
    bool allowOptionChange = true,
    QuantitySheetIntent intent = QuantitySheetIntent.add,
    void Function(QuantitySelection?)? onResult,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                final result = await showQuantitySheet(
                  context: context,
                  product: product,
                  billNumber: billNumber,
                  preselected: preselected,
                  initialBaseQuantity: initialBaseQuantity,
                  allowOptionChange: allowOptionChange,
                  intent: intent,
                );
                onResult?.call(result);
              },
              child: const Text('Open Sheet'),
            ),
          ),
        ),
      ),
    );
  }

  group('showQuantitySheet - Task 14B', () {
    testWidgets('inactive options are absent from option choices', (
      tester,
    ) async {
      final product = createProduct();
      await tester.pumpWidget(buildTestHost(product: product));
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Loose'), findsWidgets);
      expect(find.textContaining('Old Sack'), findsNothing);
    });

    testWidgets('measured quick chips and Custom are mutually exclusive', (
      tester,
    ) async {
      final product = createProduct();
      await tester.pumpWidget(buildTestHost(product: product));
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Quick chips exist for gram [500 g, 1 kg, 2 kg] and Custom
      expect(find.text('500 g'), findsOneWidget);
      expect(find.text('1 kg'), findsOneWidget);
      expect(find.text('2 kg'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);

      // Initially unselected, so no TextField is visible
      expect(find.byKey(quantityInputKey), findsNothing);

      // Select 1 kg quick chip
      await tester.tap(find.text('1 kg'));
      await tester.pumpAndSettle();
      expect(find.byKey(quantityInputKey), findsNothing);
      expect(find.text('Add ₹60 to Bill #24'), findsOneWidget);

      // Tap Custom -> TextField appears
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.byKey(quantityInputKey), findsOneWidget);

      // Tap 500 g -> TextField disappears and 500 g is active
      await tester.tap(find.text('500 g'));
      await tester.pumpAndSettle();
      expect(find.byKey(quantityInputKey), findsNothing);
      expect(find.text('Add ₹30 to Bill #24'), findsOneWidget);
    });

    testWidgets('exact 2.355 kg calculation displays ₹141.30', (tester) async {
      final product = createProduct();
      QuantitySelection? selection;
      await tester.pumpWidget(
        buildTestHost(product: product, onResult: (res) => selection = res),
      );
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(quantityInputKey), '2.355');
      await tester.pumpAndSettle();

      // 2355 g * 6000 / 1000 = 14130 paise -> ₹141.30
      expect(find.text('Add ₹141.30 to Bill #24'), findsOneWidget);

      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect(selection, isNotNull);
      expect(selection!.baseQuantity, 2355);
      expect(selection!.sellingOption.id, 'opt-loose');
    });

    testWidgets('nonrepresentable 0.0005 kg shows error and disables Add', (
      tester,
    ) async {
      final product = createProduct();
      await tester.pumpWidget(buildTestHost(product: product));
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(quantityInputKey), '0.0005');
      await tester.pumpAndSettle();

      expect(
        find.text('Quantity is smaller than the base unit'),
        findsOneWidget,
      );

      final addButton = tester.widget<FilledButton>(find.byKey(addQuantityKey));
      expect(addButton.onPressed, isNull);
    });

    testWidgets('fixed option uses integer stepper with no TextField', (
      tester,
    ) async {
      final product = createProduct();
      QuantitySelection? selection;
      await tester.pumpWidget(
        buildTestHost(
          product: product,
          preselected: product.sellingOptions[1], // Sack (25 kg)
          onResult: (res) => selection = res,
        ),
      );
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Fixed option has stepper, NO TextField
      expect(find.byKey(quantityInputKey), findsNothing);
      expect(find.byKey(quantityDecrementKey), findsOneWidget);
      expect(find.byKey(quantityIncrementKey), findsOneWidget);

      // Default is 1 sack (25000 g) = ₹1,350
      expect(find.text('Add ₹1,350 to Bill #24'), findsOneWidget);

      // Increment to 2 sacks = ₹2,700
      await tester.tap(find.byKey(quantityIncrementKey));
      await tester.pumpAndSettle();
      expect(find.text('Add ₹2,700 to Bill #24'), findsOneWidget);

      // Decrement back to 1 sack
      await tester.tap(find.byKey(quantityDecrementKey));
      await tester.pumpAndSettle();
      expect(find.text('Add ₹1,350 to Bill #24'), findsOneWidget);

      // Decrement does not go below 1
      await tester.tap(find.byKey(quantityDecrementKey));
      await tester.pumpAndSettle();
      expect(find.text('Add ₹1,350 to Bill #24'), findsOneWidget);

      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect(selection, isNotNull);
      expect(selection!.baseQuantity, 25000);
      expect(selection!.sellingOption.id, 'opt-sack');
    });

    testWidgets('option switch resets input deliberately', (tester) async {
      final product = createProduct();
      await tester.pumpWidget(buildTestHost(product: product));
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Start on measured, select 1 kg
      await tester.tap(find.text('1 kg'));
      await tester.pumpAndSettle();
      expect(find.text('Add ₹60 to Bill #24'), findsOneWidget);

      // Switch to Sack (fixed)
      await tester.tap(find.byType(DropdownButtonFormField<SellingOption>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Sack (25 kg)').last);
      await tester.pumpAndSettle();

      // Resets to 1 pack (25000 g, ₹1,350)
      expect(find.text('Add ₹1,350 to Bill #24'), findsOneWidget);

      // Switch back to measured -> resets to unselected
      await tester.tap(find.byType(DropdownButtonFormField<SellingOption>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Loose').last);
      await tester.pumpAndSettle();

      // Measured is unselected, Add button is disabled
      final addButton = tester.widget<FilledButton>(find.byKey(addQuantityKey));
      expect(addButton.onPressed, isNull);
    });

    testWidgets(
      'above-stock input stays visible, shows Only <available> available hint, and allows Add',
      (tester) async {
        final product = createProduct(stockBaseQuantity: 2000); // 2 kg stock
        QuantitySelection? selection;
        await tester.pumpWidget(
          buildTestHost(product: product, onResult: (res) => selection = res),
        );
        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Custom'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(quantityInputKey), '5'); // 5 kg
        await tester.pumpAndSettle();

        // Stays visible, not clamped to 2
        expect(find.text('5'), findsOneWidget);
        expect(find.text('Only 2 kg available'), findsOneWidget);
        expect(
          find.text('Projected stock after this line: -3 kg'),
          findsOneWidget,
        );

        final addButton = tester.widget<FilledButton>(
          find.byKey(addQuantityKey),
        );
        expect(addButton.onPressed, isNotNull);

        await tester.tap(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();

        expect(selection, isNotNull);
        expect(selection!.baseQuantity, 5000);
      },
    );

    testWidgets(
      'negative-stock product shows neutral hint with projected stock and still allows Add',
      (tester) async {
        final product = createProduct(stockBaseQuantity: -1000); // -1 kg stock
        QuantitySelection? selection;
        await tester.pumpWidget(
          buildTestHost(product: product, onResult: (res) => selection = res),
        );
        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('1 kg'));
        await tester.pumpAndSettle();

        expect(find.text('Only -1 kg available'), findsNothing);
        expect(
          find.text('Stock shows -1 kg; you can still add it'),
          findsOneWidget,
        );
        expect(
          find.text('Projected stock after this line: -2 kg'),
          findsOneWidget,
        );

        final addButton = tester.widget<FilledButton>(
          find.byKey(addQuantityKey),
        );
        expect(addButton.onPressed, isNotNull);

        await tester.tap(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();

        expect(selection, isNotNull);
        expect(selection!.baseQuantity, 1000);
      },
    );

    testWidgets(
      'zero-stock piece product shows neutral hint with singular -1 item projection and allows Add',
      (tester) async {
        final product = createProduct(
          id: 'prod-soap',
          name: 'Bath Soap',
          baseUnit: BaseUnit.piece,
          stockBaseQuantity: 0,
          sellingOptions: [
            SellingOption(
              id: 'opt-piece',
              productId: 'prod-soap',
              label: 'Piece',
              baseUnitsPerInputUnit: 1,
              pricePaise: 2500,
              pricedBaseQuantity: 1,
              sortOrder: 0,
              kind: SellingOptionKind.fixed,
              isActive: true,
            ),
          ],
        );
        QuantitySelection? selection;
        await tester.pumpWidget(
          buildTestHost(product: product, onResult: (res) => selection = res),
        );
        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(find.text('Only 0 items available'), findsNothing);
        expect(
          find.text('Stock shows 0 items; you can still add it'),
          findsOneWidget,
        );
        expect(
          find.text('Projected stock after this line: -1 item'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();

        expect(selection, isNotNull);
        expect(selection!.baseQuantity, 1);
      },
    );

    testWidgets('edit intent displays Update line · <amount>', (tester) async {
      final product = createProduct();
      await tester.pumpWidget(
        buildTestHost(
          product: product,
          intent: QuantitySheetIntent.edit,
          preselected: product.sellingOptions[0],
          initialBaseQuantity: 1000,
          allowOptionChange: false,
        ),
      );
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Update line · ₹60'), findsOneWidget);
      // Option dropdown is not present when allowOptionChange is false
      expect(find.byType(DropdownButtonFormField<SellingOption>), findsNothing);
    });

    testWidgets(
      'compact device at 200% text scale with keyboard does not overflow',
      (tester) async {
        final product = createProduct();
        await pumpCompactDevice(
          tester,
          buildTestHost(product: product),
          textScale: 2.0,
          keyboardInset: 300.0,
        );
        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        // Select Custom
        await tester.ensureVisible(find.text('Custom'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Custom'));
        await tester.pumpAndSettle();

        // Ensure Add button is scroll-reachable
        await tester.ensureVisible(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();
        expect(find.byKey(addQuantityKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
