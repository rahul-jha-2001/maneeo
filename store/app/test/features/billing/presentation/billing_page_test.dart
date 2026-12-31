import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/billing/presentation/billing_page.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_bill_drawer.dart';
import 'package:maneeo/features/billing/presentation/workspace/camera_first_billing_workspace.dart';
import 'package:maneeo/features/billing/presentation/workspace/draft_sync_status.dart';
import 'package:maneeo/features/billing/presentation/checkout/cash_checkout_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/checkout_sheet.dart'
    show checkoutSheetKey;
import 'package:maneeo/features/billing/presentation/checkout/checkout_success_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/payment_selection_view.dart';
import 'package:maneeo/features/billing/presentation/quantity_sheet.dart';
import 'package:maneeo/features/billing/presentation/workspace/bill_cart.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_scanner_panel.dart'
    show suggestBillingItemKey;
import 'package:maneeo/features/billing/presentation/workspace/suggestion_chips.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/offline/application/connectivity_monitor.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/scanner/application/scan_intake_coordinator.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/suggestions/application/object_cropper.dart';
import 'package:maneeo/features/suggestions/application/suggestion_providers.dart';
import 'package:maneeo/features/suggestions/data/image_embedder.dart';
import 'package:maneeo/features/suggestions/data/product_match_repository.dart';
import 'package:maneeo/features/suggestions/data/still_capture.dart';
import 'package:maneeo/features/suggestions/domain/product_suggestion.dart';
import 'package:uuid/uuid.dart';

import '../../../support/compact_device.dart';

/// The in-memory database for the current test, exposed so [pumpBilling] can
/// build a local [DriftBillingCatalogReader] over the exact same rows the
/// Drift product repository writes to.
AppDatabase? _billingTestDatabase;

class _AcknowledgedCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => true;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {}
}

extension on DriftBillingRepository {
  Future<Bill> createDraftAuto([String? key]) =>
      createDraft(idempotencyKey: key ?? const Uuid().v4());

  Future<Bill> addLineAuto(AddBillLine input, [String? key]) async {
    final b = await getById(input.billId);
    return addLine(
      input,
      billVersion: b?.version ?? 1,
      idempotencyKey: key ?? const Uuid().v4(),
    );
  }
}

