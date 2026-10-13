import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/storage/product_image_store.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/application/product_form_mapper.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

ProductDraft _pie() => const ProductDraft(
  name: 'Choco Pie',
  barcode: 'pie-code',
  costPricePaise: 1000,
  costBasisBaseQuantity: 1,
  defaultSellingPricePaise: 1500,
  baseUnit: BaseUnit.piece,
  openingStockBaseQuantity: 24,
  sellingOptions: [
    SellingOptionDraft(
      label: 'Single pie',
      baseUnitsPerInputUnit: 1,
      pricePaise: 1500,
      pricedBaseQuantity: 1,
      kind: SellingOptionKind.fixed,
    ),
    SellingOptionDraft(
      label: 'Box of 12',
      baseUnitsPerInputUnit: 12,
      pricePaise: 16000,
      pricedBaseQuantity: 12,
      kind: SellingOptionKind.fixed,
      barcode: 'box-code',
    ),
  ],
);

void main() {
  late AppDatabase database;
  late DriftProductRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftProductRepository(database);
  });

  tearDown(() => database.close());

  group('mapping', () {
    test('inactive options travel with the form as explicitly off', () async {
      final created = await repository.createProduct(_pie());
      final box = created.sellingOptions.firstWhere(
        (o) => o.label == 'Box of 12',
      );
      final single = created.sellingOptions.firstWhere(
        (o) => o.label == 'Single pie',
      );
      final product = created.copyWith(
        sellingOptions: [single],
        retiredSellingOptions: [box.copyWith(isActive: false)],
      );

      final input = productFormStateToInput(
        ProductFormState.fromProduct(product),
      );

      expect(input.sellingOptions.every((o) => o.isActive), isTrue);
      final off = input.retiredSellingOptions.single;
      expect(off.id, box.id);
      expect(off.isActive, isFalse);
      expect(off.barcode, 'box-code');
      expect(off.baseUnitsPerInputUnit, 12);
    });

    test('toggling an option changes the mutation identity', () async {
      final created = await repository.createProduct(_pie());
      final box = created.sellingOptions.firstWhere(
        (o) => o.label == 'Box of 12',
      );
      final single = created.sellingOptions.firstWhere(
        (o) => o.label == 'Single pie',
      );
      final controller = InventoryController(
        repository: repository,
        imageStore: ProductImageStore(),
        invalidateProducts: () {},
      );
      final on = productFormStateToInput(ProductFormState.fromProduct(created));
      final off = productFormStateToInput(
        ProductFormState.fromProduct(
          created.copyWith(
            sellingOptions: [single],
            retiredSellingOptions: [box.copyWith(isActive: false)],
          ),
        ),
      );

      expect(
        controller.productMutationIdentity(input: on, existing: created),
        isNot(
          controller.productMutationIdentity(input: off, existing: created),
        ),
      );
    });
  });

  group('safety net in the controller', () {
    test(
      'an active measured option handed back as fixed stays measured',
      () async {
        final created = await repository.createProduct(
          const ProductDraft(
            name: 'Loose Tea',
            costPricePaise: 4000,
            costBasisBaseQuantity: 1000,
            defaultSellingPricePaise: 6000,
            baseUnit: BaseUnit.gram,
            openingStockBaseQuantity: 5000,
            sellingOptions: [
              SellingOptionDraft(
                label: 'kg',
                baseUnitsPerInputUnit: 1,
                pricePaise: 6000,
                pricedBaseQuantity: 1000,
                kind: SellingOptionKind.measured,
              ),
            ],
          ),
        );
        final kg = created.sellingOptions.single;
        final controller = InventoryController(
          repository: repository,
          imageStore: ProductImageStore(),
          invalidateProducts: () {},
        );

        // What a form that cannot draw "per kg" would hand back: a fixed pack.
        await controller.updateProduct(
          existing: created,
          input: ProductFormInput(
            name: 'Loose Tea',
            barcode: '',
            category: '',
            costPrice: '40',
            costBasisBaseQuantity: 1000,
            defaultSellingPrice: '65',
            baseUnit: BaseUnit.gram,
            sellingOptions: [
              SellingOptionInput(
                id: kg.id,
                label: 'kg',
                baseUnitsPerInputUnit: 1000,
                price: '65',
                pricedBaseQuantity: 1000,
                kind: SellingOptionKind.fixed,
              ),
            ],
          ),
        );

        final after = (await repository.getById(created.id))!
            .sellingOptions
            .single;
        expect(after.kind, SellingOptionKind.measured);
        expect(after.baseUnitsPerInputUnit, 1);
        expect(after.pricedBaseQuantity, 1000);
        expect(after.pricePaise, 6500);
      },
    );
  });

  group('options the form cannot represent', () {
    test('saving never rewrites an inactive measured option', () async {
      final created = await repository.createProduct(
        const ProductDraft(
          name: 'Loose Tea',
          costPricePaise: 4000,
          costBasisBaseQuantity: 1000,
          defaultSellingPricePaise: 6000,
          baseUnit: BaseUnit.gram,
          openingStockBaseQuantity: 5000,
          sellingOptions: [
            SellingOptionDraft(
              label: 'kg',
              baseUnitsPerInputUnit: 1,
              pricePaise: 6000,
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
            ),
            SellingOptionDraft(
              label: 'Per 100 g',
              baseUnitsPerInputUnit: 1,
              pricePaise: 800,
              pricedBaseQuantity: 100,
              kind: SellingOptionKind.measured,
            ),
          ],
        ),
      );
      final kg = created.sellingOptions.firstWhere((o) => o.label == 'kg');
      final per100 = created.sellingOptions.firstWhere(
        (o) => o.label == 'Per 100 g',
      );
      final stored = await repository.updateProduct(
        created.copyWith(
          sellingOptions: [kg],
          retiredSellingOptions: [per100.copyWith(isActive: false)],
        ),
      );
      final controller = InventoryController(
        repository: repository,
        imageStore: ProductImageStore(),
        invalidateProducts: () {},
      );

      await controller.updateProduct(
        existing: stored,
        input: productFormStateToInput(ProductFormState.fromProduct(stored)),
      );

      final after = (await repository.getById(created.id))!;
      final kept = after.retiredSellingOptions.single;
      expect(kept.id, per100.id);
      expect(kept.isActive, isFalse);
      expect(kept.kind, SellingOptionKind.measured);
      expect(kept.baseUnitsPerInputUnit, 1);
      expect(kept.pricePaise, 800);
      expect(kept.pricedBaseQuantity, 100);
    });
  });

  group('saving from the form', () {
    Future<void> openForm(WidgetTester tester, Product product) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [productRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => Navigator.of(context).push<Product>(
                  MaterialPageRoute(
                    builder: (_) => ProductFormPage(product: product),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final next = find.widgetWithText(FilledButton, 'Continue');
      if (next.evaluate().isNotEmpty) {
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
      }
    }

    Future<void> save(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(saveProductKey),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(saveProductKey));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'turning a pack off and saving keeps it, off, with its barcode',
      (tester) async {
        final created = await repository.createProduct(_pie());
        await openForm(tester, created);

        await tester.tap(find.byKey(const ValueKey('pack-active-switch-0')));
        await tester.pumpAndSettle();
        await save(tester);

        final stored = (await repository.getById(created.id))!;
        expect(stored.isActive, isTrue);
        final box = stored.retiredSellingOptions.single;
        expect(box.label, 'Box of 12');
        expect(box.isActive, isFalse);
        expect(box.barcode, 'box-code');
        expect(stored.sellingOptions, hasLength(1));
      },
    );

    testWidgets('an inactive pack can be turned back on and saved', (
      tester,
    ) async {
      final created = await repository.createProduct(_pie());
      final box = created.sellingOptions.firstWhere(
        (o) => o.label == 'Box of 12',
      );
      final single = created.sellingOptions.firstWhere(
        (o) => o.label == 'Single pie',
      );
      final off = await repository.updateProduct(
        created.copyWith(
          sellingOptions: [single],
          retiredSellingOptions: [box.copyWith(isActive: false)],
        ),
      );
      await openForm(tester, off);

      await tester.scrollUntilVisible(
        find.text('Not currently sold'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Not currently sold'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pack-restore-switch-0')));
      await tester.pumpAndSettle();
      await save(tester);

      final stored = (await repository.getById(created.id))!;
      expect(stored.retiredSellingOptions, isEmpty);
      final back = stored.sellingOptions.firstWhere(
        (o) => o.label == 'Box of 12',
      );
      expect(back.id, box.id);
      expect(back.isActive, isTrue);
      expect(back.barcode, 'box-code');
    });
  });
}
