import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/quantity_unit_field.dart';

void main() {
  group('QuantityUnitField', () {
    testWidgets('offers only compatible units for piece base unit', (
      tester,
    ) async {
      QuantityEntry current = const QuantityEntry(
        amount: '1',
        unit: QuantityUnit.item,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuantityUnitField(
              baseUnit: BaseUnit.piece,
              entry: current,
              onChanged: (entry) => current = entry,
              labelText: 'Count',
            ),
          ),
        ),
      );

      // Unit selector displays item
      expect(find.text('item'), findsOneWidget);
      // Tap unit selector - dropdown should only contain item
      await tester.tap(find.text('item'));
      await tester.pumpAndSettle();

      expect(find.text('kg'), findsNothing);
      expect(find.text('litre'), findsNothing);
    });

    testWidgets('offers only compatible units for gram base unit', (
      tester,
    ) async {
      QuantityEntry current = const QuantityEntry(
        amount: '500',
        unit: QuantityUnit.gram,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuantityUnitField(
              baseUnit: BaseUnit.gram,
              entry: current,
              onChanged: (entry) => current = entry,
              labelText: 'Weight',
            ),
          ),
        ),
      );

      // Open dropdown
      await tester.tap(find.text('g'));
      await tester.pumpAndSettle();

      expect(find.text('g'), findsWidgets);
      expect(find.text('kg'), findsWidgets);
      expect(find.text('item'), findsNothing);
      expect(find.text('ml'), findsNothing);
      expect(find.text('L'), findsNothing);

      // Select kg
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();

      expect(current.unit, QuantityUnit.kilogram);
    });

    testWidgets('offers only compatible units for millilitre base unit', (
      tester,
    ) async {
      QuantityEntry current = const QuantityEntry(
        amount: '1',
        unit: QuantityUnit.litre,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuantityUnitField(
              baseUnit: BaseUnit.millilitre,
              entry: current,
              onChanged: (entry) => current = entry,
              labelText: 'Volume',
            ),
          ),
        ),
      );

      // Open dropdown
      await tester.tap(find.text('L'));
      await tester.pumpAndSettle();

      expect(find.text('ml'), findsWidgets);
      expect(find.text('L'), findsWidgets);
      expect(find.text('item'), findsNothing);
      expect(find.text('kg'), findsNothing);
    });

    testWidgets('preserves exact text without rounding', (tester) async {
      QuantityEntry current = const QuantityEntry(
        amount: '1',
        unit: QuantityUnit.kilogram,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuantityUnitField(
              baseUnit: BaseUnit.gram,
              entry: current,
              onChanged: (entry) => current = entry,
              labelText: 'Quantity',
            ),
          ),
        ),
      );

      final textFieldFinder = find.byType(TextField);
      await tester.enterText(textFieldFinder, '2.575');
      await tester.pumpAndSettle();

      expect(current.amount, '2.575');
    });

    testWidgets('renders semantic label and displays error underneath', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuantityUnitField(
              baseUnit: BaseUnit.gram,
              entry: const QuantityEntry(
                amount: '',
                unit: QuantityUnit.kilogram,
              ),
              onChanged: (_) {},
              labelText: 'Quantity',
              semanticLabel: 'Enter exact quantity',
              errorText: 'Quantity cannot be empty',
            ),
          ),
        ),
      );

      expect(find.text('Quantity cannot be empty'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Enter exact quantity',
        ),
        findsOneWidget,
      );
    });

    testWidgets('all interactive controls meet 48x48 touch target minimum', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuantityUnitField(
              baseUnit: BaseUnit.gram,
              entry: const QuantityEntry(
                amount: '1',
                unit: QuantityUnit.kilogram,
              ),
              onChanged: (_) {},
              labelText: 'Quantity',
            ),
          ),
        ),
      );

      final textFieldSize = tester.getSize(find.byType(TextField));
      expect(textFieldSize.height, greaterThanOrEqualTo(48.0));

      final dropdownSize = tester.getSize(
        find.byType(DropdownButton<QuantityUnit>),
      );
      expect(dropdownSize.height, greaterThanOrEqualTo(48.0));
      expect(dropdownSize.width, greaterThanOrEqualTo(48.0));
    });
  });
}