void main() {
  late AppDatabase database;
  late DriftProductRepository products;
  late DriftBillingRepository bills;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    products = DriftProductRepository(database);
    bills = DriftBillingRepository(database);
    _billingTestDatabase = database;
  });

  tearDown(() async {
    _billingTestDatabase = null;
    await database.close();
  });

  billingTestWidgets(
    'fails closed when store/session info is absent: complete and cancel buttons are not shown',
    (tester) async {
      await bills.createDraftAuto();
      await tester.pumpBilling(
        products,
        bills,
        sessionState: const SessionInitializing(),
      );

      expect(find.byKey(completeBillButtonKey), findsNothing);
      expect(find.byKey(cancelBillButtonKey), findsNothing);
    },
  );

  billingTestWidgets('creates the first bill from the no-draft state', (
    tester,
  ) async {
    await tester.pumpBilling(products, bills);

    expect(find.text('No active bills'), findsOneWidget);
    await tester.tap(find.byKey(createDraftButtonKey));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bill #1'), findsWidgets);
    expect((await bills.listDrafts()).items, hasLength(1));
  });

  billingTestWidgets('switches between independent draft bills', (
    tester,
  ) async {
    await bills.createDraftAuto();
    await bills.createDraftAuto();
    await tester.pumpBilling(products, bills);

    expect(find.textContaining('Bill #2'), findsWidgets);
    await tester.tap(find.text('Bill #1').last);
    await tester.pumpAndSettle();

    expect(find.textContaining('Bill #1'), findsWidgets);
  });

  billingTestWidgets('adds a whole product from a barcode scan once', (
    tester,
  ) async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraftAuto();
    await tester.pumpBilling(products, bills, scanValue: 'soap-code');

    await tester.tap(find.byKey(emitBillingScanKey));
    await tester.pumpAndSettle();

    expect(find.text('Soap'), findsOneWidget);
    expect(find.text('₹10.00'), findsWidgets);
    expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
    expect(find.byKey(emitBillingScanKey), findsOneWidget);

    await tester.tap(find.byKey(emitBillingScanTwiceKey));
    await tester.pumpAndSettle();

    expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 2);
    expect(soap.stockBaseQuantity, 10);
  });

  billingTestWidgets('rapid distinct barcodes add two lines in order', (
    tester,
  ) async {
    await products.createProduct(
      pieceDraft(name: 'Soap', barcode: 'soap-code', stock: 10),
    );
    await products.createProduct(
      pieceDraft(name: 'Brush', barcode: 'brush-code', stock: 10),
    );
    final draft = await bills.createDraftAuto();
    await tester.pumpBilling(
      products,
      bills,
      scannerBuilder: (controller, analysisEnabled, onDetected) =>
          _rapidScanBuilder(
            analysisEnabled: analysisEnabled,
            onDetected: onDetected,
            barcodes: const ['soap-code', 'brush-code'],
          ),
    );

    await tester.tap(find.byKey(emitRapidScansKey));
    await tester.pumpAndSettle();

    final saved = await bills.getById(draft.id);
    expect(saved!.lines.map((line) => line.productName), ['Soap', 'Brush']);
    expect(saved.lines.map((line) => line.baseQuantity), [1, 1]);
  });

  billingTestWidgets('rapid repeated barcode adds one line', (tester) async {
    await products.createProduct(
      pieceDraft(name: 'Soap', barcode: 'soap-code', stock: 10),
    );
    final draft = await bills.createDraftAuto();
    await tester.pumpBilling(
      products,
      bills,
      scannerBuilder: (controller, analysisEnabled, onDetected) =>
          _rapidScanBuilder(
            analysisEnabled: analysisEnabled,
            onDetected: onDetected,
            barcodes: const ['soap-code', 'soap-code', 'soap-code'],
          ),
    );

    await tester.tap(find.byKey(emitRapidScansKey));
    await tester.pumpAndSettle();

    final saved = await bills.getById(draft.id);
    expect(saved!.lines, hasLength(1));
    expect(saved.lines.single.productName, 'Soap');
    expect(saved.lines.single.baseQuantity, 1);
  });

  billingTestWidgets('pauses scanner callbacks while product search is open', (
    tester,
  ) async {
    await products.createProduct(pieceDraft(stock: 10));
    await bills.createDraftAuto();
    await tester.pumpBilling(products, bills);

    await tester.tap(find.byKey(searchBillingProductKey));
    await tester.pumpAndSettle();

    expect(find.byKey(emitBillingScanKey), findsNothing);
    expect(find.byKey(billingProductSearchInputKey), findsOneWidget);
  });

  billingTestWidgets('asks quantity for a single-option gram product', (
    tester,
  ) async {
    await products.createProduct(
      ProductDraft(
        barcode: 'spice-code',
        name: 'Spice',
        costPricePaise: 1,
        defaultSellingPricePaise: 2,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 100,
        sellingOptions: const [
          SellingOptionDraft(
            label: 'gram',
            baseUnitsPerInputUnit: 1,
            pricePaise: 2,
            pricedBaseQuantity: 1,
            kind: SellingOptionKind.measured,
          ),
        ],
      ),
    );
    await bills.createDraftAuto();
    await tester.pumpBilling(products, bills, scanValue: 'spice-code');

    await tester.tap(find.byKey(emitBillingScanKey));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.byKey(quantityInputKey), findsOneWidget);
  });

  testWidgets('shows a recoverable message when draft creation fails', (
    tester,
  ) async {
    await tester.pumpBilling(products, _FailingCreateBillingRepository());

    await tester.tap(find.byKey(createDraftButtonKey));
    await tester.pumpAndSettle();

    expect(find.textContaining('database unavailable'), findsOneWidget);
  });

  billingTestWidgets(
    'prompts for loose quantity and reports invalid precision',
    (tester) async {
      await products.createProduct(riceDraft(stock: 10000));
      final draft = await bills.createDraftAuto();
      await tester.pumpBilling(products, bills, scanValue: 'rice-code');

      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(quantityInputKey), '0.0001');
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pump();

      expect(
        find.text('Quantity is smaller than the base unit'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(quantityInputKey), '0.5');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      final bill = await bills.getById(draft.id);
      expect(bill!.lines.single.baseQuantity, 500);
      expect(bill.totalPaise, 2650);
      expect(find.text('₹26.50'), findsWidgets);
    },
  );

  billingTestWidgets('shows recovery when a scanned barcode is unknown', (
    tester,
  ) async {
    await bills.createDraftAuto();
    await tester.pumpBilling(products, bills, scanValue: 'missing');

    await tester.tap(find.byKey(emitBillingScanKey));
    await tester.pumpAndSettle();

    expect(find.text('Product not found'), findsOneWidget);
    expect(find.byKey(searchBillingProductKey), findsOneWidget);
  });

  billingTestWidgets('searches and adds a product without a barcode', (
    tester,
  ) async {
    await products.createProduct(
      pieceDraft(name: 'Loose sweets', barcode: null, stock: 20),
    );
    final draft = await bills.createDraftAuto();
    await tester.pumpBilling(products, bills);

    await tester.tap(find.byKey(searchBillingProductKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(billingProductSearchInputKey), 'sweet');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Loose sweets').last);
    await tester.pumpAndSettle();

    expect(
      (await bills.getById(draft.id))!.lines.single.productName,
      'Loose sweets',
    );
  });

  billingTestWidgets('removes a line and updates the running total', (
    tester,
  ) async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraftAuto();
    final withLine = await bills.addLineAuto(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
    );
    await tester.pumpBilling(products, bills);
    await tester.openCart();

    expect(find.text('₹20.00'), findsWidgets);
    await tester.tap(
      find.byKey(ValueKey('remove-line-${withLine.lines.single.id}')),
    );
    await tester.pumpAndSettle();

    expect((await bills.getById(draft.id))!.lines, isEmpty);
    expect(find.text('₹0.00'), findsWidgets);
  });

  billingTestWidgets(
    'increments and decrements line quantity using stepper buttons',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraftAuto();
      final withLine = await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
      );
      final lineId = withLine.lines.single.id;
      await tester.pumpBilling(products, bills);
      await tester.openCart();

      expect(find.text('1'), findsWidgets);
      expect(find.text('₹10.00'), findsWidgets);

      // Increment
      await tester.tap(find.byKey(ValueKey('increment-line-$lineId')));
      await tester.pumpAndSettle();

      expect(find.text('2'), findsWidgets);
      expect(find.text('₹20.00'), findsWidgets);
      expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 2);

      // Decrement
      await tester.tap(find.byKey(ValueKey('decrement-line-$lineId')));
      await tester.pumpAndSettle();

      expect(find.text('1'), findsWidgets);
      expect(find.text('₹10.00'), findsWidgets);
      expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
    },
  );

  billingTestWidgets('edits a fixed line quantity through the quantity sheet', (
    tester,
  ) async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraftAuto();
    final withLine = await bills.addLineAuto(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
    );
    final lineId = withLine.lines.single.id;
    final tracking = _TrackingBillingRepository(bills);
    await tester.pumpBilling(products, tracking);
    await tester.openCart();

    await tester.tap(find.byKey(ValueKey('edit-quantity-line-$lineId')));
    await tester.pumpAndSettle();

    expect(find.text('Update line · ₹10'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(quantityIncrementKey));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(addQuantityKey));
    await tester.pumpAndSettle();

    expect(find.text('₹50.00'), findsWidgets);
    expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 5);
    expect(tracking.updateLineOptionIds, [null]);
  });

  group('sale-kind aware cart lines', () {
    Future<Product> riceWithSack() => products.createProduct(
      const ProductDraft(
        barcode: 'rice-multi',
        name: 'Rice',
        costPricePaise: 4000,
        defaultSellingPricePaise: 6000,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 200000,
        sellingOptions: [
          SellingOptionDraft(
            label: 'Loose',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 6000,
            pricedBaseQuantity: 1000,
            kind: SellingOptionKind.measured,
          ),
          SellingOptionDraft(
            label: 'Sack (25 kg)',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 135000,
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
          ),
        ],
      ),
    );

    SellingOption loose(Product p) =>
        p.sellingOptions.firstWhere((o) => o.label == 'Loose');
    SellingOption sack(Product p) =>
        p.sellingOptions.firstWhere((o) => o.label == 'Sack (25 kg)');

    billingTestWidgets('measured line has no stepper and edits via the sheet', (
      tester,
    ) async {
      final rice = await riceWithSack();
      final draft = await bills.createDraftAuto();
      final withLine = await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: loose(rice),
          baseQuantity: 2500,
        ),
      );
      final lineId = withLine.lines.single.id;
      final tracking = _TrackingBillingRepository(bills);
      await tester.pumpBilling(products, tracking);
      await tester.openCart();

      expect(find.byKey(ValueKey('increment-line-$lineId')), findsNothing);
      expect(find.byKey(ValueKey('decrement-line-$lineId')), findsNothing);
      expect(find.text('2.5 kg at ₹60/kg'), findsOneWidget);

      await tester.tap(find.byKey(ValueKey('edit-quantity-line-$lineId')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 kg'));
      await tester.pumpAndSettle();
      expect(find.text('Update line · ₹60'), findsOneWidget);
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      final line = (await bills.getById(draft.id))!.lines.single;
      expect(line.baseQuantity, 1000);
      expect(line.sellingOptionId, loose(rice).id);
      expect(tracking.updateLineOptionIds, [null]);
    });

    billingTestWidgets('fixed pack steps exactly one pack', (tester) async {
      final rice = await riceWithSack();
      final draft = await bills.createDraftAuto();
      final withLine = await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: sack(rice),
          baseQuantity: 25000,
        ),
      );
      final lineId = withLine.lines.single.id;
      await tester.pumpBilling(products, bills);
      await tester.openCart();

      expect(
        find.text('1 Sack (25 kg) · uses 25 kg from stock'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(ValueKey('increment-line-$lineId')));
      await tester.pumpAndSettle();

      expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 50000);
    });

    billingTestWidgets(
      'changing option sends one atomic update and leaves other drafts alone',
      (tester) async {
        final rice = await riceWithSack();
        final other = await bills.createDraftAuto();
        final otherWithLine = await bills.addLineAuto(
          AddBillLine(
            billId: other.id,
            product: rice,
            sellingOption: loose(rice),
            baseQuantity: 1000,
          ),
        );
        final draft = await bills.createDraftAuto();
        final withLine = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: rice,
            sellingOption: loose(rice),
            baseQuantity: 25000,
          ),
        );
        final lineId = withLine.lines.single.id;
        final tracking = _TrackingBillingRepository(bills);
        await tester.pumpBilling(products, tracking);
        await tester.openCart();

        await tester.tap(find.byKey(ValueKey('edit-quantity-line-$lineId')));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButtonFormField<SellingOption>));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Sack (25 kg)').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();

        expect(tracking.removeLineKeys, isEmpty);
        expect(tracking.addLineKeys, isEmpty);
        expect(tracking.updateLineOptionIds, [sack(rice).id]);
        final updated = (await bills.getById(draft.id))!;
        expect(updated.lines, hasLength(1));
        expect(updated.lines.single.sellingOptionId, sack(rice).id);
        expect(updated.lines.single.baseQuantity, 25000);
        final untouched = (await bills.getById(other.id))!;
        expect(untouched.version, otherWithLine.version);
        expect(untouched.lines.single.sellingOptionId, loose(rice).id);
      },
    );

    billingTestWidgets(
      'inactive target keeps the line and reports the problem',
      (tester) async {
        final rice = await riceWithSack();
        final draft = await bills.createDraftAuto();
        final withLine = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: rice,
            sellingOption: loose(rice),
            baseQuantity: 25000,
          ),
        );
        final lineId = withLine.lines.single.id;
        final tracking = _TrackingBillingRepository(bills)
          ..updateLineError = const SellingOptionInactiveException();
        await tester.pumpBilling(products, tracking);
        await tester.openCart();

        await tester.tap(find.byKey(ValueKey('edit-quantity-line-$lineId')));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButtonFormField<SellingOption>));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Sack (25 kg)').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();

        final line = (await bills.getById(draft.id))!.lines.single;
        expect(line.sellingOptionId, loose(rice).id);
        expect(line.baseQuantity, 25000);
        expect(find.textContaining('no longer available'), findsWidgets);
      },
    );

    testWidgets('cart lines lay out at 200% text on a compact phone', (
      tester,
    ) async {
      final rice = await riceWithSack();
      final draft = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: loose(rice),
          baseQuantity: 2500,
        ),
      );
      final bill = await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: sack(rice),
          baseQuantity: 50000,
        ),
      );

      await pumpCompactDevice(
        tester,
        MaterialApp(
          home: Scaffold(
            body: BillCart(
              bill: bill,
              onIncrementLine: (_) {},
              onDecrementLine: (_) {},
              onEditQuantity: (_) {},
              onDeleteLine: (_) {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining('2.5 kg at ₹60/kg'), findsOneWidget);
      expect(
        find.textContaining('2 × Sack (25 kg) · uses 50 kg from stock'),
        findsOneWidget,
      );
    });
  });

  billingTestWidgets(
    'a product whose only way to sell is a sack adds one sack directly',
    (tester) async {
      await products.createProduct(
        ProductDraft(
          barcode: 'sack-code',
          name: 'Rice Sack',
          costPricePaise: 100000,
          defaultSellingPricePaise: 135000,
          baseUnit: BaseUnit.gram,
          openingStockBaseQuantity: 100000,
          sellingOptions: const [
            SellingOptionDraft(
              label: '25 kg sack',
              baseUnitsPerInputUnit: 25000,
              pricePaise: 135000,
              pricedBaseQuantity: 25000,
              kind: SellingOptionKind.fixed,
            ),
          ],
        ),
      );
      final draft = await bills.createDraftAuto();
      await tester.pumpBilling(products, bills, scanValue: 'sack-code');

      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();

      expect(find.byKey(addQuantityKey), findsNothing);
      final line = (await bills.getById(draft.id))!.lines.single;
      expect(line.baseQuantity, 25000);
      expect(line.lineTotalPaise, 135000);
    },
  );

  billingTestWidgets(
    'uses stepper buttons in quantity sheet to adjust quantity before adding',
    (tester) async {
      await products.createProduct(
        ProductDraft(
          barcode: 'pack-code',
          name: 'Rice Sack',
          costPricePaise: 4000,
          defaultSellingPricePaise: 5300,
          baseUnit: BaseUnit.gram,
          openingStockBaseQuantity: 100000,
          sellingOptions: const [
            SellingOptionDraft(
              label: 'Sack',
              baseUnitsPerInputUnit: 1000,
              pricePaise: 5300,
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.fixed,
            ),
            // A second active option is what makes the cashier choose.
            SellingOptionDraft(
              label: 'Half sack',
              baseUnitsPerInputUnit: 500,
              pricePaise: 2700,
              pricedBaseQuantity: 500,
              kind: SellingOptionKind.fixed,
            ),
          ],
        ),
      );
      final draft = await bills.createDraftAuto();
      await tester.pumpBilling(products, bills, scanValue: 'pack-code');

      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();

      expect(find.text('Rice Sack'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byKey(quantityIncrementKey));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byKey(quantityDecrementKey));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1000);
    },
  );

  billingTestWidgets(
    'keeps a draft intact when completion has insufficient stock',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 0));
      final draft = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
      );
      final blockBills = DriftBillingRepository(
        database,
        stockPolicy: StockPolicy.block,
      );
      await tester.pumpBilling(products, blockBills);

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(payShortageContinueKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(confirmCashPaymentKey));
      await tester.pumpAndSettle();

      await tester.openCart();
      expect(
        find.textContaining('These items need 1 item; the stock count says 0 items'),
        findsOneWidget,
      );
      expect((await bills.getById(draft.id))!.status.name, 'draft');
    },
  );

  group('inactive products in Billing', () {
    Future<Product> pieWithBox() => products.createProduct(
      const ProductDraft(
        barcode: 'pie-code',
        name: 'Choco Pie',
        costPricePaise: 1000,
        defaultSellingPricePaise: 1500,
        baseUnit: BaseUnit.piece,
        openingStockBaseQuantity: 240,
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
      ),
    );

    billingTestWidgets(
      'scanning an inactive product adds nothing and points to Inventory',
      (tester) async {
        final pie = await pieWithBox();
        final draft = await bills.createDraftAuto();
        await products.deactivateProduct(pie, idempotencyKey: 'off');
        await tester.pumpBilling(products, bills, scanValue: 'pie-code');

        await tester.tap(find.byKey(emitBillingScanKey));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'This product is not currently active. Restore it from Inventory before selling.',
          ),
          findsOneWidget,
        );
        expect((await bills.getById(draft.id))!.lines, isEmpty);
        expect(find.byType(BottomSheet), findsNothing);
      },
    );

    billingTestWidgets(
      'manual product search never offers an inactive product',
      (tester) async {
        final pie = await pieWithBox();
        await bills.createDraftAuto();
        await products.createProduct(pieceDraft(stock: 5));
        await products.deactivateProduct(pie, idempotencyKey: 'off');
        await tester.pumpBilling(products, bills);

        await tester.tap(find.byKey(searchBillingProductKey));
        await tester.pumpAndSettle();

        expect(find.text('Choco Pie'), findsNothing);
        expect(find.text('Soap'), findsOneWidget);
      },
    );

    billingTestWidgets(
      'scanning a switched-off pack adds nothing and does not fall back',
      (tester) async {
        final pie = await pieWithBox();
        final draft = await bills.createDraftAuto();
        final single = pie.sellingOptions.firstWhere(
          (o) => o.label == 'Single pie',
        );
        final box = pie.sellingOptions.firstWhere(
          (o) => o.label == 'Box of 12',
        );
        await products.updateProduct(
          pie.copyWith(
            sellingOptions: [single],
            retiredSellingOptions: [box.copyWith(isActive: false)],
          ),
        );
        await tester.pumpBilling(products, bills, scanValue: 'box-code');

        await tester.tap(find.byKey(emitBillingScanKey));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'This pack is not currently sold. Turn it on in Inventory before selling.',
          ),
          findsOneWidget,
        );
        expect((await bills.getById(draft.id))!.lines, isEmpty);
      },
    );

    billingTestWidgets(
      'a line already on the bill can change quantity but not its way to sell',
      (tester) async {
        final pie = await pieWithBox();
        final draft = await bills.createDraftAuto();
        final box = pie.sellingOptions.firstWhere(
          (o) => o.label == 'Box of 12',
        );
        final withLine = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: pie,
            sellingOption: box,
            baseQuantity: 12,
          ),
        );
        final lineId = withLine.lines.single.id;
        await products.deactivateProduct(pie, idempotencyKey: 'off');
        await tester.pumpBilling(products, bills);
        await tester.openCart();

        await tester.tap(find.byKey(ValueKey('edit-quantity-line-$lineId')));
        await tester.pumpAndSettle();

        // Only the line's own option is offered; no switching to another way.
        expect(
          find.byType(DropdownButtonFormField<SellingOption>),
          findsNothing,
        );
        await tester.tap(find.byKey(quantityIncrementKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(addQuantityKey));
        await tester.pumpAndSettle();

        final line = (await bills.getById(draft.id))!.lines.single;
        expect(line.sellingOptionId, box.id);
        expect(line.baseQuantity, 24);
      },
    );

    billingTestWidgets(
      'an inactive product cannot have its line reopened on a switched-off pack',
      (tester) async {
        final pie = await pieWithBox();
        final draft = await bills.createDraftAuto();
        final single = pie.sellingOptions.firstWhere(
          (o) => o.label == 'Single pie',
        );
        final box = pie.sellingOptions.firstWhere(
          (o) => o.label == 'Box of 12',
        );
        final withLine = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: pie,
            sellingOption: box,
            baseQuantity: 12,
          ),
        );
        final lineId = withLine.lines.single.id;
        final updated = await products.updateProduct(
          pie.copyWith(
            sellingOptions: [single],
            retiredSellingOptions: [box.copyWith(isActive: false)],
          ),
        );
        await products.deactivateProduct(updated, idempotencyKey: 'off');
        await tester.pumpBilling(products, bills);
        await tester.openCart();

        await tester.tap(find.byKey(ValueKey('edit-quantity-line-$lineId')));
        await tester.pumpAndSettle();

        expect(find.byKey(addQuantityKey), findsNothing);
        expect(
          find.textContaining('This product is not currently active'),
          findsOneWidget,
        );
        expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 12);
      },
    );
  });

  group('compact phone layout', () {
    Future<void> compact(WidgetTester tester, {double textScale = 2.0}) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }

    billingTestWidgets(
      'whole billing page fits 360 x 640 at 200% text with reachable actions',
      (tester) async {
        final soap = await products.createProduct(pieceDraft(stock: 10));
        final draft = await bills.createDraftAuto();
        await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: soap,
            sellingOption: soap.sellingOptions.single,
            baseQuantity: 3,
          ),
        );
        await compact(tester);
        await tester.pumpBilling(products, bills);

        expect(tester.takeException(), isNull);
        for (final key in [completeBillButtonKey, searchBillingProductKey]) {
          final rect = tester.getRect(find.byKey(key));
          expect(rect.height, greaterThanOrEqualTo(48), reason: '$key height');
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(360));
          expect(rect.bottom, lessThanOrEqualTo(640));
        }
        await tester.openCart();
        expect(find.textContaining('Soap'), findsWidgets);
      },
    );

    billingTestWidgets('normal text size keeps search and pay on one row', (
      tester,
    ) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
      );
      await tester.pumpBilling(products, bills);

      final search = tester.getRect(find.byKey(searchBillingProductKey));
      final pay = tester.getRect(find.byKey(completeBillButtonKey));
      expect((search.center.dy - pay.center.dy).abs(), lessThan(1));
    });

    billingTestWidgets('long store name and a multi-bill chip row still fit', (
      tester,
    ) async {
      await bills.createDraftAuto();
      await bills.createDraftAuto();
      await bills.createDraftAuto();
      await compact(tester);
      await tester.pumpBilling(products, bills);

      expect(tester.takeException(), isNull);
    });

    billingTestWidgets(
      'the offline sync strip fits a compact device at 200% text',
      (tester) async {
        await bills.createDraftAuto();
        await compact(tester);
        await tester.pumpBilling(
          products,
          bills,
          extraOverrides: [
            connectivityMonitorProvider.overrideWithValue(
              const _FixedConnectivity(online: false),
            ),
          ],
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(draftSyncStatusKey), findsOneWidget);
        expect(find.text('Offline'), findsOneWidget);
        final strip = tester.getRect(find.byKey(draftSyncStatusKey));
        expect(strip.left, greaterThanOrEqualTo(0));
        expect(strip.right, lessThanOrEqualTo(360));
      },
    );
  });

  group('stock reserved for orders', () {
    billingTestWidgets(
      'warns on a line over free stock and checkout still completes',
      (tester) async {
        final soap = await products.createProduct(pieceDraft(stock: 10));
        await (database.update(database.products)
              ..where((table) => table.id.equals(soap.id)))
            .write(const ProductsCompanion(committedBaseQuantity: Value(8)));
        final draft = await bills.createDraftAuto();
        await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: soap,
            sellingOption: soap.sellingOptions.single,
            baseQuantity: 3,
          ),
        );
        await tester.pumpBilling(products, bills);
        await tester.openCart();

        expect(
          find.text('Some of this stock is held for orders'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(payByCashKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        expect((await bills.getById(draft.id))!.status.name, 'completed');
      },
    );
  });

  group('checkout stock shortage recovery', () {
    Future<
      ({
        Product rice,
        Bill other,
        Bill active,
        BillLine sackLine,
        BillLine looseLine,
      })
    >
    shortRiceBills() async {
      final rice = await products.createProduct(
        const ProductDraft(
          barcode: 'rice-short',
          name: 'Rice',
          costPricePaise: 4000,
          defaultSellingPricePaise: 6000,
          baseUnit: BaseUnit.gram,
          openingStockBaseQuantity: 25000,
          sellingOptions: [
            SellingOptionDraft(
              label: 'Loose',
              baseUnitsPerInputUnit: 1000,
              pricePaise: 6000,
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
            ),
            SellingOptionDraft(
              label: 'Sack',
              baseUnitsPerInputUnit: 25000,
              pricePaise: 135000,
              pricedBaseQuantity: 25000,
              kind: SellingOptionKind.fixed,
            ),
          ],
        ),
      );
      final loose = rice.sellingOptions.firstWhere((o) => o.label == 'Loose');
      final sack = rice.sellingOptions.firstWhere((o) => o.label == 'Sack');
      final other = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: other.id,
          product: rice,
          sellingOption: loose,
          baseQuantity: 1000,
        ),
      );
      final active = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: active.id,
          product: rice,
          sellingOption: sack,
          baseQuantity: 25000,
        ),
      );
      final withBoth = await bills.addLineAuto(
        AddBillLine(
          billId: active.id,
          product: rice,
          sellingOption: loose,
          baseQuantity: 5000,
        ),
      );
      return (
        rice: rice,
        other: (await bills.getById(other.id))!,
        active: withBoth,
        sackLine: withBoth.lines.firstWhere(
          (l) => l.sellingOptionId == sack.id,
        ),
        looseLine: withBoth.lines.firstWhere(
          (l) => l.sellingOptionId == loose.id,
        ),
      );
    }

    Future<void> payCash(WidgetTester tester) async {
      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(payShortageContinueKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(confirmCashPaymentKey));
      await tester.pumpAndSettle();
    }

    final message = find.text(
      'These items need 30 kg; the stock count says 25 kg',
    );

    billingTestWidgets(
      'returns to the intact draft and marks every line of the short product',
      (tester) async {
        final blockBills = DriftBillingRepository(
          database,
          stockPolicy: StockPolicy.block,
        );
        final fx = await shortRiceBills();
        await tester.pumpBilling(products, blockBills);

        await payCash(tester);
        await tester.openCart();

        expect(find.byKey(checkoutSheetKey), findsNothing);
        expect(message, findsOneWidget);
        expect(
          find.byKey(ValueKey('shortage-line-${fx.sackLine.id}')),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('shortage-line-${fx.looseLine.id}')),
          50,
          scrollable: find.descendant(
            of: find.byType(BillCart),
            matching: find.byType(Scrollable),
          ),
        );
        expect(
          find.byKey(ValueKey('shortage-line-${fx.looseLine.id}')),
          findsOneWidget,
        );
        final after = (await bills.getById(fx.active.id))!;
        expect(after.status, BillStatus.draft);
        expect(after.version, fx.active.version);
        expect(after.lines, hasLength(2));
        final untouched = (await bills.getById(fx.other.id))!;
        expect(untouched.version, fx.other.version);
        expect(untouched.lines, hasLength(1));
        expect((await products.getById(fx.rice.id))!.stockBaseQuantity, 25000);
      },
    );

    billingTestWidgets('removing a matching line clears the marker', (
      tester,
    ) async {
      final blockBills = DriftBillingRepository(
        database,
        stockPolicy: StockPolicy.block,
      );
      final fx = await shortRiceBills();
      await tester.pumpBilling(products, blockBills);
      await payCash(tester);
      await tester.openCart();
      expect(message, findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(ValueKey('remove-line-${fx.looseLine.id}')),
        50,
        scrollable: find.descendant(
          of: find.byType(BillCart),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.drag(
        find.descendant(
          of: find.byType(BillCart),
          matching: find.byType(Scrollable),
        ),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('remove-line-${fx.looseLine.id}')));
      await tester.pumpAndSettle();

      expect(message, findsNothing);
      expect(find.textContaining('Short on stock'), findsNothing);
    });

    billingTestWidgets('switching the active bill clears the marker', (
      tester,
    ) async {
      final blockBills = DriftBillingRepository(
        database,
        stockPolicy: StockPolicy.block,
      );
      await shortRiceBills();
      await tester.pumpBilling(products, blockBills);
      await payCash(tester);
      await tester.openCart();
      expect(message, findsOneWidget);

      await tester.collapseCart();
      await tester.tap(find.text('Bill #1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bill #2').last);
      await tester.pumpAndSettle();

      expect(message, findsNothing);
    });
  });

  billingTestWidgets(
    'completes one bill and leaves the neighboring draft active',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final neighboring = await bills.createDraftAuto();
      final active = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: active.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 2,
        ),
      );
      await tester.pumpBilling(products, bills);

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(confirmCashPaymentKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(doneNextBillKey));
      await tester.pumpAndSettle();

      expect(find.textContaining('Bill #1'), findsWidgets);
      expect((await bills.getById(active.id))!.status.name, 'completed');
      expect((await bills.getById(neighboring.id))!.lines, isEmpty);
      expect((await products.getById(soap.id))!.stockBaseQuantity, 8);
    },
  );

  billingTestWidgets(
    'uses distinct idempotency keys for different line mutation operations',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraftAuto();
      final line = (await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 5,
        ),
      )).lines.single;

      final tracking = _TrackingBillingRepository(bills);
      await tester.pumpBilling(products, tracking);
      await tester.openCart();

      // Increment line
      await tester.tap(find.byKey(ValueKey('increment-line-${line.id}')));
      await tester.pumpAndSettle();

      expect(tracking.updateLineKeys, hasLength(1));
      final incKey = tracking.updateLineKeys.single;
      expect(incKey, isNotNull);

      // Decrement line
      await tester.tap(find.byKey(ValueKey('decrement-line-${line.id}')));
      await tester.pumpAndSettle();

      expect(tracking.updateLineKeys, hasLength(2));
      final decKey = tracking.updateLineKeys[1];
      expect(decKey, isNotNull);
      expect(decKey, isNot(equals(incKey)));
    },
  );

  billingTestWidgets(
    'recovers from version conflict by invalidating drafts and showing reload notice',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraftAuto();
      final line = (await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 2,
        ),
      )).lines.single;

      final tracking = _TrackingBillingRepository(bills)
        ..updateLineError = const VersionConflictException(
          'Bill was modified elsewhere',
        );
      await tester.pumpBilling(products, tracking);
      await tester.openCart();

      await tester.tap(find.byKey(ValueKey('increment-line-${line.id}')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Bill was modified elsewhere. Reloaded latest.'),
        findsOneWidget,
      );
    },
  );

  billingTestWidgets(
    'disables mutation buttons while submission is in progress',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraftAuto();
      final line = (await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 2,
        ),
      )).lines.single;

      final tracking = _TrackingBillingRepository(bills);
      await tester.pumpBilling(products, tracking);
      await tester.openCart();

      final incButtonFinder = find.byKey(ValueKey('increment-line-${line.id}'));
      expect(tester.widget<IconButton>(incButtonFinder).onPressed, isNotNull);

      // Tap to submit
      await tester.tap(incButtonFinder);
      await tester.pump();

      // Completed
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(incButtonFinder).onPressed, isNotNull);
    },
  );

  billingTestWidgets(
    'reuses add-line idempotency key for equivalent loose inputs like 1 and 1.0',
    (tester) async {
      await products.createProduct(riceDraft(stock: 100000));
      await bills.createDraftAuto();
      final tracking = _TrackingBillingRepository(
        bills,
      )..addLineError = const NetworkUnavailableException('Connection dropped');
      await tester.pumpBilling(products, tracking, scanValue: 'rice-code');

      // 1 kg
      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(quantityInputKey), '1');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect(tracking.addLineKeys, hasLength(1));
      final firstKey = tracking.addLineKeys.single;
      expect(firstKey, isNotNull);

      // 1.0 kg should parse to the same base grams and reuse the key
      await tester.collapseCart();
      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(quantityInputKey), '1.0');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect(tracking.addLineKeys, hasLength(2));
      expect(tracking.addLineKeys[1], equals(firstKey));

      // 2 kg should generate a new key
      await tester.collapseCart();
      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(quantityInputKey), '2');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(addQuantityKey));
      await tester.pumpAndSettle();

      expect(tracking.addLineKeys, hasLength(3));
      expect(tracking.addLineKeys[2], isNot(equals(firstKey)));
    },
  );

  billingTestWidgets(
    'blocks duplicate in-flight taps and uses distinct key when switching from inc to dec',
    (tester) async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraftAuto();
      final line = (await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 2,
        ),
      )).lines.single;

      final tracking = _TrackingBillingRepository(bills);
      final completer = Completer<Bill>();
      tracking.onUpdateLine = (lineId, qty, key) => completer.future;

      await tester.pumpBilling(products, tracking);
      await tester.openCart();

      final incButtonFinder = find.byKey(ValueKey('increment-line-${line.id}'));
      final decButtonFinder = find.byKey(ValueKey('decrement-line-${line.id}'));

      // Tap to submit
      await tester.tap(incButtonFinder);
      await tester.pump();

      // While in flight, button is disabled and tapping it does not invoke repository again
      expect(tester.widget<IconButton>(incButtonFinder).onPressed, isNull);
      await tester.tap(incButtonFinder, warnIfMissed: false);
      expect(tracking.updateLineKeys, hasLength(1));

      // Complete the in-flight request
      completer.complete(
        bills.updateLineQuantity(
          billId: draft.id,
          billVersion: 1,
          lineId: line.id,
          baseQuantity: 3,
          idempotencyKey: const Uuid().v4(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(incButtonFinder).onPressed, isNotNull);

      // Now fail an increment
      tracking.onUpdateLine = null;
      tracking.updateLineError = const NetworkUnavailableException(
        'Connection dropped',
      );
      await tester.tap(incButtonFinder);
      await tester.pumpAndSettle();
      final incKey = tracking.updateLineKeys.last;

      // Tap decrement instead: must generate a different key
      tracking.updateLineError = null;
      await tester.tap(decButtonFinder);
      await tester.pumpAndSettle();
      final decKey = tracking.updateLineKeys.last;

      expect(decKey, isNot(equals(incKey)));
    },
  );
  group('embedder warm-up', () {
    billingTestWidgets('opening Billing warms the embedder exactly once', (
      tester,
    ) async {
      final embedder = _FakeWarmEmbedder();
      await tester.pumpBilling(
        products,
        bills,
        extraOverrides: [
          suggestionsEnabledProvider.overrideWithValue(true),
          imageEmbedderProvider.overrideWithValue(embedder),
        ],
      );
      await tester.pumpAndSettle();
      expect(embedder.warmUps, 1);
    });

    billingTestWidgets('does not warm up when suggestions are disabled', (
      tester,
    ) async {
      final embedder = _FakeWarmEmbedder();
      await tester.pumpBilling(
        products,
        bills,
        extraOverrides: [
          suggestionsEnabledProvider.overrideWithValue(false),
          imageEmbedderProvider.overrideWithValue(embedder),
        ],
      );
      await tester.pumpAndSettle();
      expect(embedder.warmUps, 0);
    });

    billingTestWidgets(
      'Billing renders and the scanner is usable while warmUp is still pending',
      (tester) async {
        await products.createProduct(pieceDraft(stock: 10));
        final draft = await bills.createDraftAuto();
        final embedder = _FakeWarmEmbedder(pending: true);
        await tester.pumpBilling(
          products,
          bills,
          scanValue: 'soap-code',
          extraOverrides: [
            suggestionsEnabledProvider.overrideWithValue(true),
            imageEmbedderProvider.overrideWithValue(embedder),
          ],
        );
        await tester.pumpAndSettle();
        expect(embedder.warmUps, 1);
        expect(find.byKey(suggestBillingItemKey), findsOneWidget);
        await tester.tap(find.byKey(emitBillingScanKey));
        await tester.pumpAndSettle();
        expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
      },
    );

    billingTestWidgets('a warmUp that throws does not surface an error', (
      tester,
    ) async {
      await bills.createDraftAuto();
      final embedder = _FakeWarmEmbedder(throws: true);
      await tester.pumpBilling(
        products,
        bills,
        extraOverrides: [
          suggestionsEnabledProvider.overrideWithValue(true),
          imageEmbedderProvider.overrideWithValue(embedder),
        ],
      );
      await tester.pumpAndSettle();
      expect(embedder.warmUps, 1);
      expect(tester.takeException(), isNull);
      expect(find.byKey(suggestBillingItemKey), findsOneWidget);
    });
  });

  group('barcode-less suggestions', () {
    billingTestWidgets(
      'flag off: no Suggest button and no chips, scanning still adds a product',
      (tester) async {
        await products.createProduct(pieceDraft(stock: 10));
        final draft = await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          scanValue: 'soap-code',
          extraOverrides: [suggestionsEnabledProvider.overrideWithValue(false)],
        );

        expect(find.byKey(suggestBillingItemKey), findsNothing);
        expect(find.byKey(suggestionChipsKey), findsNothing);

        await tester.tap(find.byKey(emitBillingScanKey));
        await tester.pumpAndSettle();
        expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
      },
    );

    billingTestWidgets(
      'flag on: Suggest shows chips and tapping a chip adds the product',
      (tester) async {
        final onion = await products.createProduct(
          pieceDraft(name: 'Loose onion', barcode: null, stock: 20),
        );
        final draft = await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          extraOverrides: _suggestionOverrides([
            ProductSuggestion(
              productId: onion.id,
              name: 'Loose onion',
              score: 0.9,
            ),
          ]),
        );

        await tester.tap(find.byKey(suggestBillingItemKey));
        await tester.pumpAndSettle();
        expect(find.byKey(suggestionChipKey(onion.id)), findsOneWidget);

        await tester.tap(find.byKey(suggestionChipKey(onion.id)));
        await tester.pumpAndSettle();

        expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
        expect(find.byKey(suggestionChipsKey), findsNothing);
      },
    );

    billingTestWidgets(
      'a failing suggestion request shows no chips and scanning keeps working',
      (tester) async {
        await products.createProduct(pieceDraft(stock: 10));
        final draft = await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          scanValue: 'soap-code',
          extraOverrides: _suggestionOverrides(
            const [],
            error: Exception('503 matching_unavailable'),
          ),
        );

        await tester.tap(find.byKey(suggestBillingItemKey));
        await tester.pumpAndSettle();
        expect(find.byKey(suggestionChipsKey), findsNothing);

        await tester.tap(find.byKey(emitBillingScanKey));
        await tester.pumpAndSettle();
        expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
      },
    );

    billingTestWidgets(
      'a chip for a product that no longer exists clears the chips without crashing',
      (tester) async {
        final draft = await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          extraOverrides: _suggestionOverrides(const [
            ProductSuggestion(
              productId: 'does-not-exist',
              name: 'Ghost',
              score: 0.5,
            ),
          ]),
        );

        await tester.tap(find.byKey(suggestBillingItemKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(suggestionChipKey('does-not-exist')));
        await tester.pumpAndSettle();

        expect(find.byKey(suggestionChipsKey), findsNothing);
        expect((await bills.getById(draft.id))!.lines, isEmpty);
      },
    );

    billingTestWidgets('a barcode scan clears the chips', (tester) async {
      await products.createProduct(pieceDraft(stock: 10));
      final onion = await products.createProduct(
        pieceDraft(name: 'Loose onion', barcode: null, stock: 20),
      );
      await bills.createDraftAuto();
      await tester.pumpBilling(
        products,
        bills,
        scanValue: 'soap-code',
        extraOverrides: _suggestionOverrides([
          ProductSuggestion(
            productId: onion.id,
            name: 'Loose onion',
            score: 0.9,
          ),
        ]),
      );

      await tester.tap(find.byKey(suggestBillingItemKey));
      await tester.pumpAndSettle();
      expect(find.byKey(suggestionChipsKey), findsOneWidget);

      await tester.tap(find.byKey(emitBillingScanKey));
      await tester.pumpAndSettle();
      expect(find.byKey(suggestionChipsKey), findsNothing);
    });

    billingTestWidgets('chips are not shown on another bill', (tester) async {
      final onion = await products.createProduct(
        pieceDraft(name: 'Loose onion', barcode: null, stock: 20),
      );
      await bills.createDraftAuto();
      await bills.createDraftAuto();
      await tester.pumpBilling(
        products,
        bills,
        extraOverrides: _suggestionOverrides([
          ProductSuggestion(
            productId: onion.id,
            name: 'Loose onion',
            score: 0.9,
          ),
        ]),
      );

      await tester.tap(find.byKey(suggestBillingItemKey));
      await tester.pumpAndSettle();
      expect(find.byKey(suggestionChipsKey), findsOneWidget);

      await tester.tap(find.text('Bill #1').last);
      await tester.pumpAndSettle();
      expect(find.byKey(suggestionChipsKey), findsNothing);

      await tester.tap(find.text('Bill #2').last);
      await tester.pumpAndSettle();
      expect(find.byKey(suggestionChipsKey), findsNothing);
    });

    billingTestWidgets(
      'a failed product lookup after a chip tap says so, keeps the chips and adds nothing',
      (tester) async {
        final onion = await products.createProduct(
          pieceDraft(name: 'Loose onion', barcode: null, stock: 20),
        );
        final draft = await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          catalogReader: _GetByIdFails(products),
          extraOverrides: _suggestionOverrides([
            ProductSuggestion(
              productId: onion.id,
              name: 'Loose onion',
              score: 0.9,
            ),
          ]),
        );

        await tester.tap(find.byKey(suggestBillingItemKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(suggestionChipKey(onion.id)));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Could not add that item'), findsOneWidget);
        expect(find.byKey(suggestionChipsKey), findsOneWidget);
        expect((await bills.getById(draft.id))!.lines, isEmpty);
      },
    );

    billingTestWidgets('Suggest is disabled while the search sheet is open', (
      tester,
    ) async {
      await products.createProduct(pieceDraft(stock: 10));
      await bills.createDraftAuto();
      await tester.pumpBilling(
        products,
        bills,
        extraOverrides: _suggestionOverrides(const []),
      );

      var button = tester.widget<IconButton>(find.byKey(suggestBillingItemKey));
      expect(button.onPressed, isNotNull);

      await tester.tap(find.byKey(searchBillingProductKey));
      await tester.pumpAndSettle();

      button = tester.widget<IconButton>(
        find.byKey(suggestBillingItemKey, skipOffstage: false),
      );
      expect(button.onPressed, isNull);
    });

    group('single-camera scanner (automatic suggestions)', () {
      List<Override> autoOverrides(
        List<ProductSuggestion> suggestions, {
        Object? error,
        StillCapture? capture,
        _FakeMatches? matches,
        bool? autoOnSteady = true,
      }) => [
        ..._suggestionOverrides(
          suggestions,
          error: error,
          capture: capture,
          matches: matches,
        ),
        if (autoOnSteady != null)
          autoSuggestOnObjectSteadyProvider.overrideWithValue(autoOnSteady),
        billingSingleCameraScannerBuilderProvider.overrideWithValue(
          (
            controller,
            analysisEnabled,
            onDetected,
            onObjectSteady,
            onCameraFailure,
          ) => Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 160),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton(
                    key: emitBillingScanKey,
                    onPressed: () => onDetected('soap-code'),
                    child: const Text('Emit scan'),
                  ),
                  FilledButton(
                    key: emitObjectSteadyKey,
                    onPressed: () => onObjectSteady(
                      () async => Uint8List.fromList([1, 2, 3]),
                    ),
                    child: const Text('Object steady'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];

      billingTestWidgets(
        'object steady does not start a suggestion by default',
        (tester) async {
          await products.createProduct(pieceDraft(stock: 10));
          await bills.createDraftAuto();
          final matches = _FakeMatches(const []);
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: autoOverrides(
              const [],
              matches: matches,
              autoOnSteady: null,
            ),
          );
          await tester.tap(find.byKey(emitObjectSteadyKey));
          await tester.pumpAndSettle();
          expect(matches.calls, 0);
        },
      );

      billingTestWidgets(
        'object steady starts a suggestion when autoSuggestOnObjectSteadyProvider is true',
        (tester) async {
          await products.createProduct(pieceDraft(stock: 10));
          await bills.createDraftAuto();
          final matches = _FakeMatches(const []);
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: autoOverrides(const [], matches: matches),
          );
          await tester.tap(find.byKey(emitObjectSteadyKey));
          await tester.pumpAndSettle();
          expect(matches.calls, 1);
        },
      );

      group('manual Suggest keeps the single camera live', () {
        late List<bool> analysis;
        late _FakeCamera camera;

        List<Override> liveCameraOverrides(
          ProductMatchRepository matches, {
          Duration? timeout,
        }) {
          analysis = [];
          camera = _FakeCamera();
          var attached = false;
          return [
            ..._suggestionOverrides(const [], matches: matches),
            autoSuggestOnObjectSteadyProvider.overrideWithValue(false),
            if (timeout != null)
              suggestionTimeoutProvider.overrideWithValue(timeout),
            billingSingleCameraScannerBuilderProvider.overrideWithValue((
              controller,
              analysisEnabled,
              onDetected,
              onObjectSteady,
              onCameraFailure,
            ) {
              if (!attached) {
                attached = true;
                controller.attach(camera);
              }
              analysis.add(analysisEnabled);
              return const SizedBox();
            }),
          ];
        }

        billingTestWidgets(
          'suggest captures a still without pausing analysis',
          (tester) async {
            await products.createProduct(pieceDraft(stock: 10));
            await bills.createDraftAuto();
            final matches = _GatedMatches();
            await tester.pumpBilling(
              products,
              bills,
              singleCameraScannerEnabled: null,
              extraOverrides: liveCameraOverrides(matches),
            );
            await tester.pumpAndSettle();
            expect(
              analysis,
              isNotEmpty,
              reason: 'single-camera scanning must be the production default',
            );
            await tester.tap(find.byKey(suggestBillingItemKey));
            await tester.pump();
            await tester.pump();
            // The photo reaches the model without stopping the scanner image
            // stream, so Android CameraX has no stop/capture/restart boundary.
            expect(analysis.last, isTrue);
            expect(camera.pictures, 1);
            expect(camera.disposed, isFalse);
            expect(matches.calls, 1);
            matches.gate.complete();
            await tester.pumpAndSettle();
            expect(analysis.last, isTrue);
          },
        );

        billingTestWidgets('a failed suggestion leaves the camera live', (
          tester,
        ) async {
          await products.createProduct(pieceDraft(stock: 10));
          await bills.createDraftAuto();
          final matches = _GatedMatches(fails: true);
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: liveCameraOverrides(matches),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(suggestBillingItemKey));
          await tester.pump();
          await tester.pump();
          expect(analysis.last, isTrue);
          matches.gate.complete();
          await tester.pumpAndSettle();
          expect(analysis.last, isTrue);
          expect(camera.disposed, isFalse);
        });

        billingTestWidgets('a timed-out suggestion leaves the camera live', (
          tester,
        ) async {
          await products.createProduct(pieceDraft(stock: 10));
          await bills.createDraftAuto();
          final matches = _GatedMatches();
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: liveCameraOverrides(
              matches,
              timeout: const Duration(milliseconds: 50),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(suggestBillingItemKey));
          await tester.pump();
          await tester.pump();
          expect(analysis.last, isTrue);
          await tester.pump(const Duration(milliseconds: 200));
          await tester.pumpAndSettle();
          expect(analysis.last, isTrue);
          expect(camera.disposed, isFalse);
        });

        billingTestWidgets('a second tap while running does not leak a pause', (
          tester,
        ) async {
          await products.createProduct(pieceDraft(stock: 10));
          await bills.createDraftAuto();
          final matches = _GatedMatches();
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: liveCameraOverrides(matches),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(suggestBillingItemKey));
          await tester.pump();
          await tester.pump();
          await tester.tap(
            find.byKey(suggestBillingItemKey),
            warnIfMissed: false,
          );
          await tester.pump();
          expect(matches.calls, 1);
          expect(analysis.last, isTrue);

          matches.gate.complete();
          await tester.pumpAndSettle();
          expect(analysis.last, isTrue);
        });
      });

      billingTestWidgets('suggest button visible in single camera mode', (
        tester,
      ) async {
        await products.createProduct(pieceDraft(stock: 10));
        await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          singleCameraScannerEnabled: true,
          extraOverrides: autoOverrides(const [], autoOnSteady: null),
        );
        expect(find.byKey(emitObjectSteadyKey), findsOneWidget);
        final button = tester.widget<IconButton>(
          find.byKey(suggestBillingItemKey),
        );
        expect(button.onPressed, isNotNull);
      });

      billingTestWidgets(
        'a steady object shows chips with no tap, and a chip adds the product',
        (tester) async {
          final onion = await products.createProduct(
            pieceDraft(name: 'Loose onion', barcode: null, stock: 20),
          );
          final draft = await bills.createDraftAuto();
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: autoOverrides([
              ProductSuggestion(
                productId: onion.id,
                name: 'Loose onion',
                score: 0.9,
              ),
            ]),
          );

          await tester.tap(find.byKey(emitObjectSteadyKey));
          await tester.pumpAndSettle();
          expect(find.byKey(suggestionChipKey(onion.id)), findsOneWidget);

          await tester.tap(find.byKey(suggestionChipKey(onion.id)));
          await tester.pumpAndSettle();
          expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
        },
      );

      billingTestWidgets('a barcode scan clears the chips', (tester) async {
        await products.createProduct(pieceDraft(stock: 10));
        final onion = await products.createProduct(
          pieceDraft(name: 'Loose onion', barcode: null, stock: 20),
        );
        await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          singleCameraScannerEnabled: true,
          extraOverrides: autoOverrides([
            ProductSuggestion(
              productId: onion.id,
              name: 'Loose onion',
              score: 0.9,
            ),
          ]),
        );
        await tester.tap(find.byKey(emitObjectSteadyKey));
        await tester.pumpAndSettle();
        expect(find.byKey(suggestionChipsKey), findsOneWidget);

        await tester.tap(find.byKey(emitBillingScanKey));
        await tester.pumpAndSettle();
        expect(find.byKey(suggestionChipsKey), findsNothing);
      });

      billingTestWidgets(
        'a failing request shows no chips and scanning keeps working',
        (tester) async {
          final draft = await bills.createDraftAuto();
          await products.createProduct(pieceDraft(stock: 10));
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: autoOverrides(const [], error: Exception('503')),
          );
          await tester.tap(find.byKey(emitObjectSteadyKey));
          await tester.pumpAndSettle();
          expect(find.byKey(suggestionChipsKey), findsNothing);

          await tester.tap(find.byKey(emitBillingScanKey));
          await tester.pumpAndSettle();
          expect((await bills.getById(draft.id))!.lines.single.baseQuantity, 1);
        },
      );

      billingTestWidgets(
        'the manual Suggest button stays and does not open a second camera',
        (tester) async {
          await products.createProduct(pieceDraft(stock: 10));
          await bills.createDraftAuto();
          final capture = _CountingCapture();
          await tester.pumpBilling(
            products,
            bills,
            singleCameraScannerEnabled: true,
            extraOverrides: autoOverrides(const [], capture: capture),
          );
          expect(find.byKey(suggestBillingItemKey), findsOneWidget);

          await tester.tap(find.byKey(suggestBillingItemKey));
          await tester.pumpAndSettle();
          expect(capture.calls, 0);
        },
      );

      billingTestWidgets('with the second switch off the old scanner stays', (
        tester,
      ) async {
        await products.createProduct(pieceDraft(stock: 10));
        await bills.createDraftAuto();
        await tester.pumpBilling(
          products,
          bills,
          extraOverrides: [..._suggestionOverrides(const [])],
        );
        expect(find.byKey(suggestBillingItemKey), findsOneWidget);
        expect(find.byKey(emitObjectSteadyKey), findsNothing);
        expect(find.byKey(emitBillingScanKey), findsOneWidget);
      });
    });

    group('Camera-First Billing Surface', () {
      billingTestWidgets(
        'collapsed state renders camera, active bill, recent bills, Search, and Review & Pay',
        (tester) async {
          final p = await products.createProduct(pieceDraft(stock: 10));
          final b = await bills.createDraftAuto();
          await bills.addLineAuto(
            AddBillLine(
              billId: b.id,
              product: p,
              sellingOption: p.sellingOptions.first,
              baseQuantity: 1,
            ),
          );

          await tester.pumpBilling(products, bills);
          await tester.pumpAndSettle();

          expect(find.byKey(billingCameraLayerKey), findsOneWidget);
          expect(find.byKey(billingOverlayHeaderKey), findsOneWidget);
          expect(find.byKey(billingRecentBillsRailKey), findsOneWidget);
          expect(find.byKey(billingDrawerKey), findsOneWidget);
          expect(find.byKey(searchBillingProductKey), findsOneWidget);
          expect(find.byKey(completeBillButtonKey), findsOneWidget);
          expect(find.text('Review bill'), findsOneWidget);
        },
      );

      billingTestWidgets(
        'tapping Review bill expands drawer, pauses scanner, and exposes cart lines',
        (tester) async {
          final p = await products.createProduct(
            pieceDraft(name: 'Parle-G', stock: 10),
          );
          final b = await bills.createDraftAuto();
          await bills.addLineAuto(
            AddBillLine(
              billId: b.id,
              product: p,
              sellingOption: p.sellingOptions.first,
              baseQuantity: 1,
            ),
          );

          await tester.pumpBilling(products, bills);
          await tester.pumpAndSettle();

          // Tap Review bill header
          await tester.tap(find.byKey(billingDrawerHeaderKey));
          await tester.pumpAndSettle();

          // Drawer is expanded
          expect(find.text('Back to scanning'), findsOneWidget);
          expect(find.text('Parle-G'), findsOneWidget);
          expect(find.text('Scanner paused · Review mode'), findsOneWidget);

          // Tapping Back to scanning collapses and resumes scanner
          await tester.tap(find.byKey(billingDrawerHeaderKey));
          await tester.pumpAndSettle();

          expect(find.text('Review bill'), findsOneWidget);
          expect(find.text('Scanner ready'), findsOneWidget);
        },
      );

      billingTestWidgets(
        'selecting another draft while collapsed preserves the correct active target',
        (tester) async {
          await bills.createDraftAuto();
          await bills.createDraftAuto();

          await tester.pumpBilling(products, bills);
          await tester.pumpAndSettle();

          expect(find.textContaining('Bill #1'), findsWidgets);

          // Switch to Bill #2 chip
          await tester.tap(find.textContaining('Bill #2').first);
          await tester.pumpAndSettle();

          expect(find.textContaining('Bill #2'), findsWidgets);
        },
      );
    });
  });

  group('pay stock shortage warning', () {
    SessionState sessionWithPolicy(StockPolicy policy) => SessionReady(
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
        stockPolicy: policy,
        createdAt: DateTime.now(),
      ),
      allStores: const [],
    );

    billingTestWidgets(
      'allow policy skips local warning and opens checkout directly',
      (tester) async {
        final soap = await products.createProduct(pieceDraft(stock: 0));
        final draft = await bills.createDraftAuto();
        await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: soap,
            sellingOption: soap.sellingOptions.single,
            baseQuantity: 2,
          ),
        );
        await tester.pumpBilling(
          products,
          bills,
          sessionState: sessionWithPolicy(StockPolicy.allow),
        );

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsNothing);
        expect(find.byKey(checkoutSheetKey), findsOneWidget);
      },
    );

    billingTestWidgets('warn policy with no shortage opens checkout directly', (
      tester,
    ) async {
      final soap = await products.createProduct(pieceDraft(stock: 5));
      final draft = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 2,
        ),
      );
      await tester.pumpBilling(
        products,
        bills,
        sessionState: sessionWithPolicy(StockPolicy.warn),
      );

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(payShortageSheetKey), findsNothing);
      expect(find.byKey(checkoutSheetKey), findsOneWidget);
    });

    billingTestWidgets(
      'warn policy shows every short item and Sell and take payment opens checkout',
      (tester) async {
        final sanitizer = await products.createProduct(
          pieceDraft(name: 'Apollo Hand Sanitizer', barcode: 'san-1', stock: 0),
        );
        final sugar = await products.createProduct(
          const ProductDraft(
            barcode: 'sugar-1',
            name: 'Sugar',
            costPricePaise: 3000,
            defaultSellingPricePaise: 4500,
            baseUnit: BaseUnit.gram,
            openingStockBaseQuantity: 0,
            sellingOptions: [
              SellingOptionDraft(
                label: 'Loose',
                baseUnitsPerInputUnit: 1000,
                pricePaise: 4500,
                pricedBaseQuantity: 1000,
                kind: SellingOptionKind.measured,
              ),
            ],
          ),
        );
        await (database.update(database.products)
              ..where((t) => t.id.equals(sugar.id)))
            .write(const ProductsCompanion(stockBaseQuantity: Value(-500)));
        final draft = await bills.createDraftAuto();
        await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: sanitizer,
            sellingOption: sanitizer.sellingOptions.single,
            baseQuantity: 4,
          ),
        );
        await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: sugar,
            sellingOption: sugar.sellingOptions.single,
            baseQuantity: 1000,
          ),
        );
        await tester.pumpBilling(
          products,
          bills,
          sessionState: sessionWithPolicy(StockPolicy.warn),
        );

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsOneWidget);
        expect(find.byKey(checkoutSheetKey), findsNothing);
        expect(
          find.text(
            'Apollo Hand Sanitizer: selling 4 items, count says 0 items',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Sugar: selling 1 kg, count says -500 g'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Selling takes the count below zero. '
            'You can correct it later in Inventory → Below zero.',
          ),
          findsOneWidget,
        );
        expect(find.text('Sell and take payment'), findsOneWidget);
        expect(find.text('Change quantity'), findsOneWidget);

        await tester.tap(find.byKey(payShortageContinueKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsNothing);
        expect(find.byKey(checkoutSheetKey), findsOneWidget);
      },
    );

    billingTestWidgets(
      'Change quantity closes the sheet, opens the bill, and marks every short line',
      (tester) async {
        final sanitizer = await products.createProduct(
          pieceDraft(name: 'Apollo Hand Sanitizer', barcode: 'san-1', stock: 1),
        );
        final sugar = await products.createProduct(
          const ProductDraft(
            barcode: 'sugar-1',
            name: 'Sugar',
            costPricePaise: 3000,
            defaultSellingPricePaise: 4500,
            baseUnit: BaseUnit.gram,
            openingStockBaseQuantity: 500,
            sellingOptions: [
              SellingOptionDraft(
                label: 'Loose',
                baseUnitsPerInputUnit: 1000,
                pricePaise: 4500,
                pricedBaseQuantity: 1000,
                kind: SellingOptionKind.measured,
              ),
            ],
          ),
        );
        final okSoap = await products.createProduct(
          pieceDraft(name: 'Lux Soap', barcode: 'lux-1', stock: 10),
        );
        final draft = await bills.createDraftAuto();
        final withSan = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: sanitizer,
            sellingOption: sanitizer.sellingOptions.single,
            baseQuantity: 4,
          ),
        );
        final withSugar = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: sugar,
            sellingOption: sugar.sellingOptions.single,
            baseQuantity: 1000,
          ),
        );
        final full = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: okSoap,
            sellingOption: okSoap.sellingOptions.single,
            baseQuantity: 2,
          ),
        );
        final sanLineId = withSan.lines.single.id;
        final sugarLineId = withSugar.lines
            .firstWhere((l) => l.productId == sugar.id)
            .id;
        final okLineId = full.lines
            .firstWhere((l) => l.productId == okSoap.id)
            .id;

        await tester.pumpBilling(
          products,
          bills,
          sessionState: sessionWithPolicy(StockPolicy.warn),
        );

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsOneWidget);
        await tester.tap(find.byKey(payShortageFixKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsNothing);
        expect(find.byKey(checkoutSheetKey), findsNothing);
        expect(
          find.byKey(ValueKey('shortage-line-$sanLineId')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('shortage-line-$sugarLineId')),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('shortage-line-$okLineId')), findsNothing);
      },
    );

    billingTestWidgets(
      'block policy warns locally when short and Check stock and pay lets server 409 handle it',
      (tester) async {
        final soap = await products.createProduct(pieceDraft(stock: 0));
        final draft = await bills.createDraftAuto();
        final withSoap = await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: soap,
            sellingOption: soap.sellingOptions.single,
            baseQuantity: 1,
          ),
        );
        final blockBills = DriftBillingRepository(
          database,
          stockPolicy: StockPolicy.block,
        );
        await tester.pumpBilling(
          products,
          blockBills,
          sessionState: sessionWithPolicy(StockPolicy.block),
        );

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsOneWidget);
        expect(find.text('Check stock and pay'), findsOneWidget);
        expect(find.text('Sell and take payment'), findsNothing);
        await tester.tap(find.byKey(payShortageContinueKey));
        await tester.pumpAndSettle();

        expect(find.byKey(checkoutSheetKey), findsOneWidget);
        await tester.tap(find.byKey(payByCashKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        expect(find.byKey(checkoutSheetKey), findsNothing);
        expect(
          find.byKey(ValueKey('shortage-line-${withSoap.lines.single.id}')),
          findsOneWidget,
        );
      },
    );

    billingTestWidgets(
      'catalog read failure falls through to checkout instead of blocking Pay',
      (tester) async {
        final soap = await products.createProduct(pieceDraft(stock: 5));
        final draft = await bills.createDraftAuto();
        await bills.addLineAuto(
          AddBillLine(
            billId: draft.id,
            product: soap,
            sellingOption: soap.sellingOptions.single,
            baseQuantity: 1,
          ),
        );
        await tester.pumpBilling(
          products,
          bills,
          catalogReader: _GetByIdFails(products),
          sessionState: sessionWithPolicy(StockPolicy.warn),
        );

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(payShortageSheetKey), findsNothing);
        expect(find.byKey(checkoutSheetKey), findsOneWidget);
      },
    );

    billingTestWidgets('double-tapping Pay opens only one shortage sheet', (
      tester,
    ) async {
      final soap = await products.createProduct(pieceDraft(stock: 0));
      final draft = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
      );
      final gatedCatalog = _GatedCatalogReader(
        DriftBillingCatalogReader(database),
      );
      await tester.pumpBilling(
        products,
        bills,
        catalogReader: gatedCatalog,
        sessionState: sessionWithPolicy(StockPolicy.warn),
      );
      gatedCatalog.arm();

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pump();

      expect(gatedCatalog.getByIdCalls, 1);

      gatedCatalog.gate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(payShortageSheetKey), findsOneWidget);

      await tester.tap(find.byKey(payShortageFixKey));
      await tester.pumpAndSettle();

      expect(find.byKey(payShortageSheetKey), findsNothing);

      // Guard resets after Pay finishes, so a subsequent Pay tap works.
      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(payShortageSheetKey), findsOneWidget);
    });

    billingTestWidgets('double-tapping Pay opens only one checkout sheet', (
      tester,
    ) async {
      final soap = await products.createProduct(pieceDraft(stock: 5));
      final draft = await bills.createDraftAuto();
      await bills.addLineAuto(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
      );
      final gatedProfiles = _GatedPaymentProfileRepository();
      await tester.pumpBilling(
        products,
        bills,
        paymentProfileRepository: gatedProfiles,
        sessionState: sessionWithPolicy(StockPolicy.allow),
      );

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pump();

      expect(gatedProfiles.calls, 1);

      gatedProfiles.gate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(checkoutSheetKey), findsOneWidget);

      Navigator.of(tester.element(find.byKey(checkoutSheetKey))).pop();
      await tester.pumpAndSettle();

      expect(find.byKey(checkoutSheetKey), findsNothing);
    });
  });
}

