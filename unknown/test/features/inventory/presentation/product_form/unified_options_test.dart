import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/product_form_mapper.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

SellingOption _opt({
  required String id,
  required String label,
  required int units,
  required int price,
  required int priced,
  required SellingOptionKind kind,
  int sort = 0,
  bool active = true,
  String? barcode,
}) => SellingOption(
  id: id,
  productId: 'p',
  label: label,
  baseUnitsPerInputUnit: units,
  pricePaise: price,
  pricedBaseQuantity: priced,
  sortOrder: sort,
  kind: kind,
  isActive: active,
  barcode: barcode,
);

Product _product(
  BaseUnit unit,
  List<SellingOption> active, [
  List<SellingOption> retired = const [],
]) => Product(
  id: 'p',
  name: 'Rice',
  costPricePaise: 4000,
  costBasisBaseQuantity: unit == BaseUnit.piece ? 1 : 1000,
  defaultSellingPricePaise: 6000,
  baseUnit: unit,
  stockBaseQuantity: 100000,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  sellingOptions: active,
  retiredSellingOptions: retired,
);

final _loose = _opt(
  id: 'loose',
  label: 'Loose per kg',
  units: 1,
  price: 6000,
  priced: 1000,
  kind: SellingOptionKind.measured,
);
final _sack = _opt(
  id: 'sack',
  label: '25 kg sack',
  units: 25000,
  price: 135000,
  priced: 25000,
  kind: SellingOptionKind.fixed,
  sort: 1,
  barcode: 'sack-code',
);

/// The form scrolls vertically; other scrollables (chip rows) must not be
/// mistaken for it.
final _verticalScrollable = find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;

