import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inactive_products_page.dart';
import 'package:unknown/features/inventory/presentation/inventory_page.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/inventory/presentation/receive_stock_page.dart';
import 'package:unknown/features/scanner/data/camera_disclosure_preferences.dart';

import '../../../support/compact_device.dart';

/// These flows exercise scan routing on an install that has already seen the
/// one-time camera disclosure.
class _AcknowledgedCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => true;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {}
}

const _emitScanKey = ValueKey('emit-scan');

class _SessionController extends SessionController {
  _SessionController(this._state);
  final SessionState _state;
  @override
  SessionState build() => _state;
}

SessionState _session({Set<String>? permissions, bool isOwner = true}) =>
    SessionReady(
      user: UserProfile(
        id: 'u-1',
        firebaseUid: 'fb-1',
        phoneNumber: '+919800000000',
        displayName: 'Owner',
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 's-1',
        storeName: 'Store',
        isOwner: isOwner,
        roles: const {},
        permissions:
            permissions ??
            const {
              'store.read',
              'catalog.read',
              'catalog.write',
              'inventory.read',
              'inventory.adjust',
            },
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
      allStores: const [],
    );

Widget _app(
  ProductRepository repository,
  Widget home, {
  String scanCode = '',
  SessionState? session,
}) {
  return ProviderScope(
    overrides: [
      productRepositoryProvider.overrideWithValue(repository),
      cameraDisclosurePreferencesProvider.overrideWithValue(
        _AcknowledgedCameraDisclosurePreferences(),
      ),
      sessionControllerProvider.overrideWith(
        () => _SessionController(session ?? _session()),
      ),
      inventoryScannerBuilderProvider.overrideWithValue(
        (onDetected) => FilledButton(
          key: _emitScanKey,
          onPressed: () => onDetected(scanCode),
          child: const Text('Emit scan'),
        ),
      ),
    ],
    child: MaterialApp(home: Scaffold(body: home)),
  );
}

ProductDraft _pie({String barcode = 'pie-code', String? boxBarcode}) {
  return ProductDraft(
    name: 'Choco Pie',
    barcode: barcode,
    costPricePaise: 1000,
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

/// Forwards to a real repository but lets a test fail restores.
final class _FlakyRestoreRepository implements ProductRepository {
  _FlakyRestoreRepository(this.inner);

  final ProductRepository inner;
  final List<String> restoreKeys = [];
  final List<int> restoreVersions = [];
  AppException? restoreError;
  Future<void> Function()? beforeRestore;

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    restoreKeys.add(idempotencyKey);
    restoreVersions.add(product.version);
    if (beforeRestore != null) await beforeRestore!();
    if (restoreError case final error?) throw error;
    return inner.restoreProduct(product, idempotencyKey: idempotencyKey);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName;
    final named = invocation.namedArguments;
    final positional = invocation.positionalArguments;
    final mirror = inner as dynamic;
    return switch (name) {
      #listProducts => mirror.listProducts(
        query: named[#query] ?? '',
        limit: named[#limit] ?? 50,
        offset: named[#offset] ?? 0,
        status: named[#status] ?? ProductListStatus.active,
      ),
      #getById => mirror.getById(positional[0]),
      #resolveBarcode => mirror.resolveBarcode(positional[0]),
      #deactivateProduct => mirror.deactivateProduct(
        positional[0],
        idempotencyKey: named[#idempotencyKey],
      ),
      #permanentlyDeleteUnusedProduct => mirror.permanentlyDeleteUnusedProduct(
        positional[0],
        idempotencyKey: named[#idempotencyKey],
      ),
      #watchProducts => mirror.watchProducts(query: named[#query] ?? ''),
      _ => super.noSuchMethod(invocation),
    };
  }
}

void main() {
  late AppDatabase database;
  late DriftProductRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftProductRepository(database);
  });

  tearDown(() => database.close());

  group('deactivating from the product form', () {
    testWidgets('confirming makes the product inactive and closes the page', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie());
      await tester.pumpWidget(_app(repository, ProductFormPage(product: pie)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('deactivate-product-button')));
      await tester.pumpAndSettle();

      expect(find.text('Stop carrying product?'), findsOneWidget);
      expect(
        find.textContaining(
          '"Choco Pie" will be hidden from Inventory and Billing',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Make inactive'));
      await tester.pumpAndSettle();

      final stored = (await repository.getById(pie.id))!;
      expect(stored.isActive, isFalse);
      expect(stored.stockBaseQuantity, 24);
      expect(find.byType(ProductFormPage), findsNothing);
    });

    testWidgets('cancelling changes nothing', (tester) async {
      final pie = await repository.createProduct(_pie());
      await tester.pumpWidget(_app(repository, ProductFormPage(product: pie)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('deactivate-product-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect((await repository.getById(pie.id))!.isActive, isTrue);
      expect(find.byType(ProductFormPage), findsOneWidget);
    });
  });

  group('two-level removal choices from product form', () {
    testWidgets('primary action in removal dialog is Make inactive', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie());
      await tester.pumpWidget(_app(repository, ProductFormPage(product: pie)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('deactivate-product-button')));
      await tester.pumpAndSettle();

      expect(find.text('Stop carrying product?'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Make inactive'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextButton, 'Delete permanently'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Make inactive'));
      await tester.pumpAndSettle();

      final stored = (await repository.getById(pie.id))!;
      expect(stored.isActive, isFalse);
      expect(find.byType(ProductFormPage), findsNothing);
    });

    testWidgets(
      'Delete permanently is visually secondary and requires explicit second confirmation',
      (tester) async {
        final pie = await repository.createProduct(_pie());
        await tester.pumpWidget(
          _app(repository, ProductFormPage(product: pie)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('deactivate-product-button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(TextButton, 'Delete permanently'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Only products that have never been stocked or billed can be permanently deleted',
          ),
          findsOneWidget,
        );

        // Cancel on the second dialog changes nothing
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();

        expect((await repository.getById(pie.id))!.isActive, isTrue);
        expect(find.byType(ProductFormPage), findsOneWidget);
      },
    );

    testWidgets(
      'product_not_deletable leaves the product visible and offers Make inactive',
      (tester) async {
        final pie = await repository.createProduct(_pie());
        await tester.pumpWidget(
          _app(repository, ProductFormPage(product: pie)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('deactivate-product-button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(TextButton, 'Delete permanently'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, 'Delete permanently'),
        );
        await tester.pumpAndSettle();

        // Product cannot be deleted because pie has stock (24) and ledger transactions.
        // Form stays visible
        expect(find.byType(ProductFormPage), findsOneWidget);
        expect(find.text('This product still has stock.'), findsOneWidget);
        expect(
          find.text('Stock movements have already been recorded.'),
          findsOneWidget,
        );
        // Offers Make inactive in the error dialog
        expect(
          find.widgetWithText(FilledButton, 'Make inactive'),
          findsOneWidget,
        );

        // Accepting the offer makes the product inactive and closes form
        await tester.tap(find.widgetWithText(FilledButton, 'Make inactive'));
        await tester.pumpAndSettle();

        final stored = (await repository.getById(pie.id))!;
        expect(stored.isActive, isFalse);
        expect(find.byType(ProductFormPage), findsNothing);
      },
    );

    testWidgets(
      'success permanently deletes product and removes from local state',
      (tester) async {
        final unused = await repository.createProduct(
          ProductDraft(
            name: 'Accidental Item',
            barcode: 'unused-barcode',
            costPricePaise: 100,
            defaultSellingPricePaise: 200,
            baseUnit: BaseUnit.piece,
            openingStockBaseQuantity: 0,
            sellingOptions: const [
              SellingOptionDraft(
                label: '1 pc',
                baseUnitsPerInputUnit: 1,
                pricePaise: 200,
                pricedBaseQuantity: 1,
                kind: SellingOptionKind.fixed,
              ),
            ],
          ),
        );
        await tester.pumpWidget(
          _app(repository, ProductFormPage(product: unused)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('deactivate-product-button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(TextButton, 'Delete permanently'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, 'Delete permanently'),
        );
        await tester.pumpAndSettle();

        // Form closed
        expect(find.byType(ProductFormPage), findsNothing);
        // Product gone from repository
        expect(await repository.getById(unused.id), isNull);
      },
    );
  });

  group('inactive products view', () {
    testWidgets('lists only inactive products and restores one', (
      tester,
    ) async {
      final kept = await repository.createProduct(_pie(barcode: 'kept'));
      final dropped = await repository.createProduct(
        ProductDraft(
          name: 'Old Gum',
          barcode: 'gum',
          costPricePaise: 100,
          defaultSellingPricePaise: 200,
          baseUnit: BaseUnit.piece,
          sellingOptions: const [
            SellingOptionDraft(
              label: '1 pc',
              baseUnitsPerInputUnit: 1,
              pricePaise: 200,
              pricedBaseQuantity: 1,
              kind: SellingOptionKind.fixed,
            ),
          ],
        ),
      );
      await repository.deactivateProduct(dropped, idempotencyKey: 'off');
      await tester.pumpWidget(_app(repository, const InactiveProductsPage()));
      await tester.pumpAndSettle();

      expect(find.text('Old Gum'), findsOneWidget);
      expect(find.text(kept.name), findsNothing);

      await tester.tap(find.byKey(ValueKey('restore-product-${dropped.id}')));
      await tester.pumpAndSettle();
      expect(
        find.text('This product is inactive. Restore it?'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Restore product'));
      await tester.pumpAndSettle();

      expect((await repository.getById(dropped.id))!.isActive, isTrue);
      expect(find.text('Old Gum'), findsNothing);
      expect(find.textContaining('No inactive products'), findsOneWidget);
    });

    testWidgets('inventory page opens the inactive products view', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie());
      await repository.deactivateProduct(pie, idempotencyKey: 'off');
      await tester.pumpWidget(_app(repository, const InventoryPage()));
      await tester.pumpAndSettle();
      expect(find.text('Choco Pie'), findsNothing);

      await tester.tap(find.byKey(inactiveProductsButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(InactiveProductsPage), findsOneWidget);
      expect(find.text('Choco Pie'), findsOneWidget);
    });

    testWidgets('read-only staff see the list but cannot restore', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie());
      await repository.deactivateProduct(pie, idempotencyKey: 'off');
      await tester.pumpWidget(
        _app(
          repository,
          const InactiveProductsPage(),
          session: _session(
            permissions: const {'store.read', 'catalog.read'},
            isOwner: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Choco Pie'), findsOneWidget);
      expect(find.byKey(ValueKey('restore-product-${pie.id}')), findsNothing);
    });

    testWidgets('fits 360 x 640 at 200% text', (tester) async {
      final pie = await repository.createProduct(_pie());
      await repository.deactivateProduct(pie, idempotencyKey: 'off');

      await pumpCompactDevice(
        tester,
        _app(repository, const InactiveProductsPage()),
      );
      await tester.tap(find.byKey(ValueKey('restore-product-${pie.id}')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('This product is inactive. Restore it?'),
        findsOneWidget,
      );
    });
  });

  group('scanning in Inventory', () {
    Future<void> openScanner(WidgetTester tester) async {
      await tester.tap(find.byKey(inventoryScanButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_emitScanKey));
      await tester.pumpAndSettle();
    }

    testWidgets('cancelling the restore prompt performs no mutation', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie(barcode: 'pie-code'));
      final off = await repository.deactivateProduct(
        pie,
        idempotencyKey: 'off',
      );
      final flaky = _FlakyRestoreRepository(repository);
      await tester.pumpWidget(
        _app(flaky, const InventoryPage(), scanCode: 'pie-code'),
      );
      await tester.pumpAndSettle();

      await openScanner(tester);
      expect(find.text('Choco Pie'), findsWidgets);
      expect(
        find.text('This product is inactive. Restore it?'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(flaky.restoreKeys, isEmpty);
      expect((await repository.getById(off.id))!.isActive, isFalse);
    });

    testWidgets('confirming restores the same product and opens stock entry', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie(barcode: 'pie-code'));
      await repository.deactivateProduct(pie, idempotencyKey: 'off');
      final flaky = _FlakyRestoreRepository(repository);
      await tester.pumpWidget(
        _app(flaky, const InventoryPage(), scanCode: 'pie-code'),
      );
      await tester.pumpAndSettle();

      await openScanner(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Restore product'));
      await tester.pumpAndSettle();

      final stored = (await repository.getById(pie.id))!;
      expect(stored.isActive, isTrue);
      expect(stored.stockBaseQuantity, 24);
      expect(flaky.restoreKeys, hasLength(1));
      expect(find.byType(ReceiveStockPage), findsOneWidget);
    });

    testWidgets('an uncertain network result retries with the same key', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie(barcode: 'pie-code'));
      await repository.deactivateProduct(pie, idempotencyKey: 'off');
      final flaky = _FlakyRestoreRepository(repository)
        ..restoreError = const NetworkUnavailableException('No connection');
      await tester.pumpWidget(
        _app(flaky, const InventoryPage(), scanCode: 'pie-code'),
      );
      await tester.pumpAndSettle();

      await openScanner(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Restore product'));
      await tester.pumpAndSettle();
      expect((await repository.getById(pie.id))!.isActive, isFalse);

      flaky.restoreError = null;
      await tester.tap(find.byKey(inventoryScanButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_emitScanKey));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Restore product'));
      await tester.pumpAndSettle();

      expect(flaky.restoreKeys, hasLength(2));
      expect(flaky.restoreKeys[0], flaky.restoreKeys[1]);
      expect((await repository.getById(pie.id))!.isActive, isTrue);
    });

    testWidgets('a stale version is refused without restoring blindly', (
      tester,
    ) async {
      final pie = await repository.createProduct(_pie(barcode: 'pie-code'));
      await repository.deactivateProduct(pie, idempotencyKey: 'off');
      final flaky = _FlakyRestoreRepository(repository)
        ..restoreError = const VersionConflictException('stale');
      await tester.pumpWidget(
        _app(flaky, const InventoryPage(), scanCode: 'pie-code'),
      );
      await tester.pumpAndSettle();

      await openScanner(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Restore product'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('changed since you scanned it'),
        findsOneWidget,
      );
      expect((await repository.getById(pie.id))!.isActive, isFalse);
      expect(find.byType(ReceiveStockPage), findsNothing);
    });

    testWidgets('an inactive pack opens the product and says it is not sold', (
      tester,
    ) async {
      final pie = await repository.createProduct(
        _pie(barcode: 'pie-code', boxBarcode: 'box-code'),
      );
      final box = pie.sellingOptions.firstWhere((o) => o.label == 'Box of 12');
      final single = pie.sellingOptions.firstWhere(
        (o) => o.label == 'Single pie',
      );
      await repository.updateProduct(
        pie.copyWith(
          sellingOptions: [single],
          retiredSellingOptions: [box.copyWith(isActive: false)],
        ),
      );
      await tester.pumpWidget(
        _app(repository, const InventoryPage(), scanCode: 'box-code'),
      );
      await tester.pumpAndSettle();

      await openScanner(tester);

      expect(find.byType(ProductFormPage), findsOneWidget);
      expect(find.text('This pack is not currently sold'), findsOneWidget);
      expect((await repository.getById(pie.id))!.isActive, isTrue);
    });
  });
}