final class _TrackingBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  _TrackingBillingRepository(this._inner);

  final BillingRepository _inner;
  final List<String> addLineKeys = [];
  final List<String> updateLineKeys = [];
  final List<String?> updateLineOptionIds = [];
  final List<String> removeLineKeys = [];
  AppException? updateLineError;
  AppException? addLineError;
  Future<Bill>? Function(
    String lineId,
    int baseQuantity,
    String? idempotencyKey,
  )?
  onUpdateLine;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) =>
      _inner.listDrafts(limit: limit, cursor: cursor);

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) => _inner.listBills(query: query);

  @override
  Future<Bill?> getById(String billId) => _inner.getById(billId);

  @override
  Future<Bill> createDraft({required String idempotencyKey}) =>
      _inner.createDraft(idempotencyKey: idempotencyKey);

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) {
    addLineKeys.add(idempotencyKey);
    if (addLineError case final error?) throw error;
    return _inner.addLine(
      input,
      billVersion: billVersion,
      idempotencyKey: idempotencyKey,
    );
  }

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) => _inner.cancelDraft(
    billId: billId,
    billVersion: billVersion,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) => _inner.renameDraft(
    billId: billId,
    billVersion: billVersion,
    displayName: displayName,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) => _inner.checkout(
    billId: billId,
    billVersion: billVersion,
    request: request,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) {
    updateLineKeys.add(idempotencyKey);
    updateLineOptionIds.add(sellingOptionId);
    if (updateLineError case final error?) throw error;
    if (onUpdateLine != null) {
      final res = onUpdateLine!(lineId, baseQuantity, idempotencyKey);
      if (res != null) return res;
    }
    return _inner.updateLineQuantity(
      billId: billId,
      billVersion: billVersion,
      lineId: lineId,
      baseQuantity: baseQuantity,
      sellingOptionId: sellingOptionId,
      idempotencyKey: idempotencyKey,
    );
  }

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) {
    removeLineKeys.add(idempotencyKey);
    return _inner.removeLine(
      billId: billId,
      billVersion: billVersion,
      lineId: lineId,
      idempotencyKey: idempotencyKey,
    );
  }
}