void main() {
  group('form state keeps every option as what it is', () {
    test(
      'a piece product whose first active option is a box is not an item',
      () {
        final box = _opt(
          id: 'box',
          label: 'Box of 12',
          units: 12,
          price: 16000,
          priced: 12,
          kind: SellingOptionKind.fixed,
        );
        final state = ProductFormState.fromProduct(
          _product(BaseUnit.piece, [box]),
        );

        expect(state.saleMode, DefaultSaleMode.fixedPackOnly);
        final input = productFormStateToInput(state);
        final sent = input.sellingOptions.single;
        expect(sent.id, 'box');
        expect(sent.baseUnitsPerInputUnit, 12);
        expect(sent.pricedBaseQuantity, 12);
        expect(sent.kind, SellingOptionKind.fixed);
      },
    );

    test('switching the default off promotes the next option', () {
      final state = ProductFormState.fromProduct(
        _product(BaseUnit.gram, [_loose, _sack]),
      );
      expect(state.canSwitchOffDefault, isTrue);

      final next = state.switchDefaultOff()!;

      expect(next.saleMode, DefaultSaleMode.fixedPackOnly);
      expect(next.defaultPack!.id, 'sack');
      expect(next.activePacks, isEmpty);
      final off = next.retiredPacks.single;
      expect(off.id, 'loose');
      expect(off.source!.kind, SellingOptionKind.measured);

      final input = productFormStateToInput(next);
      expect(input.sellingOptions.map((o) => o.id), ['sack']);
      final sentOff = input.retiredSellingOptions.single;
      expect(sentOff.id, 'loose');
      expect(sentOff.kind, SellingOptionKind.measured);
      expect(sentOff.baseUnitsPerInputUnit, 1);
      expect(sentOff.pricedBaseQuantity, 1000);
      expect(sentOff.isActive, isFalse);
    });

    test('the only active option cannot be switched off', () {
      final state = ProductFormState.fromProduct(
        _product(BaseUnit.gram, [_loose]),
      );

      expect(state.canSwitchOffDefault, isFalse);
      expect(state.switchDefaultOff(), isNull);
    });

    test('an inactive measured option comes back measured, same basis', () {
      final off = _loose.copyWith(isActive: false);
      final state = ProductFormState.fromProduct(
        _product(BaseUnit.gram, [_sack], [off]),
      );
      final pack = state.retiredPacks.single;

      final restored = state.copyWith(
        activePacks: [...state.activePacks, pack.copyWith(isActive: true)],
        retiredPacks: const [],
      );
      final input = productFormStateToInput(restored);

      expect(input.sellingOptions.map((o) => o.id), ['sack', 'loose']);
      final loose = input.sellingOptions.last;
      expect(loose.kind, SellingOptionKind.measured);
      expect(loose.baseUnitsPerInputUnit, 1);
      expect(loose.pricedBaseQuantity, 1000);
      expect(loose.price, '60');
      expect(loose.barcode, isNull);
    });
  });

  group('full form', () {
    late AppDatabase database;
    late DriftProductRepository repository;

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      repository = DriftProductRepository(database);
    });

    tearDown(() => database.close());

    Future<Product> create() => repository.createProduct(
      const ProductDraft(
        name: 'Basmati Rice',
        costPricePaise: 4000,
        costBasisBaseQuantity: 1000,
        defaultSellingPricePaise: 6000,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 100000,
        sellingOptions: [
          SellingOptionDraft(
            label: 'Loose per kg',
            baseUnitsPerInputUnit: 1,
            pricePaise: 6000,
            pricedBaseQuantity: 1000,
            kind: SellingOptionKind.measured,
          ),
          SellingOptionDraft(
            label: '25 kg sack',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 135000,
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
            barcode: 'sack-code',
          ),
        ],
      ),
    );

    Future<void> open(WidgetTester tester, Product product) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [productRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(home: ProductFormPage(product: product)),
        ),
      );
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
        scrollable: _verticalScrollable,
      );
      await tester.tap(find.byKey(saveProductKey));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'loose per kg can be switched off and back on without changing what it is',
      (tester) async {
        final rice = await create();
        final loose = rice.sellingOptions.firstWhere(
          (o) => o.label == 'Loose per kg',
        );
        await open(tester, rice);

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('default-option-switch')),
          300,
          scrollable: _verticalScrollable,
        );
        await tester.tap(find.byKey(const ValueKey('default-option-switch')));
        await tester.pumpAndSettle();
        await save(tester);

        final off = (await repository.getById(rice.id))!;
        final stored = off.retiredSellingOptions.single;
        expect(stored.id, loose.id);
        expect(stored.isActive, isFalse);
        expect(stored.kind, SellingOptionKind.measured);
        expect(stored.baseUnitsPerInputUnit, 1);
        expect(stored.pricedBaseQuantity, 1000);
        expect(stored.pricePaise, 6000);
        expect(off.sellingOptions.single.label, '25 kg sack');
        expect(off.sellingOptions.single.barcode, 'sack-code');

        // Reopen and turn it back on.
        await tester.pumpWidget(const SizedBox());
        await open(tester, off);
        await tester.scrollUntilVisible(
          find.text('Not currently sold'),
          300,
          scrollable: _verticalScrollable,
        );
        await tester.tap(find.text('Not currently sold'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('pack-restore-switch-0')));
        await tester.pumpAndSettle();
        await save(tester);

        final back = (await repository.getById(rice.id))!;
        expect(back.retiredSellingOptions, isEmpty);
        final again = back.sellingOptions.firstWhere((o) => o.id == loose.id);
        expect(again.kind, SellingOptionKind.measured);
        expect(again.baseUnitsPerInputUnit, 1);
        expect(again.pricedBaseQuantity, 1000);
        expect(again.pricePaise, 6000);
        expect(again.isActive, isTrue);
      },
    );

    testWidgets('a lone option offers no switch', (tester) async {
      final solo = await repository.createProduct(
        const ProductDraft(
          name: 'Loose Tea',
          costPricePaise: 100,
          costBasisBaseQuantity: 1000,
          defaultSellingPricePaise: 6000,
          baseUnit: BaseUnit.gram,
          sellingOptions: [
            SellingOptionDraft(
              label: 'Loose per kg',
              baseUnitsPerInputUnit: 1,
              pricePaise: 6000,
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
            ),
          ],
        ),
      );
      await open(tester, solo);

      expect(find.byKey(const ValueKey('default-option-switch')), findsNothing);
    });

    testWidgets('an inactive measured option offers no edit action', (
      tester,
    ) async {
      final rice = await create();
      final loose = rice.sellingOptions.firstWhere(
        (o) => o.label == 'Loose per kg',
      );
      final sack = rice.sellingOptions.firstWhere(
        (o) => o.label == '25 kg sack',
      );
      final off = await repository.updateProduct(
        rice.copyWith(
          sellingOptions: [sack],
          retiredSellingOptions: [loose.copyWith(isActive: false)],
        ),
      );
      await open(tester, off);

      await tester.scrollUntilVisible(
        find.text('Not currently sold'),
        300,
        scrollable: _verticalScrollable,
      );
      await tester.tap(find.text('Not currently sold'));
      await tester.pumpAndSettle();

      expect(find.text('Loose per kg'), findsOneWidget);
      expect(find.textContaining('per 1 kg'), findsOneWidget);
      expect(find.byKey(const ValueKey('edit-option-0')), findsNothing);
    });
  });
}
