import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/other_ways_section.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

import '../../../../support/compact_device.dart';

void main() {
  group('OtherWaysSection', () {
    testWidgets(
      'empty active list shows only Add action and no decorative empty card',
      (tester) async {
        var addTapped = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OtherWaysSection(
                baseUnit: BaseUnit.gram,
                activePacks: const [],
                retiredPacks: const [],
                onAddPack: () => addTapped = true,
                onEditPack: (_) {},
                onRemovePack: (_) {},
              ),
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey('add-selling-option')),
          findsOneWidget,
        );
        expect(find.text('No packs added'), findsNothing);
        expect(find.byType(Card), findsNothing);

        await tester.tap(find.byKey(const ValueKey('add-selling-option')));
        expect(addTapped, isTrue);
      },
    );

    testWidgets(
      'active rows display details, barcode and trigger edit and unsaved remove immediately',
      (tester) async {
        const unsavedPack = PackEntry(
          id: null,
          name: '5 kg Sack',
          contains: QuantityEntry(amount: '5', unit: QuantityUnit.kilogram),
          price: '210',
          barcode: '8901234567890',
          isActive: true,
        );

        int? editedIndex;
        int? removedIndex;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OtherWaysSection(
                baseUnit: BaseUnit.gram,
                activePacks: const [unsavedPack],
                retiredPacks: const [],
                onAddPack: () {},
                onEditPack: (i) => editedIndex = i,
                onRemovePack: (i) => removedIndex = i,
              ),
            ),
          ),
        );

        expect(find.text('5 kg Sack'), findsOneWidget);
        expect(find.textContaining('₹210'), findsOneWidget);
        expect(find.textContaining('Contains 5 kg'), findsOneWidget);
        expect(find.text('8901234567890'), findsOneWidget);

        // Edit
        await tester.tap(find.byKey(const ValueKey('edit-option-0')));
        expect(editedIndex, 0);

        // Remove unsaved pack: deleted immediately without dialog
        await tester.tap(find.byKey(const ValueKey('remove-option-0')));
        await tester.pumpAndSettle();

        expect(find.text('Stop selling 5 kg Sack?'), findsNothing);
        expect(removedIndex, 0);
      },
    );

    testWidgets('a saved pack is a switch that turns off without a dialog', (
      tester,
    ) async {
      const savedPack = PackEntry(
        id: 'pack-saved-101',
        name: '10 kg Bag',
        contains: QuantityEntry(amount: '10', unit: QuantityUnit.kilogram),
        price: '400',
        barcode: null,
        isActive: true,
      );

      int? removedIndex;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OtherWaysSection(
              baseUnit: BaseUnit.gram,
              activePacks: const [savedPack],
              retiredPacks: const [],
              onAddPack: () {},
              onEditPack: (_) {},
              onRemovePack: (i) => removedIndex = i,
              onRestorePack: (_) {},
            ),
          ),
        ),
      );

      final toggle = find.byKey(const ValueKey('pack-active-switch-0'));
      expect(tester.widget<Switch>(toggle).value, isTrue);
      // A saved pack is switched off, never deleted.
      expect(find.byKey(const ValueKey('remove-option-0')), findsNothing);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(removedIndex, 0);
    });

    testWidgets('turning the only active option off is not offered', (
      tester,
    ) async {
      const onlyPack = PackEntry(
        id: 'pack-only',
        name: 'Single carton',
        contains: QuantityEntry(amount: '12', unit: QuantityUnit.item),
        price: '120',
        barcode: null,
        isActive: true,
      );
      int? removedIndex;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OtherWaysSection(
              baseUnit: BaseUnit.piece,
              activePacks: const [onlyPack],
              retiredPacks: const [],
              hasDefaultOption: false,
              onAddPack: () {},
              onEditPack: (_) {},
              onRemovePack: (i) => removedIndex = i,
              onRestorePack: (_) {},
            ),
          ),
        ),
      );

      final toggle = find.byKey(const ValueKey('pack-active-switch-0'));
      expect(tester.widget<Switch>(toggle).onChanged, isNull);
      expect(
        find.text('At least one way to sell must stay on'),
        findsOneWidget,
      );
      await tester.tap(toggle, warnIfMissed: false);
      expect(removedIndex, isNull);
    });

    testWidgets(
      'promoted default remains visible when no additional active packs remain',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OtherWaysSection(
                baseUnit: BaseUnit.piece,
                activePacks: const [],
                retiredPacks: const [],
                hasDefaultOption: true,
                defaultOption: const (label: '5 pack', detail: '₹490'),
                onAddPack: () {},
                onEditPack: (_) {},
                onRemovePack: (_) {},
              ),
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey('default-option-row')),
          findsOneWidget,
        );
        expect(find.text('5 pack'), findsOneWidget);
        expect(find.text('₹490'), findsOneWidget);

        expect(
          find.byKey(const ValueKey('default-option-switch')),
          findsNothing,
        );
        expect(
          find.text('At least one way to sell must stay on'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'inactive packs stay in Ways to sell, switched off, and can be turned back on',
      (tester) async {
        const retiredPack = PackEntry(
          id: 'pack-retired-99',
          name: 'Old 2 kg Pouch',
          contains: QuantityEntry(amount: '2', unit: QuantityUnit.kilogram),
          price: '95',
          barcode: '8901111111111',
          isActive: false,
        );
        int? restoredIndex;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OtherWaysSection(
                baseUnit: BaseUnit.gram,
                activePacks: const [],
                retiredPacks: const [retiredPack],
                onAddPack: () {},
                onEditPack: (_) {},
                onRemovePack: (_) {},
                onRestorePack: (i) => restoredIndex = i,
              ),
            ),
          ),
        );

        expect(find.text('Ways to sell'), findsOneWidget);
        expect(find.text('0 on · 1 off'), findsOneWidget);
        expect(find.text('Old 2 kg Pouch'), findsOneWidget);
        expect(find.textContaining('Not sold'), findsOneWidget);
        // The barcode stays visible: ownership survives the switch.
        expect(find.text('8901111111111'), findsOneWidget);
        expect(find.byKey(const ValueKey('edit-option-0')), findsNothing);
        final toggle = find.byKey(const ValueKey('pack-restore-switch-0'));
        expect(tester.widget<Switch>(toggle).value, isFalse);

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(restoredIndex, 0);
      },
    );

    testWidgets('the Ways to sell dropdown collapses and reopens', (
      tester,
    ) async {
      const pack = PackEntry(
        id: 'pack-a',
        name: 'Box of 6',
        contains: QuantityEntry(amount: '6', unit: QuantityUnit.item),
        price: '210',
        barcode: null,
        isActive: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OtherWaysSection(
                baseUnit: BaseUnit.piece,
                activePacks: const [pack],
                retiredPacks: const [],
                onAddPack: () {},
                onEditPack: (_) {},
                onRemovePack: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Box of 6'), findsOneWidget);

      await tester.tap(find.text('Ways to sell'));
      await tester.pumpAndSettle();
      expect(find.text('Box of 6'), findsNothing);
      // Adding stays reachable while the list is closed.
      expect(
        find.byKey(const ValueKey('add-another-selling-option')),
        findsOneWidget,
      );

      await tester.tap(find.text('Ways to sell'));
      await tester.pumpAndSettle();
      expect(find.text('Box of 6'), findsOneWidget);
    });

    testWidgets('each switch is announced with what it sells and its state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      const on = PackEntry(
        id: 'pack-a',
        name: 'Box of 6',
        contains: QuantityEntry(amount: '6', unit: QuantityUnit.item),
        price: '210',
        barcode: null,
        isActive: true,
      );
      const off = PackEntry(
        id: 'pack-b',
        name: 'Box of 12',
        contains: QuantityEntry(amount: '12', unit: QuantityUnit.item),
        price: '400',
        barcode: null,
        isActive: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OtherWaysSection(
                baseUnit: BaseUnit.piece,
                activePacks: const [on],
                retiredPacks: const [off],
                onAddPack: () {},
                onEditPack: (_) {},
                onRemovePack: (_) {},
                onRestorePack: (_) {},
                hasDefaultOption: true,
              ),
            ),
          ),
        ),
      );

      final onNode = tester.getSemantics(
        find.byKey(const ValueKey('pack-active-switch-0')),
      );
      final offNode = tester.getSemantics(
        find.byKey(const ValueKey('pack-restore-switch-0')),
      );
      expect(
        onNode,
        isSemantics(
          label: 'Sell Box of 6',
          hasToggledState: true,
          isToggled: true,
        ),
      );
      expect(
        offNode,
        isSemantics(
          label: 'Sell Box of 12',
          hasToggledState: true,
          isToggled: false,
        ),
      );
      semantics.dispose();
    });

    testWidgets('rows fit 360 x 640 at 200% text', (tester) async {
      const saved = PackEntry(
        id: 'pack-a',
        name: 'Family pack with a long descriptive name',
        contains: QuantityEntry(amount: '10', unit: QuantityUnit.kilogram),
        price: '1350',
        barcode: '8901234567890',
        isActive: true,
      );
      const retired = PackEntry(
        id: 'pack-b',
        name: 'Old festival carton with a long name',
        contains: QuantityEntry(amount: '25', unit: QuantityUnit.kilogram),
        price: '2700',
        barcode: '8909999999999',
        isActive: false,
      );

      await pumpCompactDevice(
        tester,
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OtherWaysSection(
                baseUnit: BaseUnit.gram,
                activePacks: const [saved],
                retiredPacks: const [retired],
                onAddPack: () {},
                onEditPack: (_) {},
                onRemovePack: (_) {},
                onRestorePack: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final toggle = tester.getSize(
        find.byKey(const ValueKey('pack-active-switch-0')),
      );
      expect(toggle.height, greaterThanOrEqualTo(48));
    });

    testWidgets(
      'stable IDs: removing first of three preserves remaining pack identity',
      (tester) async {
        final packs = [
          const PackEntry(
            id: 'pack-a',
            name: 'Pack A',
            contains: QuantityEntry(amount: '1', unit: QuantityUnit.kilogram),
            price: '50',
            barcode: null,
            isActive: true,
          ),
          const PackEntry(
            id: 'pack-b',
            name: 'Pack B',
            contains: QuantityEntry(amount: '2', unit: QuantityUnit.kilogram),
            price: '95',
            barcode: null,
            isActive: true,
          ),
          const PackEntry(
            id: 'pack-c',
            name: 'Pack C',
            contains: QuantityEntry(amount: '5', unit: QuantityUnit.kilogram),
            price: '220',
            barcode: null,
            isActive: true,
          ),
        ];

        final remaining = List<PackEntry>.from(packs);
        late StateSetter testSetState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  testSetState = setState;
                  return OtherWaysSection(
                    baseUnit: BaseUnit.gram,
                    activePacks: remaining,
                    retiredPacks: const [],
                    onAddPack: () {},
                    onEditPack: (_) {},
                    onRemovePack: (idx) {
                      testSetState(() => remaining.removeAt(idx));
                    },
                  );
                },
              ),
            ),
          ),
        );

        // Turn Pack A (index 0) off
        await tester.tap(find.byKey(const ValueKey('pack-active-switch-0')));
        await tester.pumpAndSettle();

        // Remaining items are Pack B and Pack C
        expect(remaining, hasLength(2));
        expect(remaining[0].id, 'pack-b');
        expect(remaining[1].id, 'pack-c');
        expect(find.text('Pack A'), findsNothing);
        expect(find.text('Pack B'), findsOneWidget);
        expect(find.text('Pack C'), findsOneWidget);
      },
    );
  });
}