/// Stands in for `BarcodeScannerView` at the builder seam. The real widget owns
/// a [ScanIntakeCoordinator], so emitting several frames in one callback goes
/// through the same one-active/one-pending admission before reaching Billing.
Widget _rapidScanBuilder({
  required bool analysisEnabled,
  required AsyncBarcodeHandler onDetected,
  required List<String> barcodes,
}) {
  final intake = ScanIntakeCoordinator(
    onAccepted: onDetected,
    isEnabled: () => analysisEnabled,
  );
  if (!analysisEnabled) return const SizedBox.shrink();
  return Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.only(top: 160),
      child: FilledButton(
        key: emitRapidScansKey,
        onPressed: () {
          for (final barcode in barcodes) {
            intake.submit(barcode);
          }
        },
        child: const Text('Emit rapid scans'),
      ),
    ),
  );
}

void billingTestWidgets(String description, WidgetTesterCallback callback) {
  testWidgets(description, (tester) async {
    try {
      await callback(tester);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
    }
  });
}

extension on WidgetTester {
  Future<void> pumpBilling(
    ProductRepository products,
    BillingRepository bills, {
    String scanValue = 'unused',
    SessionState? sessionState,
    List<Override> extraOverrides = const [],
    BillingCatalogReader? catalogReader,
    PaymentProfileRepository? paymentProfileRepository,
    BillingScannerBuilder? scannerBuilder,
    bool? singleCameraScannerEnabled = false,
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
          if (singleCameraScannerEnabled != null)
            autoSuggestEnabledProvider.overrideWithValue(
              singleCameraScannerEnabled,
            ),
          productRepositoryProvider.overrideWithValue(products),
          billingCatalogReaderProvider.overrideWithValue(
            catalogReader ?? DriftBillingCatalogReader(_billingTestDatabase!),
          ),
          billingRepositoryProvider.overrideWithValue(bills),
          customerRepositoryProvider.overrideWithValue(
            _FakeCustomerRepository(),
          ),
          paymentProfileRepositoryProvider.overrideWithValue(
            paymentProfileRepository ?? _FakePaymentProfileRepository(),
          ),
          sessionControllerProvider.overrideWith(
            () => _TestBillingSessionController(effectiveSession),
          ),
          cameraDisclosurePreferencesProvider.overrideWithValue(
            _AcknowledgedCameraDisclosurePreferences(),
          ),
          billingScannerBuilderProvider.overrideWithValue(
            scannerBuilder ??
                (controller, analysisEnabled, onDetected) => analysisEnabled
                    ? Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 160),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton(
                                key: emitBillingScanKey,
                                onPressed: () => onDetected(scanValue),
                                child: const Text('Emit scan'),
                              ),
                              FilledButton(
                                key: emitBillingScanTwiceKey,
                                onPressed: () {
                                  onDetected(scanValue);
                                  onDetected(scanValue);
                                },
                                child: const Text('Emit twice'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
          ),
          ...extraOverrides,
        ],
        child: const MaterialApp(home: Scaffold(body: BillingPage())),
      ),
    );
    await pumpAndSettle();
  }

  Future<void> openCart() async {
    final drawerHeader = find.byKey(billingDrawerHeaderKey);
    if (drawerHeader.evaluate().isNotEmpty &&
        find.text('Review bill').evaluate().isNotEmpty) {
      await tap(drawerHeader);
      await pumpAndSettle();
    }
  }

  Future<void> collapseCart() async {
    final drawerHeader = find.byKey(billingDrawerHeaderKey);
    if (drawerHeader.evaluate().isNotEmpty &&
        find.text('Back to scanning').evaluate().isNotEmpty) {
      await tap(drawerHeader);
      await pumpAndSettle();
    }
  }
}

