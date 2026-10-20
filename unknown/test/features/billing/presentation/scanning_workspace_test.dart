import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart' show BaseUnit;
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/data/billing_catalog_reader.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/billing/presentation/quantity_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_bill_drawer.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_scanner_panel.dart';
import 'package:unknown/features/billing/presentation/workspace/camera_first_billing_workspace.dart';
import 'package:unknown/features/billing/presentation/workspace/product_search_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/unknown_barcode_sheet.dart';
import 'package:unknown/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

class _AcknowledgedCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => true;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {}
}

void main() {
  late _MockBillingRepo billingRepo;
  late _MockProductRepo productRepo;
  String currentScanCode = '890123';

  setUp(() {
    billingRepo = _MockBillingRepo();
    productRepo = _MockProductRepo();
    currentScanCode = '890123';
  });

  Widget buildTestApp({
    required List<Bill> drafts,
    List<String> permissions = const [
      'billing.read',
      'billing.create',
      'billing.update',
      'billing.complete',
      'catalog.write',
    ],
    ValueChanged<String>? onNavigateWorkspace,
    BillingScannerBuilder? scannerBuilder,
  }) {
    billingRepo.drafts = List.of(drafts);
    return ProviderScope(
      overrides: [
        autoSuggestEnabledProvider.overrideWithValue(false),
        billingRepositoryProvider.overrideWithValue(billingRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        billingCatalogReaderProvider.overrideWithValue(productRepo),
        billingWorkspaceControllerProvider.overrideWith(
          () => BillingWorkspaceController(
            billingRepository: billingRepo,
            catalogReader: productRepo,
          ),
        ),
        sessionControllerProvider.overrideWith(
          () => _MockSessionController(permissions: permissions),
        ),
        cameraDisclosurePreferencesProvider.overrideWithValue(
          _AcknowledgedCameraDisclosurePreferences(),
        ),
        billingScannerBuilderProvider.overrideWithValue(
          scannerBuilder ??
              (controller, analysisEnabled, onDetected) => ElevatedButton(
                key: const ValueKey('emit-scan'),
                onPressed: () => onDetected(currentScanCode),
                child: const Text('Scan'),
              ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: BillingPage(onNavigateWorkspace: onNavigateWorkspace),
        ),
      ),
    );
  }

  testWidgets(
    'renders camera panel with active bill context and collapsible toggle',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      expect(find.byKey(cameraFirstWorkspaceKey), findsOneWidget);
      expect(find.byKey(billingDrawerHeaderKey), findsOneWidget);
      expect(find.text('Review bill'), findsOneWidget);

      // Tap drawer header to expand drawer and pause camera
      await tester.tap(find.byKey(billingDrawerHeaderKey));
      await tester.pumpAndSettle();

      // Verify expanded panel with back to scanning
      expect(find.text('Back to scanning'), findsOneWidget);
      expect(find.text('Scanner paused · Review mode'), findsOneWidget);

      // Tap header to restore camera
      await tester.tap(find.byKey(billingDrawerHeaderKey));
      await tester.pumpAndSettle();

      expect(find.text('Review bill'), findsOneWidget);
      expect(find.text('Back to scanning'), findsNothing);
    },
  );

  testWidgets('collapsed scanner fits a narrow screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: BillingScannerPanel(
            activeBill: _makeBill(id: 'b-1', number: 1),
            status: ScannerStatus.ready,
            isCollapsed: true,
            isPaused: true,
            scannerBuilder: (_) => const SizedBox.shrink(),
            onScan: (_) {},
            onToggleCollapse: () {},
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(resumeScanningButtonKey), findsOneWidget);
  });

  testWidgets(
    'unknown barcode sheet offers only Search Item and Scan Again, even with catalog.write',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      currentScanCode = '999888';

      await tester.pumpWidget(
        buildTestApp(
          drafts: [bill],
          permissions: [
            'billing.read',
            'billing.create',
            'billing.update',
            'catalog.write',
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Scan an unknown barcode
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      // Verify recovery sheet is displayed
      expect(find.byType(UnknownBarcodeSheet), findsOneWidget);
      expect(find.text('Barcode: 999888'), findsOneWidget);
      expect(find.byKey(unknownBarcodeCreateKey), findsNothing);
      expect(find.byKey(unknownBarcodeAssignKey), findsNothing);
      expect(find.byKey(unknownBarcodeAskOwnerKey), findsNothing);
      expect(find.byKey(unknownBarcodeSearchKey), findsOneWidget);
      expect(find.byKey(unknownBarcodeRetryKey), findsOneWidget);
    },
  );

  testWidgets(
    'unknown barcode sheet offers only Search Item and Scan Again without catalog.write',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      currentScanCode = '777666';

      await tester.pumpWidget(
        buildTestApp(
          drafts: [bill],
          permissions: [
            'billing.read',
            'billing.create',
            'billing.update',
          ], // Lacks catalog.write
        ),
      );
      await tester.pumpAndSettle();

      // Scan an unknown barcode
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      // Verify recovery sheet is displayed without write permissions
      expect(find.byType(UnknownBarcodeSheet), findsOneWidget);
      expect(find.byKey(unknownBarcodeCreateKey), findsNothing);
      expect(find.byKey(unknownBarcodeAssignKey), findsNothing);
      expect(find.byKey(unknownBarcodeAskOwnerKey), findsNothing);
      expect(find.byKey(unknownBarcodeSearchKey), findsOneWidget);
      expect(find.byKey(unknownBarcodeRetryKey), findsOneWidget);
    },
  );

  testWidgets('product search sheet finds and returns items', (tester) async {
    final bill = _makeBill(id: 'b-1', number: 1);
    final p1 = Product(
      id: 'p-1',
      name: 'Organic Rice',
      barcode: '111222',
      category: 'Grains',
      costPricePaise: 5000,
      defaultSellingPricePaise: 6500,
      stockBaseQuantity: 100,
      baseUnit: BaseUnit.piece,
      sellingOptions: const [
        SellingOption(
          id: 'opt-1',
          productId: 'p-1',
          label: '1 Pack',
          baseUnitsPerInputUnit: 1,
          pricePaise: 6500,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
          isActive: true,
        ),
      ],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
    productRepo.products = [p1];

    await tester.pumpWidget(buildTestApp(drafts: [bill]));
    await tester.pumpAndSettle();

    // Open search item from sticky action bar
    await tester.tap(find.byKey(searchBillingProductKey));
    await tester.pumpAndSettle();

    expect(find.byType(ProductSearchSheet), findsOneWidget);
    expect(find.text('Organic Rice'), findsOneWidget);

    // Select the product
    await tester.tap(find.text('Organic Rice'));
    await tester.pumpAndSettle();

    // Verify product added to draft
    expect(billingRepo.addedLines, hasLength(1));
    expect(billingRepo.addedLines.first.product.name, 'Organic Rice');
  });

  testWidgets(
    'quantity sheet displays bill context, unit price, stock, and computed total',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 42);
      final looseProduct = Product(
        id: 'p-2',
        name: 'Basmati Rice',
        barcode: '333444',
        category: 'Grains',
        costPricePaise: 80,
        defaultSellingPricePaise: 120,
        stockBaseQuantity: 5000,
        baseUnit: BaseUnit.gram,
        sellingOptions: const [
          SellingOption(
            id: 'opt-kg',
            productId: 'p-2',
            label: 'kg',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 120,
            pricedBaseQuantity: 1000,
            sortOrder: 0,
            kind: SellingOptionKind.measured,
            isActive: true,
          ),
        ],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      productRepo.products = [looseProduct];
      currentScanCode = '333444';

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      // Scan loose product to trigger quantity sheet
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      // Verify quantity sheet elements
      expect(find.text('Basmati Rice'), findsOneWidget);
      expect(find.textContaining('ADDING TO BILL #42'), findsOneWidget);
      expect(find.textContaining('Current stock: 5 kg'), findsOneWidget);

      // Select Custom to input exact loose quantity
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.byKey(quantityInputKey), findsOneWidget);

      // Enter quantity 5
      await tester.enterText(find.byKey(quantityInputKey), '5');
      await tester.pumpAndSettle();

      // Check computed line total (5 * 120 paise = 600 paise = ₹6)
      expect(find.text('₹6'), findsWidgets);

      // Add to bill
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect(billingRepo.addedLines, hasLength(1));
      expect(billingRepo.addedLines.first.baseQuantity, 5000);
    },
  );

  testWidgets(
    'direct fixed-pack scan adds pack quantity directly without opening quantity sheet',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      final packProduct = Product(
        id: 'p-tea',
        name: 'Assam Tea',
        costPricePaise: 3000,
        defaultSellingPricePaise: 4500,
        stockBaseQuantity: 20000,
        baseUnit: BaseUnit.gram,
        sellingOptions: const [
          SellingOption(
            id: 'opt-tea-500g',
            productId: 'p-tea',
            label: '500g pouch',
            barcode: '555666',
            baseUnitsPerInputUnit: 500,
            pricePaise: 4500,
            pricedBaseQuantity: 500,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      productRepo.products = [packProduct];
      currentScanCode = '555666';

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      // No quantity sheet should be shown
      expect(find.byKey(quantityInputKey), findsNothing);

      // Line is added with exact pack base quantity (500g)
      expect(billingRepo.addedLines, hasLength(1));
      expect(billingRepo.addedLines.first.baseQuantity, 500);
      expect(billingRepo.addedLines.first.sellingOption.id, 'opt-tea-500g');
    },
  );

  testWidgets(
    'catalog suggestion barcode opens unknown barcode recovery sheet with zero lines added',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      productRepo.barcodeResolutions['777888'] =
          const CatalogSuggestionResolution(
            CatalogSuggestion(
              catalogEntryId: 'cat-1',
              code: '777888',
              suggestedName: 'Parle-G Biscuit',
              source: 'gs1',
              confidence: CatalogConfidence.high,
            ),
          );
      currentScanCode = '777888';

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      expect(find.byType(UnknownBarcodeSheet), findsOneWidget);
      expect(billingRepo.addedLines, isEmpty);
    },
  );

  testWidgets(
    'suggestion sheet displays copy, provenance, source, confidence, date without price or stock claims',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      productRepo.barcodeResolutions['777888'] = CatalogSuggestionResolution(
        CatalogSuggestion(
          catalogEntryId: 'cat-1',
          code: '777888',
          suggestedName: 'Parle-G Biscuit',
          brand: 'Parle Products',
          source: 'gs1',
          confidence: CatalogConfidence.high,
          lastVerifiedAt: DateTime.utc(2026, 10, 1),
        ),
      );
      currentScanCode = '777888';

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      expect(find.byType(UnknownBarcodeSheet), findsOneWidget);
      expect(find.text('Not in this shop yet'), findsOneWidget);
      expect(find.text('Parle-G Biscuit'), findsOneWidget);
      expect(find.textContaining('Parle Products'), findsOneWidget);
      expect(find.textContaining('gs1'), findsOneWidget);
      expect(find.textContaining('High'), findsOneWidget);
      expect(find.textContaining('2026-10-01'), findsOneWidget);
      expect(find.textContaining('Catalogue Suggestion'), findsOneWidget);

      // Never display price, stock or pack claims
      expect(
        find.descendant(
          of: find.byType(UnknownBarcodeSheet),
          matching: find.textContaining('₹'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(UnknownBarcodeSheet),
          matching: find.textContaining('stock'),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('suggestion is shown but cannot be added from the scan sheet', (
    tester,
  ) async {
    final bill = _makeBill(id: 'b-1', number: 1);
    final suggestion = const CatalogSuggestion(
      catalogEntryId: 'cat-1',
      code: '777888',
      suggestedName: 'Parle-G Biscuit',
      brand: 'Parle Products',
      source: 'gs1',
      confidence: CatalogConfidence.high,
    );
    productRepo.barcodeResolutions['777888'] = CatalogSuggestionResolution(
      suggestion,
    );
    currentScanCode = '777888';

    await tester.pumpWidget(
      buildTestApp(
        drafts: [bill],
        permissions: [
          'billing.read',
          'billing.create',
          'billing.update',
          'catalog.write',
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('emit-scan')));
    await tester.pumpAndSettle();

    expect(find.text('Parle-G Biscuit'), findsOneWidget);
    expect(find.byKey(unknownBarcodeCreateKey), findsNothing);
    expect(find.text('Add "Parle-G Biscuit"'), findsNothing);
    expect(find.byKey(unknownBarcodeSearchKey), findsOneWidget);
    expect(find.byKey(unknownBarcodeRetryKey), findsOneWidget);

    // No mutation occurred
    expect(billingRepo.addedLines, isEmpty);
  });

  testWidgets(
    'confirmed pack scan feedback shows option label, line total, and uses stock note with semantics',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      final packProduct = Product(
        id: 'p-tea',
        name: 'Assam Tea',
        costPricePaise: 3000,
        defaultSellingPricePaise: 4500,
        stockBaseQuantity: 20000,
        baseUnit: BaseUnit.gram,
        sellingOptions: const [
          SellingOption(
            id: 'opt-tea-500g',
            productId: 'p-tea',
            label: '500g pouch',
            barcode: '555666',
            baseUnitsPerInputUnit: 500,
            pricePaise: 4500,
            pricedBaseQuantity: 500,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      productRepo.products = [packProduct];
      currentScanCode = '555666';

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      // Feedback shows in the panel
      expect(find.text('500g pouch added · ₹45'), findsOneWidget);
      expect(find.text('Uses 500 g from stock'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    },
  );

  testWidgets(
    'single-item scan feedback shows option label and line total without stock note',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      final pieceProduct = Product(
        id: 'p-soap',
        name: 'Lifebuoy Soap',
        barcode: '111333',
        costPricePaise: 800,
        defaultSellingPricePaise: 1000,
        stockBaseQuantity: 50,
        baseUnit: BaseUnit.piece,
        sellingOptions: const [
          SellingOption(
            id: 'opt-piece',
            productId: 'p-soap',
            label: 'piece',
            baseUnitsPerInputUnit: 1,
            pricePaise: 1000,
            pricedBaseQuantity: 1,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      productRepo.products = [pieceProduct];
      currentScanCode = '111333';

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      expect(find.text('piece added · ₹10'), findsOneWidget);
      expect(find.textContaining('from stock'), findsNothing);
    },
  );

  testWidgets('confirmed scan feedback is cleared when switching active bill', (
    tester,
  ) async {
    final b1 = _makeBill(id: 'b-1', number: 1);
    final b2 = _makeBill(id: 'b-2', number: 2);
    final pieceProduct = Product(
      id: 'p-soap',
      name: 'Lifebuoy Soap',
      barcode: '111333',
      costPricePaise: 800,
      defaultSellingPricePaise: 1000,
      stockBaseQuantity: 50,
      baseUnit: BaseUnit.piece,
      sellingOptions: const [
        SellingOption(
          id: 'opt-piece',
          productId: 'p-soap',
          label: 'piece',
          baseUnitsPerInputUnit: 1,
          pricePaise: 1000,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
          isActive: true,
        ),
      ],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
    productRepo.products = [pieceProduct];
    currentScanCode = '111333';

    await tester.pumpWidget(buildTestApp(drafts: [b1, b2]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('emit-scan')));
    await tester.pumpAndSettle();

    expect(find.text('piece added · ₹10'), findsOneWidget);

    // Switch to Bill #2 in RecentBillBar
    await tester.tap(find.text('Bill #2'));
    await tester.pumpAndSettle();

    // Feedback is cleared
    expect(find.text('piece added · ₹10'), findsNothing);
  });

  testWidgets(
    'compact device at 200% text scale does not overflow suggestion sheet or confirmation banner',
    (tester) async {
      final suggestion = const CatalogSuggestion(
        catalogEntryId: 'cat-1',
        code: '777888',
        suggestedName: 'Parle-G Biscuit 250g Family Pack',
        brand: 'Parle Products',
        source: 'gs1',
        confidence: CatalogConfidence.high,
      );

      // 1. Suggestion sheet under compact 200% text scale and 300 keyboard inset
      await pumpCompactDevice(
        tester,
        MaterialApp(
          home: Scaffold(
            body: UnknownBarcodeSheet(
              barcode: '777888',
              hasCatalogWrite: true,
              catalogActionsEnabled: true,
              suggestion: suggestion,
              onCreateProduct: () {},
              onAssignBarcode: () {},
              onSearchItem: () {},
              onScanAgain: () {},
            ),
          ),
        ),
        textScale: 2.0,
        keyboardInset: 300.0,
      );

      expect(find.byType(UnknownBarcodeSheet), findsOneWidget);
      expect(find.text('Not in this shop yet'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. Scanner confirmation region in BillingScannerPanel under compact 200% text scale
      final bill = _makeBill(id: 'b-1', number: 1);
      await pumpCompactDevice(
        tester,
        MaterialApp(
          home: Scaffold(
            body: BillingScannerPanel(
              activeBill: bill,
              status: ScannerStatus.ready,
              isCollapsed: false,
              isPaused: false,
              confirmation: const ScanConfirmation(
                headline: '500g pouch added · ₹45',
                subline: 'Uses 500 g from stock',
              ),
              scannerBuilder: (_) => const SizedBox.expand(),
              onScan: (_) {},
              onToggleCollapse: () {},
            ),
          ),
        ),
        textScale: 2.0,
      );

      expect(find.byType(BillingScannerPanel), findsOneWidget);
      expect(find.text('500g pouch added · ₹45'), findsOneWidget);
      expect(find.text('Uses 500 g from stock'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'camera permission denial leaves Search, drawer header, and Review & Pay reachable',
    (tester) async {
      final bill = _makeBill(
        id: 'b-1',
        number: 1,
        lines: [
          BillLine(
            id: 'l-1',
            billId: 'b-1',
            productId: 'p-soap',
            productName: 'Soap',
            sellingOptionId: 'opt-1',
            sellingOptionLabel: 'piece',
            baseUnitsPerInputUnit: 1,
            baseQuantity: 1,
            unitPricePaise: 1000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 1000,
            createdAt: DateTime.utc(2026, 10, 1),
            sellingOptionKind: SellingOptionKind.fixed,
            productBaseUnit: BaseUnit.piece,
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      // Trigger permission denial on the controller
      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);
      container
          .read(billingWorkspaceControllerProvider.notifier)
          .setCameraAvailable(false);
      await tester.pumpAndSettle();

      // Search item is reachable
      expect(find.byKey(searchBillingProductKey), findsOneWidget);
      await tester.tap(find.byKey(searchBillingProductKey));
      await tester.pumpAndSettle();
      expect(find.byType(ProductSearchSheet), findsOneWidget);

      // Close search sheet: the route was opened from scanning, so it returns
      // to collapsed scanning rather than forcing expanded review.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Review bill'), findsOneWidget);
      expect(find.text('Back to scanning'), findsNothing);

      // Drawer header is reachable and expands to review
      expect(find.byKey(billingDrawerHeaderKey), findsOneWidget);
      await tester.tap(find.byKey(billingDrawerHeaderKey));
      await tester.pumpAndSettle();
      expect(find.text('Back to scanning'), findsOneWidget);

      // Pay button is reachable and enabled
      expect(find.byKey(completeBillButtonKey), findsOneWidget);
      final payButton = tester.widget<FilledButton>(
        find.byKey(completeBillButtonKey),
      );
      expect(payButton.onPressed, isNotNull);
    },
  );

  testWidgets('Back closes child search sheet before collapsing the drawer', (
    tester,
  ) async {
    final bill = _makeBill(id: 'b-1', number: 1);
    await tester.pumpWidget(buildTestApp(drafts: [bill]));
    await tester.pumpAndSettle();

    // Expand drawer
    await tester.tap(find.byKey(billingDrawerHeaderKey));
    await tester.pumpAndSettle();
    expect(find.text('Back to scanning'), findsOneWidget);

    // Open search sheet
    await tester.tap(find.byKey(searchBillingProductKey));
    await tester.pumpAndSettle();
    expect(find.byType(ProductSearchSheet), findsOneWidget);

    // System Back closes search sheet first, leaving drawer expanded
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ProductSearchSheet), findsNothing);
    expect(find.text('Back to scanning'), findsOneWidget);

    // Next system Back collapses the drawer
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Review bill'), findsOneWidget);
    expect(find.text('Back to scanning'), findsNothing);
  });

  testWidgets('Back on expanded drawer collapses without leaving Billing', (
    tester,
  ) async {
    final bill = _makeBill(id: 'b-1', number: 1);
    var navigatedTo = '';
    await tester.pumpWidget(
      buildTestApp(drafts: [bill], onNavigateWorkspace: (w) => navigatedTo = w),
    );
    await tester.pumpAndSettle();

    // Expand drawer
    await tester.tap(find.byKey(billingDrawerHeaderKey));
    await tester.pumpAndSettle();
    expect(find.text('Back to scanning'), findsOneWidget);

    // System Back collapses drawer and does not exit Billing
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Review bill'), findsOneWidget);
    expect(find.text('Back to scanning'), findsNothing);
    expect(navigatedTo, isEmpty);
    expect(find.byType(BillingPage), findsOneWidget);
  });

  testWidgets(
    'Back on collapsed drawer invokes the existing workspace navigation callback',
    (tester) async {
      final bill = _makeBill(id: 'b-1', number: 1);
      var navigatedTo = '';
      await tester.pumpWidget(
        buildTestApp(
          drafts: [bill],
          onNavigateWorkspace: (w) => navigatedTo = w,
        ),
      );
      await tester.pumpAndSettle();

      // Drawer is collapsed. Trigger Back.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(navigatedTo, 'Home');
    },
  );

  testWidgets(
    'cart quantity and total updates do not replace the keyed scanner widget',
    (tester) async {
      final soapProduct = Product(
        id: 'p-soap',
        name: 'Lifebuoy Soap',
        barcode: '890123',
        costPricePaise: 800,
        defaultSellingPricePaise: 1000,
        stockBaseQuantity: 50,
        baseUnit: BaseUnit.piece,
        sellingOptions: const [
          SellingOption(
            id: 'opt-soap',
            productId: 'p-soap',
            label: 'piece',
            baseUnitsPerInputUnit: 1,
            pricePaise: 1000,
            pricedBaseQuantity: 1,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      productRepo.products = [soapProduct];
      final bill = _makeBill(id: 'b-1', number: 1);

      await tester.pumpWidget(buildTestApp(drafts: [bill]));
      await tester.pumpAndSettle();

      final cameraElementBefore = tester.element(
        find.byKey(billingCameraLayerKey),
      );

      // Scan barcode
      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      final cameraElementAfter = tester.element(
        find.byKey(billingCameraLayerKey),
      );
      expect(identical(cameraElementBefore, cameraElementAfter), isTrue);
    },
  );

  testWidgets('scanner identity survives workspace state churn', (
    tester,
  ) async {
    // A direct-add product: each scan walks ready -> lookingUp -> adding ->
    // added (ready plus a confirmation) -> ready without opening a sheet.
    final soapProduct = Product(
      id: 'p-soap',
      name: 'Lifebuoy Soap',
      barcode: '890123',
      costPricePaise: 800,
      defaultSellingPricePaise: 1000,
      stockBaseQuantity: 50,
      baseUnit: BaseUnit.piece,
      sellingOptions: const [
        SellingOption(
          id: 'opt-soap',
          productId: 'p-soap',
          label: 'piece',
          baseUnitsPerInputUnit: 1,
          pricePaise: 1000,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
          isActive: true,
        ),
      ],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
    productRepo.products = [soapProduct];
    final bill = _makeBill(id: 'b-1', number: 1);

    // The scanner builder is the seam the real camera is injected through. If
    // the workspace ever disposes and recreates the controller, a different
    // instance arrives here.
    Object? firstController;
    var controllerIdentityStable = true;
    var scannerBuilds = 0;

    await tester.pumpWidget(
      buildTestApp(
        drafts: [bill],
        scannerBuilder: (controller, analysisEnabled, onDetected) {
          scannerBuilds++;
          firstController ??= controller;
          if (!identical(firstController, controller)) {
            controllerIdentityStable = false;
          }
          return ElevatedButton(
            key: const ValueKey('emit-scan'),
            onPressed: () => onDetected(currentScanCode),
            child: const Text('Scan'),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(BillingPage)),
    );
    final statuses = <ScannerStatus>[];
    final confirmationFlags = <bool>[];
    container.listen<BillingWorkspaceState>(
      billingWorkspaceControllerProvider,
      (previous, next) {
        statuses.add(next.scannerStatus);
        confirmationFlags.add(next.scanConfirmation != null);
      },
    );

    final cameraLayerElement = tester.element(
      find.byKey(billingCameraLayerKey),
    );
    final scannerSlotElement = tester.element(
      find.byKey(const ValueKey('billing-scanner-active')),
    );

    for (var cycle = 0; cycle < 30; cycle++) {
      final statusStart = statuses.length;
      final confirmationStart = confirmationFlags.length;

      await tester.tap(find.byKey(const ValueKey('emit-scan')));
      await tester.pumpAndSettle();

      final cycleStatuses = statuses.sublist(statusStart);
      expect(
        cycleStatuses,
        containsAllInOrder([ScannerStatus.lookingUp, ScannerStatus.adding]),
        reason: 'cycle $cycle should walk lookingUp then adding',
      );
      expect(
        cycleStatuses.last,
        ScannerStatus.ready,
        reason: 'cycle $cycle should settle back to ready',
      );
      // The visible "added" state is ready carrying a scan confirmation.
      expect(
        confirmationFlags.sublist(confirmationStart),
        contains(true),
        reason: 'cycle $cycle should reach the added confirmation state',
      );

      expect(
        identical(
          cameraLayerElement,
          tester.element(find.byKey(billingCameraLayerKey)),
        ),
        isTrue,
        reason: 'cycle $cycle replaced the keyed camera layer element',
      );
      expect(
        identical(
          scannerSlotElement,
          tester.element(find.byKey(const ValueKey('billing-scanner-active'))),
        ),
        isTrue,
        reason: 'cycle $cycle replaced the keyed scanner element',
      );
    }

    // Every rebuild during the 30-scan churn received the one controller
    // created in initState: no disposal, no camera reinitialization.
    expect(controllerIdentityStable, isTrue);
    expect(scannerBuilds, greaterThan(0));
    expect(billingRepo.addedLines, hasLength(30));
  });
}

Bill _makeBill({
  required String id,
  required int number,
  List<BillLine> lines = const [],
}) {
  return Bill(
    id: id,
    number: number,
    status: BillStatus.draft,
    version: 1,
    lines: lines,
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
  );
}

class _MockBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  List<Bill> drafts = [];
  final List<AddBillLine> addedLines = [];

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    return BillPage(items: drafts);
  }

  @override
  Future<Bill?> getById(String billId) async {
    return drafts.where((b) => b.id == billId).firstOrNull;
  }

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    final nextNumber = drafts.length + 1;
    final b = _makeBill(id: 'bill-$nextNumber', number: nextNumber);
    drafts.insert(0, b);
    return b;
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    addedLines.add(input);
    final idx = drafts.indexWhere((b) => b.id == input.billId);
    final current = idx >= 0
        ? drafts[idx]
        : _makeBill(id: input.billId, number: 1);
    final line = BillLine(
      id: 'line-${current.lines.length + 1}',
      billId: current.id,
      productId: input.product.id,
      productName: input.product.name,
      sellingOptionId: input.sellingOption.id,
      sellingOptionLabel: input.sellingOption.label,
      baseQuantity: input.baseQuantity,
      baseUnitsPerInputUnit: input.sellingOption.baseUnitsPerInputUnit,
      unitPricePaise: input.sellingOption.pricePaise,
      pricedBaseQuantity: input.sellingOption.pricedBaseQuantity,
      lineTotalPaise: input.sellingOption.pricePaise * input.baseQuantity,
      createdAt: DateTime.utc(2026, 10, 1),
      sellingOptionKind: input.sellingOption.kind,
      productBaseUnit: input.product.baseUnit,
    );
    final updated = current.copyWith(
      lines: [...current.lines, line],
      version: current.version + 1,
    );
    if (idx >= 0) drafts[idx] = updated;
    return updated;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockProductRepo implements ProductRepository, BillingCatalogReader {
  List<Product> products = [];
  final Map<String, BarcodeResolution> barcodeResolutions = {};
  Future<BarcodeResolution> Function(String code)? customResolve;

  @override
  Future<List<Product>> search(String query) => searchProducts(query);

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async {
    if (customResolve != null) return customResolve!(code);
    if (barcodeResolutions.containsKey(code)) {
      return barcodeResolutions[code]!;
    }
    for (final p in products) {
      if (p.barcode == code) {
        return StoreAssignmentResolution(p);
      }
      for (final opt in p.allSellingOptions) {
        if (opt.barcode == code) {
          return StoreAssignmentResolution(p, sellingOptionId: opt.id);
        }
      }
    }
    return const UnknownBarcodeResolution();
  }

  @override
  Future<Product?> findByBarcode(String barcode) async {
    return products.where((p) => p.barcode == barcode).firstOrNull;
  }

  Future<List<Product>> searchProducts(String query) async {
    if (query.trim().isEmpty) return products;
    return products
        .where((p) => p.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
  }

  @override
  Future<Product?> getById(String id) async =>
      products.where((p) => p.id == id).firstOrNull;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockSessionController extends SessionController {
  _MockSessionController({this.permissions = const []});

  final List<String> permissions;

  @override
  SessionState build() {
    return SessionReady(
      user: UserProfile(
        id: 'user-1',
        firebaseUid: 'uid-1',
        phoneNumber: '+919876543210',
        displayName: 'Cashier',
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 'store-1',
        storeName: 'Test Store',
        isOwner: false,
        roles: const {'cashier'},
        permissions: permissions.toSet(),
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      allStores: const [],
    );
  }
}
