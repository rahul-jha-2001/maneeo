import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:maneeo/l10n/app_localizations_en.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/storage/product_image_store.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/inventory/data/product_image_repository.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/product_image.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/inventory/presentation/inventory_page.dart';
import 'package:maneeo/features/inventory/presentation/product_form_page.dart';
import 'package:maneeo/features/inventory/presentation/receive_stock_page.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';

/// Most inventory tests exercise scan routing, not the one-time camera
/// disclosure, so they run as an install that has already acknowledged it.
class _AcknowledgedCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => true;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {}
}

void main() {
  group('product thumbnail', () {
    testWidgets('shows the primary photo, and the fallback without one', (
      tester,
    ) async {
      final images = _ThumbRepository();
      await tester.pumpInventory(
        FakeProductRepository([
          product(name: 'Rice', primaryImageId: 'img-1', imageCount: 1),
          product(name: 'Soap'),
        ]),
        imageRepository: images,
      );
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(images.fetches, [('rice-id', 'img-1', true)]);
      expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    });

    testWidgets('falls back quietly when the fetch fails', (tester) async {
      final images = _ThumbRepository()..fail = true;
      await tester.pumpInventory(
        FakeProductRepository([
          product(name: 'Rice', primaryImageId: 'img-1', imageCount: 1),
        ]),
        imageRepository: images,
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    });
  });

  testWidgets('fails closed when store/session info is absent', (tester) async {
    final repository = FakeProductRepository([
      product(name: 'Rice', barcode: '111', stock: 10),
    ]);
    await tester.pumpInventory(
      repository,
      sessionState: const SessionInitializing(),
    );

    // Add product button is not shown
    expect(find.byKey(addProductButtonKey), findsNothing);

    // Stock adjustment button is not shown
    expect(find.byKey(const ValueKey('add-stock-rice-id')), findsNothing);

    // Product tile tap does not navigate to product form
    await tester.tap(find.text('Rice'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductFormPage), findsNothing);
  });

  testWidgets('shows empty state and filters products by search text', (
    tester,
  ) async {
    final repository = FakeProductRepository([
      product(name: 'Rice', barcode: '111'),
      product(name: 'Bath Soap', barcode: '222'),
    ]);
    await tester.pumpInventory(repository);

    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Bath Soap'), findsOneWidget);

    await tester.enterText(find.byKey(inventorySearchKey), 'rice');
    await tester.pumpAndSettle();

    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Bath Soap'), findsNothing);
  });

  testWidgets('shows a useful empty inventory state', (tester) async {
    await tester.pumpInventory(FakeProductRepository());

    expect(find.text('No products yet'), findsOneWidget);
    expect(find.text('Add your first product'), findsOneWidget);
  });

  testWidgets('shows negative stock in error color and marks it low stock', (
    tester,
  ) async {
    final repository = FakeProductRepository([
      product(name: 'Rice', stock: -2300, baseUnit: BaseUnit.gram),
      product(name: 'Sugar', stock: 500, baseUnit: BaseUnit.gram),
    ]);
    await tester.pumpInventory(repository);

    final negFinder = find.text('-2.3 kg • ₹10.00');
    expect(negFinder, findsOneWidget);
    final negText = tester.widget<Text>(negFinder);
    final errorColor = Theme.of(tester.element(negFinder)).colorScheme.error;
    expect(negText.style?.color, errorColor);

    final posFinder = find.text('500 g • ₹10.00');
    expect(posFinder, findsOneWidget);
    final posText = tester.widget<Text>(posFinder);
    expect(posText.style?.color, isNot(errorColor));

    expect(find.text('Low stock'), findsOneWidget);
  });

  testWidgets('creates a whole-item product', (tester) async {
    final repository = FakeProductRepository();
    await tester.pumpForm(repository);

    await tester.enterText(find.byKey(productNameKey), 'Soap');
    await tester.enterText(find.byKey(productBarcodeKey), '8901');
    await tester.continueToSellingStep();
    await tester.enterText(find.byKey(productCostPriceKey), '8.00');
    await tester.enterText(find.byKey(productSellingPriceKey), '10.00');
    await tester.tapSaveProduct();
    await tester.pumpAndSettle();

    final draft = repository.createdDrafts.single;
    expect(draft.name, 'Soap');
    expect(draft.barcode, '8901');
    expect(draft.baseUnit, BaseUnit.piece);
    expect(draft.costPricePaise, 800);
    expect(draft.defaultSellingPricePaise, 1000);
    expect(draft.openingStockBaseQuantity, 0);
    expect(draft.sellingOptions.single.baseUnitsPerInputUnit, 1);
  });

  testWidgets('configures rice for loose kilogram sales in gram stock', (
    tester,
  ) async {
    final repository = FakeProductRepository();
    await tester.pumpForm(repository);

    await tester.enterText(find.byKey(productNameKey), 'Rice');
    await tester.ensureVisible(find.text('By weight'));
    await tester.tap(find.text('By weight'));
    await tester.pumpAndSettle();
    await tester.continueToSellingStep();
    await tester.enterText(find.byKey(productCostPriceKey), '40.00');
    await tester.enterText(find.byKey(productSellingPriceKey), '53.00');
    await tester.tapSaveProduct();
    await tester.pumpAndSettle();

    final draft = repository.createdDrafts.single;
    expect(draft.baseUnit, BaseUnit.gram);
    expect(draft.sellingOptions.single.label, 'kg');
    expect(draft.sellingOptions.single.baseUnitsPerInputUnit, 1);
    expect(draft.sellingOptions.single.pricePaise, 5300);
    expect(draft.sellingOptions.single.pricedBaseQuantity, 1000);
  });

  testWidgets('persists a selected photo for a no-barcode product', (
    tester,
  ) async {
    final repository = FakeProductRepository();
    final imageStore = FakeProductImageStore('/stable/products/photo.jpg');
    await tester.pumpForm(
      repository,
      imageStore: imageStore,
      pickPhoto: () async => '/temporary/camera.jpg',
    );

    await tester.enterText(find.byKey(productNameKey), 'Loose sweets');
    await tester.ensureVisible(find.byKey(pickProductPhotoKey));
    await tester.tap(find.byKey(pickProductPhotoKey));
    await tester.pumpAndSettle();
    await tester.continueToSellingStep();
    await tester.enterText(find.byKey(productCostPriceKey), '1');
    await tester.enterText(find.byKey(productSellingPriceKey), '2');
    await tester.tapSaveProduct();
    await tester.pumpAndSettle();

    expect(imageStore.sources, ['/temporary/camera.jpg']);
    expect(repository.createdDrafts.single.barcode, isNull);
    expect(
      repository.createdDrafts.single.imagePath,
      '/stable/products/photo.jpg',
    );
  });

  testWidgets('adds stock to an existing product', (tester) async {
    final existing = product(name: 'Soap', barcode: '222', stock: 4);
    final repository = FakeProductRepository([existing]);
    await tester.pumpInventory(repository);

    await tester.tap(find.byKey(ValueKey('add-stock-${existing.id}')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveStockPage), findsOneWidget);
    await tester.tap(find.byKey(receiveStockPackIncKey));
    await tester.enterText(find.byKey(receiveStockTotalCostKey), '10');
    await tester.enterText(find.byKey(receiveStockSellingPriceKey), '20');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(receiveStockSubmitKey));
    await tester.tap(find.byKey(receiveStockSubmitKey));
    await tester.pumpAndSettle();

    expect(repository.receivedReceipts, hasLength(1));
    final receipt = repository.receivedReceipts.single as PackStockReceipt;
    expect(receipt.packCount, 2);
    expect(receipt.totalCostPaise, 1000);
    expect(receipt.sellingPricePaise, 2000);
  });

  testWidgets('edits product details without changing stock or identity', (
    tester,
  ) async {
    final existing = product(name: 'Soap', barcode: '222', stock: 4);
    final repository = FakeProductRepository([existing]);
    await tester.pumpInventory(repository);

    await tester.tap(find.text('Soap'));
    await tester.pumpAndSettle();

    expect(find.text('Edit product'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(productNameKey)).controller!.text,
      'Soap',
    );
    await tester.enterText(find.byKey(productNameKey), 'Updated Soap');
    await tester.continueToSellingStep();
    await tester.enterText(find.byKey(productSellingPriceKey), '12');
    await tester.tapSaveProduct();
    await tester.pumpAndSettle();

    final updated = repository.updatedProducts.single;
    expect(updated.id, existing.id);
    expect(updated.name, 'Updated Soap');
    expect(updated.defaultSellingPricePaise, 1200);
    expect(updated.stockBaseQuantity, 4);
  });

  testWidgets('tapping product tile opens ProductFormPage for editing', (
    tester,
  ) async {
    final existing = product(name: 'Soap', barcode: '222', stock: 4);
    final repository = FakeProductRepository([existing]);
    await tester.pumpInventory(repository);

    await tester.tap(find.text('Soap'));
    await tester.pumpAndSettle();

    expect(find.text('Edit product'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(productNameKey)).controller!.text,
      'Soap',
    );
  });

  testWidgets(
    'deactivate button in ProductFormPage AppBar confirms and makes the product inactive',
    (tester) async {
      final existing = product(name: 'Soap', barcode: '222', stock: 4);
      final repository = FakeProductRepository([existing]);
      await tester.pumpInventory(repository);

      await tester.tap(find.text('Soap'));
      await tester.pumpAndSettle();

      // The AppBar offers a reversible deactivation, not deletion.
      expect(
        find.byKey(const ValueKey('deactivate-product-button')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('delete-product-button')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('deactivate-product-button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Stop carrying product?'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('"Soap" will be hidden from Inventory and Billing'),
        findsOneWidget,
      );

      await tester.tap(find.text('Make inactive'));
      await tester.pumpAndSettle();

      expect(repository.products.single.isActive, isFalse);
      expect(repository.products.single.stockBaseQuantity, 4);
    },
  );

  testWidgets('reports photo picker failures without losing form values', (
    tester,
  ) async {
    final repository = FakeProductRepository();
    await tester.pumpForm(
      repository,
      pickPhoto: () => throw StateError('camera unavailable'),
    );
    await tester.enterText(find.byKey(productNameKey), 'Soap');

    await tester.tap(find.byKey(pickProductPhotoKey));
    await tester.pump();

    expect(find.textContaining('Could not select photo'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(productNameKey)).controller!.text,
      'Soap',
    );
  });

  testWidgets('routes an existing scanned barcode to stock entry', (
    tester,
  ) async {
    final repository = FakeProductRepository([
      product(name: 'Soap', barcode: '222', stock: 4),
    ]);
    await tester.pumpInventory(
      repository,
      scannerBuilder: (onDetected) => FilledButton(
        key: const ValueKey('emit-scan'),
        onPressed: () => onDetected('222'),
        child: const Text('Emit scan'),
      ),
    );

    await tester.tap(find.byKey(inventoryScanButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('emit-scan')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveStockPage), findsOneWidget);
    expect(find.text('Receive stock'), findsOneWidget);
    expect(find.text('Soap'), findsOneWidget);
  });

  testWidgets('prefills product entry for an unknown scanned barcode', (
    tester,
  ) async {
    final repository = FakeProductRepository();
    await tester.pumpInventory(
      repository,
      scannerBuilder: (onDetected) => FilledButton(
        key: const ValueKey('emit-scan'),
        onPressed: () => onDetected('999'),
        child: const Text('Emit scan'),
      ),
    );

    await tester.tap(find.byKey(inventoryScanButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('emit-scan')));
    await tester.pumpAndSettle();

    final barcodeField = tester.widget<TextFormField>(
      find.byKey(productBarcodeKey),
    );
    expect(barcodeField.controller!.text, '999');
  });

  testWidgets('ignores a repeated scan while routing the first result', (
    tester,
  ) async {
    final repository = FakeProductRepository([
      product(name: 'Soap', barcode: '222', stock: 4),
    ]);
    await tester.pumpInventory(
      repository,
      scannerBuilder: (onDetected) => FilledButton(
        key: const ValueKey('emit-scan-twice'),
        onPressed: () {
          onDetected('222');
          onDetected('222');
        },
        child: const Text('Emit twice'),
      ),
    );

    await tester.tap(find.byKey(inventoryScanButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('emit-scan-twice')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveStockPage), findsOneWidget);
  });

  testWidgets(
    'routes scanned pack barcode to receive stock with preselected selling option',
    (tester) async {
      final base = product(name: 'Soap', barcode: '222', stock: 4);
      final prodWithPack = base.copyWith(
        sellingOptions: [
          ...base.sellingOptions,
          const SellingOption(
            id: 'pack-opt-6',
            productId: 'soap-id',
            label: 'Box of 6',
            baseUnitsPerInputUnit: 6,
            pricedBaseQuantity: 6,
            pricePaise: 5000,
            kind: SellingOptionKind.fixed,
            isActive: true,
            sortOrder: 1,
          ),
        ],
      );
      final repository = FakeProductRepository([prodWithPack]);
      repository.onResolveBarcode = (code) async => StoreAssignmentResolution(
        prodWithPack,
        sellingOptionId: 'pack-opt-6',
      );

      await tester.pumpInventory(
        repository,
        scannerBuilder: (onDetected) => FilledButton(
          key: const ValueKey('emit-scan'),
          onPressed: () => onDetected('pack-barcode-123'),
          child: const Text('Emit scan'),
        ),
      );

      await tester.tap(find.byKey(inventoryScanButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      expect(find.byType(ReceiveStockPage), findsOneWidget);
      expect(find.text('Box of 6'), findsOneWidget);
    },
  );

  testWidgets(
    'shows snackbar when scanned pack is retired or no longer available, and does not open stock entry',
    (tester) async {
      final prod = product(name: 'Soap', barcode: '222', stock: 4);
      final repository = FakeProductRepository([prod]);
      repository.onResolveBarcode = (code) async =>
          StoreAssignmentResolution(prod, sellingOptionId: 'non-existent-pack');

      await tester.pumpInventory(
        repository,
        scannerBuilder: (onDetected) => FilledButton(
          key: const ValueKey('emit-scan'),
          onPressed: () => onDetected('stale-code'),
          child: const Text('Emit scan'),
        ),
      );

      await tester.tap(find.byKey(inventoryScanButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      expect(find.text('This pack is no longer available'), findsOneWidget);
      expect(find.byType(ReceiveStockPage), findsNothing);
    },
  );

  testWidgets(
    'routes catalogue suggestion barcode to product form with suggestion',
    (tester) async {
      final repository = FakeProductRepository();
      const suggestion = CatalogSuggestion(
        catalogEntryId: 'cat-sugg-1',
        code: '8901234567890',
        suggestedName: 'Maggi 2-Minute Noodles',
        brand: 'Nestle',
        suggestedCategory: 'Instant Food',
        source: 'shared_catalog',
        confidence: CatalogConfidence.high,
      );
      repository.onResolveBarcode = (code) async =>
          const CatalogSuggestionResolution(suggestion);

      await tester.pumpInventory(
        repository,
        scannerBuilder: (onDetected) => FilledButton(
          key: const ValueKey('emit-scan'),
          onPressed: () => onDetected('8901234567890'),
          child: const Text('Emit scan'),
        ),
      );

      await tester.tap(find.byKey(inventoryScanButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      expect(find.byType(ProductFormPage), findsOneWidget);
      final nameField = tester.widget<TextFormField>(
        find.byKey(productNameKey),
      );
      expect(nameField.controller!.text, 'Maggi 2-Minute Noodles');
    },
  );

  testWidgets(
    'scanned barcode error displays retry action and retries lookup',
    (tester) async {
      final prod = product(name: 'Soap', barcode: '222', stock: 4);
      final repository = FakeProductRepository([prod]);
      repository.resolveBarcodeError = const NetworkUnavailableException(
        'No network connection',
      );

      await tester.pumpInventory(
        repository,
        scannerBuilder: (onDetected) => FilledButton(
          key: const ValueKey('emit-scan'),
          onPressed: () => onDetected('222'),
          child: const Text('Emit scan'),
        ),
      );

      await tester.tap(find.byKey(inventoryScanButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      expect(
        find.text(AppLocalizationsEn().errNetworkUnavailable),
        findsOneWidget,
      );
      expect(find.widgetWithText(SnackBarAction, 'Retry'), findsOneWidget);
      expect(find.byType(ReceiveStockPage), findsNothing);

      // Clear error and tap Retry
      repository.resolveBarcodeError = null;
      await tester.tap(find.widgetWithText(SnackBarAction, 'Retry'));
      await tester.pumpAndSettle();

      expect(find.byType(ReceiveStockPage), findsOneWidget);
      expect(find.text('Soap'), findsOneWidget);
    },
  );

  testWidgets('validates required name and non-negative prices', (
    tester,
  ) async {
    final repository = FakeProductRepository();
    await tester.pumpForm(repository);

    // Attempting to continue without name shows error
    await tester.tap(
      find.widgetWithText(FilledButton, 'Next: Selling options'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Name is required'), findsOneWidget);

    // Provide name and continue to selling step
    await tester.enterText(find.byKey(productNameKey), 'Soap');
    await tester.continueToSellingStep();

    await tester.enterText(find.byKey(productCostPriceKey), '0');
    await tester.enterText(find.byKey(productSellingPriceKey), '-1');
    await tester.tapSaveProduct();
    await tester.pumpAndSettle();

    expect(find.text('Enter an amount like 40 or 40.50'), findsOneWidget);
    expect(repository.createdDrafts, isEmpty);
  });

  testWidgets('retains entered values after repository failure', (
    tester,
  ) async {
    final repository = FakeProductRepository()
      ..createError = const ValidationException('Barcode is already in use');
    await tester.pumpForm(repository);

    await tester.enterText(find.byKey(productNameKey), 'Soap');
    await tester.enterText(find.byKey(productBarcodeKey), 'duplicate');
    await tester.continueToSellingStep();
    await tester.enterText(find.byKey(productCostPriceKey), '8');
    await tester.enterText(find.byKey(productSellingPriceKey), '10');
    await tester.tapSaveProduct();
    await tester.pumpAndSettle();

    expect(find.text('Barcode is already in use'), findsOneWidget);
    await tester.tap(find.byTooltip('Back to product details'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(find.byKey(productNameKey)).controller!.text,
      'Soap',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(productBarcodeKey))
          .controller!
          .text,
      'duplicate',
    );
  });

  testWidgets(
    'retains idempotency key on network failure and generates new key on payload edit',
    (tester) async {
      final repository = FakeProductRepository()
        ..createError = const NetworkUnavailableException('Connection dropped');
      await tester.pumpForm(repository);

      await tester.enterText(find.byKey(productNameKey), 'Rice');
      await tester.continueToSellingStep();
      await tester.enterText(find.byKey(productCostPriceKey), '40.00');
      await tester.enterText(find.byKey(productSellingPriceKey), '50.00');
      await tester.tapSaveProduct();
      await tester.pumpAndSettle();

      expect(repository.createKeys, hasLength(1));
      final firstKey = repository.createKeys.single;
      expect(firstKey, isNotNull);
      expect(
        find.text(AppLocalizationsEn().errNetworkUnavailable),
        findsOneWidget,
      );

      // Retry without editing any field: same idempotency key must be reused
      await tester.tapSaveProduct();
      await tester.pumpAndSettle();

      expect(repository.createKeys, hasLength(2));
      expect(repository.createKeys[1], equals(firstKey));

      // Now alter the name: payload has changed, a new idempotency key must be generated
      await tester.tap(find.byTooltip('Back to product details'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(productNameKey), 'Premium Rice');
      await tester.continueToSellingStep();
      await tester.tapSaveProduct();
      await tester.pumpAndSettle();

      expect(repository.createKeys, hasLength(3));
      final thirdKey = repository.createKeys[2];
      expect(thirdKey, isNotNull);
      expect(thirdKey, isNot(equals(firstKey)));
    },
  );

  testWidgets(
    'retains idempotency key across equivalent numeric formatting and renews on price change',
    (tester) async {
      final repository = FakeProductRepository()
        ..createError = const NetworkUnavailableException('Connection dropped');
      await tester.pumpForm(repository);

      await tester.enterText(find.byKey(productNameKey), 'Rice');
      await tester.continueToSellingStep();

      Future<void> submit({
        required String costPrice,
        required String sellingPrice,
      }) async {
        await tester.scrollUntilVisible(
          find.byKey(productSellingPriceKey),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(find.byKey(productCostPriceKey), costPrice);
        await tester.enterText(
          find.byKey(productSellingPriceKey),
          sellingPrice,
        );
        await tester.tapSaveProduct();
        await tester.pumpAndSettle();
      }

      // Same serialized paise/base quantities: retain the key.
      await submit(costPrice: '40', sellingPrice: '50');
      await submit(costPrice: '40.00', sellingPrice: '50.00');
      expect(repository.createKeys[1], repository.createKeys[0]);

      // Different serialized price: generate a new key.
      await submit(costPrice: '40.00', sellingPrice: '51.00');
      expect(repository.createKeys[2], isNot(repository.createKeys[0]));
    },
  );

  testWidgets(
    'refreshes inventory display automatically after mutation without pull-to-refresh',
    (tester) async {
      final repository = FakeProductRepository([
        product(name: 'Initial Product'),
      ]);
      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [productRepositoryProvider.overrideWithValue(repository)],
          child: Consumer(
            builder: (context, ref, child) {
              capturedRef = ref;
              return const MaterialApp(home: InventoryPage());
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Initial Product'), findsOneWidget);
      expect(find.text('Brand New Item'), findsNothing);

      // Simulate product created via InventoryController or elsewhere
      repository.products.add(product(name: 'Brand New Item'));
      capturedRef.invalidate(inventoryProductsProvider);
      await tester.pumpAndSettle();

      // Verified: _pagedItems synchronized immediately without pull-to-refresh!
      expect(find.text('Brand New Item'), findsOneWidget);
      expect(find.text('Initial Product'), findsOneWidget);
    },
  );

  testWidgets('paginates products and loads more on button press', (
    tester,
  ) async {
    // 55 products: first page (50 items) leaves 5 items on next page
    final items = List.generate(
      55,
      (i) => product(name: 'Product ${i.toString().padLeft(2, '0')}'),
    );
    final repository = FakeProductRepository(items);
    await tester.pumpInventory(repository);

    expect(find.text('Product 00'), findsOneWidget);
    expect(find.text('Product 54'), findsNothing);

    // Scroll down: triggers infinite scroll pagination
    for (var i = 0; i < 25 && find.text('Product 54').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
    }

    // Remaining items are fetched and Product 54 is now visible
    expect(find.text('Product 54'), findsOneWidget);
  });

  testWidgets(
    'displays stock ledger movements, empty state, and handles errors with retry',
    (tester) async {
      final p1 = product(name: 'Widget Alpha', stock: 10);
      final repository = FakeProductRepository([p1]);
      await tester.pumpInventory(repository);

      // Open ledger: empty state
      await tester.tap(find.byKey(ValueKey('ledger-${p1.id}')));
      await tester.pumpAndSettle();
      expect(find.text('No stock movements recorded yet'), findsOneWidget);
      expect(find.text('Current stock: 10 piece'), findsOneWidget);

      // Close bottom sheet
      Navigator.of(tester.element(find.text('No stock movements recorded yet')))
          .pop();
      await tester.pumpAndSettle();

      // Configure movements
      repository.transactionsByProduct[p1.id] = [
        StockTransaction(
          id: 'tx-1',
          productId: p1.id,
          deltaBaseQuantity: 10,
          type: StockTransactionType.addition,
          reason: 'Supplier restock',
          createdAt: DateTime.utc(2026, 10, 8, 10, 30),
          receiptKind: StockReceiptKind.custom,
          receiptInputQuantity: '10',
          receiptInputUnit: ReceiptInputUnit.piece,
        ),
      ];

      await tester.tap(find.byKey(ValueKey('ledger-${p1.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Refresh ledger'));
      await tester.pumpAndSettle();

      expect(find.text('10 items'), findsOneWidget);
      expect(find.text('addition'), findsOneWidget);
      expect(find.text('Supplier restock'), findsOneWidget);

      // Test error and retry
      repository.transactionsError = const UnexpectedServerException(
        'Ledger sync failed',
      );
      await tester.tap(find.byTooltip('Refresh ledger'));
      await tester.pumpAndSettle();

      expect(
        find.text(AppLocalizationsEn().errUnexpectedServer),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);

      // Clear error and tap retry
      repository.transactionsError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('10 items'), findsOneWidget);
    },
  );

  test('copies selected images into an app-owned directory', () async {
    final root = await Directory.systemTemp.createTemp('product-images-test');
    addTearDown(() => root.delete(recursive: true));
    final source = File('${root.path}/temporary.jpg');
    await source.writeAsBytes([1, 2, 3, 4]);
    final documents = Directory('${root.path}/documents');
    final store = ProductImageStore(documentsDirectory: () async => documents);

    final storedPath = await store.persistSelected(source.path);

    expect(storedPath, startsWith('${documents.path}/product_images/'));
    expect(await File(storedPath).readAsBytes(), [1, 2, 3, 4]);
    expect(storedPath, isNot(source.path));
  });
}

extension on WidgetTester {
  Future<void> continueToSellingStep() async {
    final continueButton = find.widgetWithText(
      FilledButton,
      'Next: Selling options',
    );
    if (continueButton.evaluate().isNotEmpty) {
      await ensureVisible(continueButton);
      await tap(continueButton);
      await pumpAndSettle();
    }
  }

  Future<void> tapSaveProduct() async {
    await scrollUntilVisible(
      find.byKey(saveProductKey),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(find.byKey(saveProductKey));
  }

  Future<void> pumpInventory(
    FakeProductRepository repository, {
    Widget Function(ValueChanged<String>)? scannerBuilder,
    SessionState? sessionState,
    ProductImageRepository? imageRepository,
  }) async {
    final effectiveSession =
        sessionState ??
        SessionReady(
          user: UserProfile(
            id: 'u-owner',
            firebaseUid: 'fb-owner',
            phoneNumber: '+919800000000',
            displayName: 'Owner User',
            isActive: true,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          selectedStore: StoreMembershipSummary(
            storeId: 's-test',
            storeName: 'Test Store',
            isOwner: true,
            roles: const {},
            permissions: const {
              'store.read',
              'catalog.read',
              'catalog.write',
              'inventory.read',
              'inventory.adjust',
              'billing.read',
              'billing.create',
              'billing.update',
              'billing.complete',
              'billing.cancel',
              'store.users.manage',
            },
            membershipStatus: 'active',
            membershipVersion: 1,
            createdAt: DateTime.now(),
          ),
          allStores: const [],
        );

    await pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(repository),
          if (imageRepository != null)
            productImageRepositoryProvider.overrideWithValue(imageRepository),
          if (scannerBuilder != null)
            inventoryScannerBuilderProvider.overrideWithValue(scannerBuilder),
          cameraDisclosurePreferencesProvider.overrideWithValue(
            _AcknowledgedCameraDisclosurePreferences(),
          ),
          sessionControllerProvider.overrideWith(
            () => _TestInventorySessionController(effectiveSession),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: InventoryPage())),
      ),
    );
    await pump();
  }

  Future<void> pumpForm(
    FakeProductRepository repository, {
    ProductImageStore? imageStore,
    Future<String?> Function()? pickPhoto,
  }) async {
    await pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(repository),
          if (imageStore != null)
            productImageStoreProvider.overrideWithValue(imageStore),
          if (pickPhoto != null)
            productPhotoPickerProvider.overrideWithValue(pickPhoto),
        ],
        child: const MaterialApp(home: ProductFormPage()),
      ),
    );
    await pump();
  }
}

final class FakeProductImageStore extends ProductImageStore {
  FakeProductImageStore(this.result);

  final String result;
  final List<String> sources = [];

  @override
  Future<String> persistSelected(String sourcePath) async {
    sources.add(sourcePath);
    return result;
  }
}

final class FakeProductRepository implements ProductRepository {
  FakeProductRepository([
    List<Product>? products,
    Map<String, List<StockTransaction>>? initialTransactions,
  ]) : products = [...?products] {
    if (initialTransactions != null) {
      transactionsByProduct.addAll(initialTransactions);
    }
  }

  final List<Product> products;
  final List<ProductDraft> createdDrafts = [];
  final List<String?> createKeys = [];
  final List<StockAdjustment> adjustments = [];
  final List<String?> adjustIdempotencyKeys = [];
  final List<Product> updatedProducts = [];
  final List<String?> updateKeys = [];
  final Map<String, List<StockTransaction>> transactionsByProduct = {};
  AppException? createError;
  AppException? updateError;
  AppException? deactivateError;
  AppException? adjustError;
  AppException? transactionsError;

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) => throw UnimplementedError('changeBarcode');

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    if (deactivateError case final error?) throw error;
    final index = products.indexWhere((item) => item.id == product.id);
    final updated = product.copyWith(
      isActive: false,
      deactivatedAt: DateTime.utc(2026, 10, 13),
    );
    products[index] = updated;
    return updated;
  }

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    final index = products.indexWhere((item) => item.id == product.id);
    final updated = product.copyWith(isActive: true, deactivatedAt: null);
    products[index] = updated;
    return updated;
  }

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    products.removeWhere((item) => item.id == product.id);
  }

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async {
    final normalized = query.trim().toLowerCase();
    return products
        .where((item) => item.name.toLowerCase().contains(normalized))
        .where(
          (item) => switch (status) {
            ProductListStatus.active => item.isActive,
            ProductListStatus.inactive => !item.isActive,
            ProductListStatus.negative =>
              item.isActive && item.stockBaseQuantity < 0,
            ProductListStatus.all => true,
          },
        )
        .skip(offset)
        .take(limit)
        .toList();
  }

  @override
  Stream<List<Product>> watchProducts({String query = ''}) {
    final normalized = query.trim().toLowerCase();
    return Stream.value(
      products
          .where((item) => item.name.toLowerCase().contains(normalized))
          .toList(),
    );
  }

  @override
  Future<Product> createProduct(
    ProductDraft draft, {
    String? idempotencyKey,
  }) async {
    createdDrafts.add(draft);
    createKeys.add(idempotencyKey);
    if (createError case final error?) throw error;
    final created = product(
      name: draft.name,
      barcode: draft.barcode,
      stock: draft.openingStockBaseQuantity,
      imagePath: draft.imagePath,
      baseUnit: draft.baseUnit,
    );
    products.add(created);
    return created;
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) async {
    adjustIdempotencyKeys.add(idempotencyKey);
    adjustments.add(adjustment);
    if (adjustError case final error?) throw error;
    final index = products.indexWhere(
      (item) => item.id == adjustment.productId,
    );
    if (index >= 0) {
      final old = products[index];
      final updated = old.copyWith(
        stockBaseQuantity: old.stockBaseQuantity + adjustment.deltaBaseQuantity,
      );
      products[index] = updated;
      return updated;
    }
    return products.firstWhere((item) => item.id == adjustment.productId);
  }

  @override
  Future<Product?> findByBarcode(String barcode) async {
    for (final item in products) {
      if (item.barcode == barcode.trim()) return item;
    }
    return null;
  }

  @override
  Future<Product?> getById(String id) async {
    return products.where((item) => item.id == id).firstOrNull;
  }

  @override
  Future<List<StockTransaction>> listStockTransactions(String productId) async {
    if (transactionsError case final error?) throw error;
    return transactionsByProduct[productId] ?? const [];
  }

  @override
  Future<Product> updateProduct(
    Product product, {
    String? idempotencyKey,
  }) async {
    updatedProducts.add(product);
    updateKeys.add(idempotencyKey);
    if (updateError case final error?) throw error;
    final index = products.indexWhere((item) => item.id == product.id);
    if (index >= 0) products[index] = product;
    return product;
  }

  Future<BarcodeResolution> Function(String code)? onResolveBarcode;
  AppException? resolveBarcodeError;

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async {
    if (resolveBarcodeError case final error?) throw error;
    if (onResolveBarcode != null) {
      return onResolveBarcode!(code);
    }
    final prod = await findByBarcode(code);
    if (prod == null) return const UnknownBarcodeResolution();
    return StoreAssignmentResolution(prod);
  }

  final List<StockReceipt> receivedReceipts = [];
  Future<Product> Function({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  })?
  onReceiveStock;

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) async {
    receivedReceipts.add(receipt);
    if (onReceiveStock != null) {
      return onReceiveStock!(
        productId: productId,
        receipt: receipt,
        idempotencyKey: idempotencyKey,
      );
    }
    final index = products.indexWhere((p) => p.id == productId);
    if (index >= 0) {
      final p = products[index];
      final delta = switch (receipt) {
        PackStockReceipt r =>
          r.packCount *
              (p.sellingOptions
                      .where((o) => o.id == r.sellingOptionId)
                      .firstOrNull
                      ?.baseUnitsPerInputUnit ??
                  1),
        CustomStockReceipt r => int.tryParse(r.inputQuantity) ?? 0,
      };
      final updated = p.copyWith(
        stockBaseQuantity: p.stockBaseQuantity + delta,
      );
      products[index] = updated;
      return updated;
    }
    throw const NotFoundException('Product not found');
  }
}

Product product({
  required String name,
  String? barcode,
  int stock = 0,
  String? imagePath,
  BaseUnit baseUnit = BaseUnit.piece,
  String? primaryImageId,
  int imageCount = 0,
}) {
  final id = '${name.toLowerCase().replaceAll(' ', '-')}-id';
  final now = DateTime.utc(2026, 10, 6);
  return Product(
    id: id,
    barcode: barcode,
    name: name,
    imagePath: imagePath,
    primaryImageId: primaryImageId,
    imageCount: imageCount,
    costPricePaise: 800,
    costBasisBaseQuantity: 1,
    defaultSellingPricePaise: 1000,
    baseUnit: baseUnit,
    stockBaseQuantity: stock,
    sellingOptions: [
      SellingOption(
        id: '$id-option',
        productId: id,
        label: baseUnit == BaseUnit.piece ? 'piece' : 'unit',
        baseUnitsPerInputUnit: 1,
        pricePaise: 1000,
        pricedBaseQuantity: 1,
        sortOrder: 0,
        kind: (baseUnit == BaseUnit.gram || baseUnit == BaseUnit.millilitre)
            ? SellingOptionKind.measured
            : SellingOptionKind.fixed,
        isActive: true,
      ),
    ],
    createdAt: now,
    updatedAt: now,
  );
}

class _TestInventorySessionController extends SessionController {
  _TestInventorySessionController(this._state);

  final SessionState _state;

  @override
  SessionState build() => _state;
}

class _ThumbRepository implements ProductImageRepository {
  final fetches = <(String, String, bool)>[];
  var fail = false;

  @override
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  }) async {
    fetches.add((productId, imageId, thumbnail));
    if (fail) throw const FormatException('boom');
    return Uint8List.fromList(img.encodeJpg(img.Image(width: 8, height: 8)));
  }

  @override
  Future<List<ProductImageInfo>> list(String productId) =>
      throw UnimplementedError();

  @override
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes) =>
      throw UnimplementedError();

  @override
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  ) => throw UnimplementedError();

  @override
  Future<void> delete(String productId, String imageId) =>
      throw UnimplementedError();
}