class _TestBillingSessionController extends SessionController {
  _TestBillingSessionController(this._state);

  final SessionState _state;

  @override
  SessionState build() => _state;
}

const emitBillingScanKey = ValueKey('emit-billing-scan');
const emitObjectSteadyKey = ValueKey('emit-object-steady');
const emitBillingScanTwiceKey = ValueKey('emit-billing-scan-twice');
const emitRapidScansKey = ValueKey('emit-rapid-scans');

class _FakePaymentProfileRepository implements PaymentProfileRepository {
  @override
  Future<StorePaymentProfile> getProfile() async => const StorePaymentProfile(
    version: 1,
    upiVpa: 'test@upi',
    upiPayeeName: 'Test Store',
  );

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async => StorePaymentProfile(
    version: expectedVersion + 1,
    upiVpa: upiVpa,
    upiPayeeName: upiPayeeName,
  );
}

class _FakeCustomerRepository implements CustomerRepository {
  @override
  Future<Customer?> lookupByPhone(String e164Phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FixedConnectivity implements ConnectivityMonitor {
  const _FixedConnectivity({required this.online});

  final bool online;

  @override
  Stream<bool> get onlineHints => Stream<bool>.value(online);

  @override
  Future<bool> get currentHint async => online;
}

final class _FailingCreateBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      const BillPage(items: []);

  @override
  Future<Bill> createDraft({required String idempotencyKey}) =>
      throw StateError('database unavailable');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProductDraft pieceDraft({
  String name = 'Soap',
  String? barcode = 'soap-code',
  int stock = 0,
}) {
  return ProductDraft(
    barcode: barcode,
    name: name,
    costPricePaise: 800,
    defaultSellingPricePaise: 1000,
    baseUnit: BaseUnit.piece,
    openingStockBaseQuantity: stock,
    sellingOptions: const [
      SellingOptionDraft(
        label: 'piece',
        baseUnitsPerInputUnit: 1,
        pricePaise: 1000,
        pricedBaseQuantity: 1,
        kind: SellingOptionKind.fixed,
      ),
    ],
  );
}

ProductDraft riceDraft({int stock = 0}) {
  return ProductDraft(
    barcode: 'rice-code',
    name: 'Rice',
    costPricePaise: 4000,
    defaultSellingPricePaise: 5300,
    baseUnit: BaseUnit.gram,
    openingStockBaseQuantity: stock,
    sellingOptions: const [
      SellingOptionDraft(
        label: 'kg',
        baseUnitsPerInputUnit: 1000,
        pricePaise: 5300,
        pricedBaseQuantity: 1000,
        kind: SellingOptionKind.measured,
      ),
    ],
  );
}

class _CountingCapture implements StillCapture {
  int calls = 0;

  @override
  Future<Uint8List?> capture() async {
    calls++;
    return Uint8List.fromList([1, 2, 3]);
  }
}

class _FakeCapture implements StillCapture {
  @override
  Future<Uint8List?> capture() async => Uint8List.fromList([1, 2, 3]);
}

class _PassthroughCropper extends ObjectCropper {
  _PassthroughCropper() : super(findBox: _noBox);

  static Future<Rect?> _noBox(String _) async => null;

  @override
  Future<Uint8List> crop(Uint8List jpeg) async => jpeg;
}

class _FakeMatches implements ProductMatchRepository {
  _FakeMatches(this.suggestions, {this.error});

  final List<ProductSuggestion> suggestions;
  final Object? error;
  int calls = 0;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    calls++;
    if (error != null) throw error!;
    return suggestions;
  }
}

class _FakeWarmEmbedder implements ImageEmbedder {
  _FakeWarmEmbedder({this.pending = false, this.throws = false});
  final bool pending;
  final bool throws;
  int warmUps = 0;

