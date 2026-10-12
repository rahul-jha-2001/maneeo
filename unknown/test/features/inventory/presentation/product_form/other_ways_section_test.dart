import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/other_ways_section.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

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

    testWidgets(
      'removing saved active pack prompts with confirmation dialog before removing',
      (tester) async {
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
              ),
            ),
          ),
        );

        // Tap remove
        await tester.tap(find.byKey(const ValueKey('remove-option-0')));
        await tester.pumpAndSettle();

        // Dialog appears
        expect(find.text('Stop selling 10 kg Bag?'), findsOneWidget);
        expect(find.text('Past bills keep it.'), findsOneWidget);

        // Cancel
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(removedIndex, isNull);

        // Tap remove again and confirm
        await tester.tap(find.byKey(const ValueKey('remove-option-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stop selling'));
        await tester.pumpAndSettle();

        expect(removedIndex, 0);
      },
    );

    testWidgets(
      'displays retired packs in collapsed Previously sold section with no edit/remove actions',
      (tester) async {
        const retiredPack = PackEntry(
          id: 'pack-retired-99',
          name: 'Old 2 kg Pouch',
          contains: QuantityEntry(amount: '2', unit: QuantityUnit.kilogram),
          price: '95',
          barcode: null,
          isActive: false,
        );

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
              ),
            ),
          ),
        );

        // Section exists
        expect(find.text('Previously sold'), findsOneWidget);
        expect(find.text('Old 2 kg Pouch'), findsNothing); // Collapsed

        // Expand
        await tester.tap(find.text('Previously sold'));
        await tester.pumpAndSettle();

        expect(find.text('Old 2 kg Pouch'), findsOneWidget);
        expect(find.text('No longer sold'), findsOneWidget);
        // No edit or remove buttons for retired packs
        expect(find.byKey(const ValueKey('edit-option-0')), findsNothing);
        expect(find.byKey(const ValueKey('remove-option-0')), findsNothing);
      },
    );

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

        // Remove Pack A (index 0)
        await tester.tap(find.byKey(const ValueKey('remove-option-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stop selling'));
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
