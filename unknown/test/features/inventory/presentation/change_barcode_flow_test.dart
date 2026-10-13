import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/change_barcode_dialog.dart';
import 'package:unknown/features/inventory/presentation/product_form/fixed_pack_sheet.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

import '../../../support/compact_device.dart';

/// Real Drift repository, with hooks for the barcode change.
final class _Repo implements ProductRepository {
  _Repo(this.inner);

  final DriftProductRepository inner;
  final List<String> changeKeys = [];
  final List<int> changeVersions = [];
  AppException? changeError;
  final List<Product> updated = [];

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) async {
    changeKeys.add(idempotencyKey);
    changeVersions.add(product.version);
    if (changeError case final error?) throw error;
    return inner.changeBarcode(
      product,
      sellingOptionId: sellingOptionId,
      code: code,
      idempotencyKey: idempotencyKey,
    );
  }

  @override
  Future<Product> updateProduct(
    Product product, {
    String? idempotencyKey,
  }) async {
    updated.add(product);
    return inner.updateProduct(product, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Product?> getById(String id) => inner.getById(id);

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) => inner.listProducts(
    query: query,
    limit: limit,
    offset: offset,
    status: status,
  );

  @override
  Future<BarcodeResolution> resolveBarcode(String code) =>
      inner.resolveBarcode(code);

  @override
  Future<Product?> findByBarcode(String barcode) =>
      inner.findByBarcode(barcode);

  @override
  Future<Product> createProduct(ProductDraft draft, {String? idempotencyKey}) =>
      inner.createProduct(draft, idempotencyKey: idempotencyKey);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProductDraft _pie({String? barcode = 'old-code', String? boxBarcode}) {
  return ProductDraft(
    name: 'Choco Pie',
    barcode: barcode,
    costPricePaise: 1000,
    costBasisBaseQuantity: 1,
    defaultSellingPricePaise: 1500,
    baseUnit: BaseUnit.piece,
    openingStockBaseQuantity: 24,
    sellingOptions: [
      const SellingOptionDraft(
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
        barcode: boxBarcode,
      ),
    ],
  );
}

void main() {
  late AppDatabase database;
  late DriftProductRepository drift;
  late _Repo repo;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    drift = DriftProductRepository(database);
    repo = _Repo(drift);
  });

  tearDown(() => database.close());

  Future<void> open(WidgetTester tester, Product product) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(home: ProductFormPage(product: product)),
      ),
    );
    await tester.pumpAndSettle();
  }

  TextFormField barcodeField(WidgetTester tester) =>
      tester.widget<TextFormField>(find.byKey(productBarcodeKey));

  group('product barcode on the form', () {
    testWidgets('a saved barcode is read-only and offers Change', (
      tester,
    ) async {
      final pie = await drift.createProduct(_pie());
      await open(tester, pie);

      expect(barcodeField(tester).controller!.text, 'old-code');
      expect(barcodeField(tester).enabled, isTrue);
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(productBarcodeKey),
          matching: find.byType(TextField),
        ),
      );
      expect(field.readOnly, isTrue);
      expect(find.byKey(changeProductBarcodeKey), findsOneWidget);
      expect(
        find.byKey(const ValueKey('scan-product-barcode-button')),
        findsNothing,
      );
    });

    testWidgets('a product with no barcode still lets you enter one', (
      tester,
    ) async {
      final pie = await drift.createProduct(_pie(barcode: null));
      await open(tester, pie);

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(productBarcodeKey),
          matching: find.byType(TextField),
        ),
      );
      expect(field.readOnly, isFalse);
      expect(find.byKey(changeProductBarcodeKey), findsNothing);
      expect(
        find.byKey(const ValueKey('scan-product-barcode-button')),
        findsOneWidget,
      );
    });

    testWidgets('cancelling the dialog changes nothing', (tester) async {
      final pie = await drift.createProduct(_pie());
      await open(tester, pie);

      await tester.tap(find.byKey(changeProductBarcodeKey));
      await tester.pumpAndSettle();
      expect(find.text('Change barcode'), findsWidgets);
      expect(find.textContaining('old-code'), findsWidgets);
      await tester.enterText(find.byKey(changeBarcodeInputKey), 'new-code');
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(repo.changeKeys, isEmpty);
      expect((await drift.getById(pie.id))!.barcode, 'old-code');
    });

    testWidgets('confirming replaces the code and the form carries on', (
      tester,
    ) async {
      final pie = await drift.createProduct(_pie());
      await open(tester, pie);

      await tester.tap(find.byKey(changeProductBarcodeKey));
      await tester.pumpAndSettle();
      // The consequence is spelled out before anything is changed.
      expect(
        find.textContaining('will stop identifying "Choco Pie"'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(changeBarcodeInputKey), 'new-code');
      await tester.pump();
      await tester.tap(find.byKey(confirmChangeBarcodeKey));
      await tester.pumpAndSettle();

      expect((await drift.getById(pie.id))!.barcode, 'new-code');
      expect(barcodeField(tester).controller!.text, 'new-code');
      expect(repo.changeKeys, hasLength(1));
      expect(
        await drift.resolveBarcode('old-code'),
        isA<UnknownBarcodeResolution>(),
      );
    });

    testWidgets('a code owned by another product is refused', (tester) async {
      await drift.createProduct(
        _pie(barcode: 'taken-code').copyDraftName('Other'),
      );
      final pie = await drift.createProduct(_pie());
      await open(tester, pie);

      await tester.tap(find.byKey(changeProductBarcodeKey));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(changeBarcodeInputKey), 'taken-code');
      await tester.pump();
      await tester.tap(find.byKey(confirmChangeBarcodeKey));
      await tester.pumpAndSettle();

      expect(find.textContaining('already in use'), findsOneWidget);
      expect((await drift.getById(pie.id))!.barcode, 'old-code');
      expect(barcodeField(tester).controller!.text, 'old-code');
    });

    testWidgets('a stale version asks for a review and changes nothing', (
      tester,
    ) async {
      final pie = await drift.createProduct(_pie());
      repo.changeError = const VersionConflictException('stale');
      await open(tester, pie);

      await tester.tap(find.byKey(changeProductBarcodeKey));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(changeBarcodeInputKey), 'new-code');
      await tester.pump();
      await tester.tap(find.byKey(confirmChangeBarcodeKey));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('changed since you opened it'),
        findsOneWidget,
      );
      expect((await drift.getById(pie.id))!.barcode, 'old-code');
    });

    testWidgets('an uncertain network result retries with the same key', (
      tester,
    ) async {
      final pie = await drift.createProduct(_pie());
      repo.changeError = const NetworkUnavailableException('No connection');
      await open(tester, pie);

      Future<void> attempt() async {
        await tester.tap(find.byKey(changeProductBarcodeKey));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(changeBarcodeInputKey), 'new-code');
        await tester.pump();
        await tester.tap(find.byKey(confirmChangeBarcodeKey));
        await tester.pumpAndSettle();
      }

      await attempt();
      expect((await drift.getById(pie.id))!.barcode, 'old-code');
      repo.changeError = null;
      await attempt();

      expect(repo.changeKeys, hasLength(2));
      expect(repo.changeKeys[0], repo.changeKeys[1]);
      expect((await drift.getById(pie.id))!.barcode, 'new-code');
    });

    testWidgets('the barcode can be removed deliberately', (tester) async {
      final pie = await drift.createProduct(_pie());
      await open(tester, pie);

      await tester.tap(find.byKey(changeProductBarcodeKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(clearBarcodeKey));
      await tester.pumpAndSettle();

      expect((await drift.getById(pie.id))!.barcode, isNull);
      expect(barcodeField(tester).controller!.text, isEmpty);
      expect(find.byKey(changeProductBarcodeKey), findsNothing);
    });

    testWidgets('the dialog fits 360 x 640 at 200% text', (tester) async {
      final pie = await drift.createProduct(_pie());
      await pumpCompactDevice(
        tester,
        ProviderScope(
          overrides: [productRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(home: ProductFormPage(product: pie)),
        ),
      );

      await tester.tap(find.byKey(changeProductBarcodeKey));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(confirmChangeBarcodeKey), findsOneWidget);
    });
  });

  group('pack barcode in its sheet', () {
    testWidgets('a saved pack barcode is read-only with a Change action', (
      tester,
    ) async {
      final pie = await drift.createProduct(_pie(boxBarcode: 'box-old'));
      final box = pie.sellingOptions.firstWhere((o) => o.label == 'Box of 12');
      var calls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FixedPackSheet(
              baseUnit: BaseUnit.piece,
              activePacks: const [],
              existing: PackEntry(
                id: box.id,
                name: 'Box of 12',
                contains: const QuantityEntry(
                  amount: '12',
                  unit: QuantityUnit.item,
                ),
                price: '160',
                barcode: 'box-old',
                isActive: true,
              ),
              changeBarcode: (pack) async {
                calls++;
                return 'box-new';
              },
            ),
          ),
        ),
      );

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(packSheetBarcodeKey),
          matching: find.byType(TextField),
        ),
      );
      expect(field.readOnly, isTrue);
      await tester.tap(find.byKey(packSheetChangeBarcodeKey));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(
        tester
            .widget<TextFormField>(find.byKey(packSheetBarcodeKey))
            .controller!
            .text,
        'box-new',
      );
    });
  });
}

extension on ProductDraft {
  ProductDraft copyDraftName(String name) => ProductDraft(
    name: name,
    barcode: barcode,
    costPricePaise: costPricePaise,
    costBasisBaseQuantity: costBasisBaseQuantity,
    defaultSellingPricePaise: defaultSellingPricePaise,
    baseUnit: baseUnit,
    openingStockBaseQuantity: openingStockBaseQuantity,
    sellingOptions: sellingOptions,
  );
}