  @override
  String get modelId => 'fake';

  @override
  Future<void> warmUp() {
    warmUps++;
    if (throws) return Future.error(StateError('warm-up boom'));
    if (pending) return Completer<void>().future;
    return Future.value();
  }

  @override
  Future<Float32List> embed(Uint8List jpeg) async =>
      throw const ModelUnavailableException('fake');
}

List<Override> _suggestionOverrides(
  List<ProductSuggestion> suggestions, {
  Object? error,
  StillCapture? capture,
  ProductMatchRepository? matches,
}) => [
  suggestionsEnabledProvider.overrideWithValue(true),
  stillCaptureProvider.overrideWithValue(capture ?? _FakeCapture()),
  objectCropperProvider.overrideWithValue(_PassthroughCropper()),
  productMatchRepositoryProvider.overrideWithValue(
    matches ?? _FakeMatches(suggestions, error: error),
  ),
];

/// Delegates to a real repository but fails `getById`, like a dropped network.
class _GetByIdFails implements ProductRepository, BillingCatalogReader {
  _GetByIdFails(this._inner);

  final ProductRepository _inner;

  @override
  Future<Product?> getById(String id) async =>
      throw const NetworkUnavailableException();

  @override
  Future<List<Product>> search(String query) =>
      _inner.listProducts(query: query);

