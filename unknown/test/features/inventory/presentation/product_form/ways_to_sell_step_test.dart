import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/ways_to_sell_step.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

import '../../../../support/compact_device.dart';

void main() {
  group('WaysToSellStep', () {
    testWidgets(
      'item product renders selling price without mode choice or opening stock',
      (tester) async {
        var state = ProductFormState.blank().copyWith(
          name: 'Biscuit',
          baseUnit: BaseUnit.piece,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WaysToSellStep(
                state: state,
                onChanged: (next) => state = next,
                onSave: () {},
              ),
            ),
          ),
        );

        // Header
        expect(find.text('Biscuit · stock by item'), findsOneWidget);

        // Selling price per item
        expect(find.byKey(productSellingPriceKey), findsOneWidget);
        expect(find.text('Selling price per item'), findsOneWidget);

        // Mode choice cards should NOT be shown
        expect(find.text('Loose quantity'), findsNothing);
        expect(find.text('Fixed pack only'), findsNothing);

        // Opening stock must be ABSENT
        expect(
          find.byKey(const ValueKey('product-opening-stock')),
          findsNothing,
        );
        expect(find.text('Opening stock'), findsNothing);

        // Cost price field names its basis
        expect(find.textContaining('for 1 item'), findsOneWidget);
      },
    );

    testWidgets(
      'weight product displays Loose and Fixed pack mode choices and presets',
      (tester) async {
        var state = ProductFormState.blank().copyWith(
          name: 'Basmati Rice',
          baseUnit: BaseUnit.gram,
          saleMode: DefaultSaleMode.looseQuantity,
          priceBasis: const QuantityEntry(
            amount: '1',
            unit: QuantityUnit.kilogram,
          ),
          sellingPrice: '60',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WaysToSellStep(
                state: state,
                onChanged: (next) => state = next,
                onSave: () {},
              ),
            ),
          ),
        );

        // Header
        expect(find.text('Basmati Rice · stock by weight'), findsOneWidget);

        // Mode choice cards
        expect(find.text('Loose quantity'), findsOneWidget);
        expect(find.text('Fixed pack only'), findsOneWidget);

        // Presets
        expect(find.text('100 g'), findsOneWidget);
        expect(find.text('250 g'), findsOneWidget);
        expect(find.text('500 g'), findsOneWidget);
        expect(find.text('1 kg'), findsOneWidget);
        expect(find.text('Custom'), findsOneWidget);

        // Cost basis names 1 kg
        expect(find.text('Estimated purchase cost (optional)'), findsOneWidget);
        expect(find.text('Cost for 1 kg'), findsOneWidget);

        // Tap 500 g preset
        await tester.tap(find.text('500 g'));
        await tester.pumpAndSettle();

        expect(state.priceBasis.amount, '500');
        expect(state.priceBasis.unit, QuantityUnit.gram);
      },
    );

    testWidgets(
      'new volume product disables Loose quantity with policy explanation',
      (tester) async {
        var state = ProductFormState.blank().copyWith(
          name: 'Cooking Oil',
          baseUnit: BaseUnit.millilitre,
          saleMode: DefaultSaleMode.fixedPackOnly,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WaysToSellStep(
                state: state,
                onChanged: (next) => state = next,
                onSave: () {},
                isExistingProduct: false,
              ),
            ),
          ),
        );

        expect(
          find.text('Loose volume sales are not enabled yet'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'cost is cleared and notice displayed when basis changes after entering cost',
      (tester) async {
        var state = ProductFormState.blank().copyWith(
          name: 'Wheat',
          baseUnit: BaseUnit.gram,
          saleMode: DefaultSaleMode.looseQuantity,
          priceBasis: const QuantityEntry(
            amount: '1',
            unit: QuantityUnit.kilogram,
          ),
          costPrice: '40',
          costBasisBaseQuantity: 1000,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WaysToSellStep(
                state: state,
                onChanged: (next) => state = next,
                onSave: () {},
              ),
            ),
          ),
        );

        // Tap 500 g preset
        await tester.tap(find.text('500 g'));
        await tester.pumpAndSettle();

        // Cost price is cleared and notice appears
        expect(state.costPrice, '');
        expect(state.costBasisBaseQuantity, isNull);
        expect(
          find.text(
            'Cost estimate cleared because its quantity basis changed.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'summary is gated on validity and shows friendly shop language',
      (tester) async {
        var state = ProductFormState.blank().copyWith(
          name: 'Moong Dal',
          baseUnit: BaseUnit.gram,
          saleMode: DefaultSaleMode.looseQuantity,
          priceBasis: const QuantityEntry(
            amount: '1',
            unit: QuantityUnit.kilogram,
          ),
          sellingPrice: '', // invalid price
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => WaysToSellStep(
                  state: state,
                  onChanged: (next) => setState(() => state = next),
                  onSave: () {},
                ),
              ),
            ),
          ),
        );

        // Summary should not appear when price is empty
        expect(find.textContaining('stock stored in grams'), findsNothing);

        // Enter valid price
        await tester.enterText(find.byKey(productSellingPriceKey), '120');
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Customers enter quantity in kg · ₹120 per 1 kg · stock stored in grams',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('save button shows saving semantics and spinner during save', (
      tester,
    ) async {
      final state = ProductFormState.blank().copyWith(
        name: 'Soap',
        baseUnit: BaseUnit.piece,
        sellingPrice: '25',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WaysToSellStep(
              state: state,
              onChanged: (_) {},
              onSave: () {},
              isSaving: true,
            ),
          ),
        ),
      );

      expect(find.byKey(saveProductKey), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Saving product',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'compact device at 200% text scale with keyboard inset does not overflow',
      (tester) async {
        final state = ProductFormState.blank().copyWith(
          name: 'Long Product Name For Testing Layout Bounds',
          baseUnit: BaseUnit.gram,
          saleMode: DefaultSaleMode.looseQuantity,
          priceBasis: const QuantityEntry(
            amount: '1',
            unit: QuantityUnit.kilogram,
          ),
          sellingPrice: '99',
        );

        await pumpCompactDevice(
          tester,
          MaterialApp(
            home: Scaffold(
              body: WaysToSellStep(
                state: state,
                onChanged: (_) {},
                onSave: () {},
              ),
            ),
          ),
          textScale: 2.0,
          keyboardInset: 300.0,
        );

        expect(find.byKey(saveProductKey), findsOneWidget);
      },
    );
  });
}
