import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/change_barcode_dialog.dart';
import 'package:unknown/features/inventory/presentation/product_form/fixed_pack_sheet.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

void main() {
  late AppDatabase database;
  late DriftProductRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftProductRepository(database);
  });

  tearDown(() => database.close());

  testWidgets('a saved default pack barcode changes only deliberately', (
    tester,
  ) async {
    final sack = await repository.createProduct(
      const ProductDraft(
        name: 'Rice Sack',
        barcode: 'rice-code',
        costPricePaise: 100000,
        costBasisBaseQuantity: 25000,
        defaultSellingPricePaise: 135000,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 50000,
        sellingOptions: [
          SellingOptionDraft(
            label: '25 kg sack',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 135000,
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
            barcode: 'sack-old',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(home: ProductFormPage(product: sack)),
      ),
    );
    await tester.pumpAndSettle();
    final next = find.widgetWithText(FilledButton, 'Next: Selling options');
    if (next.evaluate().isNotEmpty) {
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('default-pack-barcode')),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('default-pack-barcode')),
        matching: find.byType(TextField),
      ),
    );
    expect(field.readOnly, isTrue);

    await tester.tap(find.byKey(packSheetChangeBarcodeKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(changeBarcodeInputKey), 'sack-new');
    await tester.pump();
    await tester.tap(find.byKey(confirmChangeBarcodeKey));
    await tester.pumpAndSettle();

    final stored = (await repository.getById(sack.id))!;
    expect(stored.sellingOptions.single.barcode, 'sack-new');
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('default-pack-barcode')),
          )
          .controller!
          .text,
      'sack-new',
    );
  });
}