  @override
  Stream<List<Product>> watchProducts({String query = ''}) =>
      _inner.watchProducts(query: query);

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) => _inner.listProducts(
    query: query,
    limit: limit,
    offset: offset,
    status: status,
  );

  @override
  Future<Product?> findByBarcode(String barcode) =>
      _inner.findByBarcode(barcode);

  @override
  Future<Product> createProduct(ProductDraft draft, {String? idempotencyKey}) =>
      _inner.createProduct(draft, idempotencyKey: idempotencyKey);

  @override
  Future<Product> updateProduct(Product product, {String? idempotencyKey}) =>
      _inner.updateProduct(product, idempotencyKey: idempotencyKey);

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) => _inner.adjustStock(adjustment, idempotencyKey: idempotencyKey);

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) => _inner.receiveStock(
    productId: productId,
    receipt: receipt,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<List<StockTransaction>> listStockTransactions(String productId) =>
      _inner.listStockTransactions(productId);

  @override
  Future<BarcodeResolution> resolveBarcode(String code) =>
      _inner.resolveBarcode(code);

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) => _inner.deactivateProduct(product, idempotencyKey: idempotencyKey);

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) => _inner.restoreProduct(product, idempotencyKey: idempotencyKey);

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) => _inner.changeBarcode(
    product,
    sellingOptionId: sellingOptionId,
    code: code,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) => _inner.permanentlyDeleteUnusedProduct(
    product,
    idempotencyKey: idempotencyKey,
  );
}

