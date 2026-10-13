import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/fixed_pack_sheet.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

void main() {
  Widget buildTestHost({
    required BaseUnit baseUnit,
    required List<PackEntry> activePacks,
    PackEntry? existing,
    Set<String> reservedBarcodes = const {},
    Future<String?> Function()? scanBarcode,
    ValueChanged<PackEntry?>? onResult,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                final result = await showFixedPackSheet(
                  context: context,
                  baseUnit: baseUnit,
                  activePacks: activePacks,
                  existing: existing,
                  reservedBarcodes: reservedBarcodes,
                  scanBarcode: scanBarcode,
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

  group('FixedPackSheet validation & behavior', () {
    testWidgets('validates required name, price and contained quantity', (
      tester,
    ) async {
      PackEntry? result;
      await tester.pumpWidget(
        buildTestHost(
          baseUnit: BaseUnit.gram,
          activePacks: const [],
          onResult: (r) => result = r,
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Tap save without filling
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.text('Pack name is required'), findsOneWidget);
      expect(find.text('Selling price is required'), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('rejects non-negative price failure', (tester) async {
      await tester.pumpWidget(
        buildTestHost(baseUnit: BaseUnit.gram, activePacks: const []),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(packSheetNameKey), '1 kg bag');
      await tester.enterText(find.byKey(packSheetAmountKey), '1');
      await tester.enterText(find.byKey(packSheetPriceKey), '-50');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.text('Enter an amount like 40 or 40.50'), findsOneWidget);
    });

    testWidgets('item pack requires at least 2 items', (tester) async {
      await tester.pumpWidget(
        buildTestHost(baseUnit: BaseUnit.piece, activePacks: const []),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(packSheetNameKey), 'Single item');
      await tester.enterText(find.byKey(packSheetAmountKey), '1');
      await tester.enterText(find.byKey(packSheetPriceKey), '20');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.text('A pack must contain at least 2 items'), findsOneWidget);
    });

    testWidgets('rejects malformed contained quantity with inline error', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestHost(baseUnit: BaseUnit.gram, activePacks: const []),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(packSheetNameKey), 'Pack');
      await tester.enterText(find.byKey(packSheetAmountKey), 'invalid_qty');
      await tester.enterText(find.byKey(packSheetPriceKey), '20');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.textContaining('positive number'), findsOneWidget);
    });

    testWidgets(
      'rejects non-representable contained quantity with inline error',
      (tester) async {
        await tester.pumpWidget(
          buildTestHost(baseUnit: BaseUnit.gram, activePacks: const []),
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(packSheetNameKey), 'Pack');
        await tester.enterText(find.byKey(packSheetAmountKey), '0.0001');
        await tester.enterText(find.byKey(packSheetPriceKey), '20');
        await tester.tap(find.byKey(packSheetSaveKey));
        await tester.pumpAndSettle();

        expect(find.textContaining('cannot be represented'), findsOneWidget);
      },
    );

    testWidgets('rejects duplicate active pack name case-insensitively', (
      tester,
    ) async {
      final existingPacks = [
        const PackEntry(
          id: 'pack-1',
          name: '5 kg Sack',
          contains: QuantityEntry(amount: '5', unit: QuantityUnit.kilogram),
          price: '200',
          barcode: null,
          isActive: true,
        ),
      ];

      await tester.pumpWidget(
        buildTestHost(baseUnit: BaseUnit.gram, activePacks: existingPacks),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(packSheetNameKey), '5 kg sack');
      await tester.enterText(find.byKey(packSheetAmountKey), '5');
      await tester.enterText(find.byKey(packSheetPriceKey), '210');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.text('A pack with this name already exists'), findsOneWidget);
    });

    testWidgets('rejects duplicate barcode within unsaved active packs', (
      tester,
    ) async {
      final existingPacks = [
        const PackEntry(
          id: 'pack-1',
          name: '5 kg Sack',
          contains: QuantityEntry(amount: '5', unit: QuantityUnit.kilogram),
          price: '200',
          barcode: '8901234567890',
          isActive: true,
        ),
      ];

      await tester.pumpWidget(
        buildTestHost(baseUnit: BaseUnit.gram, activePacks: existingPacks),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(packSheetNameKey), '10 kg Sack');
      await tester.enterText(find.byKey(packSheetAmountKey), '10');
      await tester.enterText(find.byKey(packSheetPriceKey), '380');
      await tester.enterText(find.byKey(packSheetBarcodeKey), '8901234567890');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.text('Barcode is already in use'), findsOneWidget);
    });

    testWidgets('compares barcode identity case-sensitively', (tester) async {
      PackEntry? result;
      const existingPacks = [
        PackEntry(
          id: 'pack-1',
          name: 'Uppercase pack',
          contains: QuantityEntry(amount: '5', unit: QuantityUnit.kilogram),
          price: '200',
          barcode: 'ABC123',
          isActive: true,
        ),
      ];

      await tester.pumpWidget(
        buildTestHost(
          baseUnit: BaseUnit.gram,
          activePacks: existingPacks,
          onResult: (value) => result = value,
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(packSheetNameKey), 'Lowercase pack');
      await tester.enterText(find.byKey(packSheetAmountKey), '10');
      await tester.enterText(find.byKey(packSheetPriceKey), '380');
      await tester.enterText(find.byKey(packSheetBarcodeKey), 'abc123');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(result?.barcode, 'abc123');
    });

    testWidgets('rejects a barcode reserved by the product', (tester) async {
      await tester.pumpWidget(
        buildTestHost(
          baseUnit: BaseUnit.gram,
          activePacks: const [],
          reservedBarcodes: const {'PRODUCT-001'},
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(packSheetNameKey), '5 kg sack');
      await tester.enterText(find.byKey(packSheetAmountKey), '5');
      await tester.enterText(find.byKey(packSheetPriceKey), '200');
      await tester.enterText(find.byKey(packSheetBarcodeKey), ' PRODUCT-001 ');
      await tester.tap(find.byKey(packSheetSaveKey));
      await tester.pumpAndSettle();

      expect(find.text('Barcode is already in use'), findsOneWidget);
    });

    testWidgets(
      'displays consequence copy when pack name and amount are valid',
      (tester) async {
        await tester.pumpWidget(
          buildTestHost(baseUnit: BaseUnit.gram, activePacks: const []),
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(packSheetNameKey), '5 kg bag');
        await tester.enterText(find.byKey(packSheetAmountKey), '5');
        await tester.pumpAndSettle();

        expect(find.text('1 5 kg bag removes 5 kg from stock'), findsOneWidget);
      },
    );

    testWidgets('scanBarcode populates barcode field', (tester) async {
      await tester.pumpWidget(
        buildTestHost(
          baseUnit: BaseUnit.gram,
          activePacks: const [],
          scanBarcode: () async => '8909998887771',
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(packSheetScanBarcodeKey));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(find.byKey(packSheetBarcodeKey))
            .controller!
            .text,
        '8909998887771',
      );
    });

    testWidgets(
      'editing existing pack preserves ID and populates initial values',
      (tester) async {
        const existingPack = PackEntry(
          id: 'pack-existing-42',
          name: 'Packet of 10',
          contains: QuantityEntry(amount: '10', unit: QuantityUnit.item),
          price: '90',
          barcode: '8901112223334',
          isActive: true,
        );

        PackEntry? savedResult;
        await tester.pumpWidget(
          buildTestHost(
            baseUnit: BaseUnit.piece,
            activePacks: [existingPack],
            existing: existingPack,
            onResult: (res) => savedResult = res,
          ),
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<TextFormField>(find.byKey(packSheetNameKey))
              .controller!
              .text,
          'Packet of 10',
        );
        expect(
          tester
              .widget<TextFormField>(find.byKey(packSheetPriceKey))
              .controller!
              .text,
          '90',
        );

        // Edit price
        await tester.enterText(find.byKey(packSheetPriceKey), '95');
        await tester.tap(find.byKey(packSheetSaveKey));
        await tester.pumpAndSettle();

        expect(savedResult, isNotNull);
        expect(savedResult!.id, 'pack-existing-42');
        expect(savedResult!.name, 'Packet of 10');
        expect(savedResult!.price, '95');
        expect(savedResult!.barcode, '8901112223334');
        expect(savedResult!.isActive, isTrue);
      },
    );

    testWidgets(
      'compact phone with 200% text scale and 300px keyboard inset keeps actions reachable',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        await tester.pumpWidget(
          buildTestHost(baseUnit: BaseUnit.gram, activePacks: const []),
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        // Apply simulated keyboard inset
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(() => tester.view.resetViewInsets());
        await tester.pumpAndSettle();

        // Ensure Save button is visible and reachable via scrolling
        await tester.scrollUntilVisible(
          find.byKey(packSheetSaveKey),
          100,
          scrollable: find.byType(Scrollable).last,
        );

        expect(find.byKey(packSheetSaveKey), findsOneWidget);
      },
    );
  });
}