class _GatedCatalogReader implements BillingCatalogReader {
  _GatedCatalogReader(this._inner);

  final BillingCatalogReader _inner;
  final Completer<void> gate = Completer<void>();
  bool _armed = false;
  int getByIdCalls = 0;

  void arm() {
    _armed = true;
    getByIdCalls = 0;
  }

  @override
  Future<Product?> getById(String id) async {
    if (_armed) {
      getByIdCalls++;
      if (!gate.isCompleted) {
        await gate.future;
      }
    }
    return _inner.getById(id);
  }

  @override
  Future<BarcodeResolution> resolveBarcode(String code) =>
      _inner.resolveBarcode(code);

  @override
  Future<List<Product>> search(String query) => _inner.search(query);
}

class _GatedPaymentProfileRepository implements PaymentProfileRepository {
  final Completer<void> gate = Completer<void>();
  int calls = 0;

  @override
  Future<StorePaymentProfile> getProfile() async {
    calls++;
    if (!gate.isCompleted) {
      await gate.future;
    }
    return const StorePaymentProfile(
      version: 1,
      upiVpa: 'shop@upi',
      upiPayeeName: 'Test Shop',
    );
  }

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async => StorePaymentProfile(
    version: expectedVersion + 1,
    upiVpa: upiVpa,
    upiPayeeName: upiPayeeName,
  );
}

class _GatedMatches implements ProductMatchRepository {
  _GatedMatches({this.fails = false});

  final bool fails;
  final Completer<void> gate = Completer<void>();
  int calls = 0;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    calls++;
    await gate.future;
    if (fails) throw Exception('503');
    return const [];
  }
}

class _FakeCamera extends CameraController {
  _FakeCamera()
    : super(
        const CameraDescription(
          name: 'fake',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 90,
        ),
        ResolutionPreset.low,
      );

  int pictures = 0;
  bool disposed = false;

  @override
  Future<XFile> takePicture() async {
    pictures++;
    return XFile.fromData(Uint8List.fromList([1, 2, 3]));
  }

  @override
  // ignore: must_call_super
  Future<void> dispose() async {
    disposed = true;
  }
}
