import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/application/billing_workspace_controller.dart';
import 'package:maneeo/features/billing/application/checkout_state.dart'
    show BillStockShortage;
import 'package:maneeo/features/billing/application/billing_workspace_state.dart';
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/bill_shortage.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/scanner/application/camera_failure.dart';

void main() {
  late _FakeBillingRepository fakeBillingRepo;
  late _FakeProductRepository fakeProductRepo;
  late BillingWorkspaceController controller;

  late ProviderContainer container;

  setUp(() {
    fakeBillingRepo = _FakeBillingRepository();
    fakeProductRepo = _FakeProductRepository();
    container = ProviderContainer(
      overrides: [
        billingWorkspaceControllerProvider.overrideWith(
          () => BillingWorkspaceController(
            billingRepository: fakeBillingRepo,
            catalogReader: fakeProductRepo,
          ),
        ),
      ],
    );
    controller = container.read(billingWorkspaceControllerProvider.notifier);
  });

  tearDown(() async {
    container.dispose();
    await fakeBillingRepo.close();
  });

  test('loadInitial selects active draft or creates first draft', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    final b2 = _createBill(id: 'bill-2', number: 2);
    fakeBillingRepo.drafts = [b2, b1];

    await controller.loadInitial();

    expect(controller.state.drafts, [b2, b1]);
    expect(controller.state.activeBillId, 'bill-2');
    expect(controller.state.scannerStatus, ScannerStatus.ready);
  });

  test(
    'refresh preserves the active bill when present and falls back safely',
    () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      final b2 = _createBill(id: 'bill-2', number: 2);
      fakeBillingRepo.drafts = [b1, b2];
      await controller.loadInitial();
      await controller.activateBill(b2.id);

      fakeBillingRepo.drafts = [b2, b1];
      await controller.refresh();
      expect(controller.state.activeBillId, b2.id);

      fakeBillingRepo.drafts = [b1];
      await controller.refresh();
      expect(controller.state.activeBillId, b1.id);

      fakeBillingRepo.drafts = [];
      await controller.refresh();
      expect(controller.state.activeBillId, isNull);
    },
  );

  test('a persisted draft acknowledgement replaces the stale pending workspace copy', () async {
    final pending = _createBill(
      id: 'bill-1',
      number: 1,
    ).copyWith(syncState: DraftSyncState.pending);
    fakeBillingRepo.drafts = [pending];
    await controller.loadInitial();

    expect(controller.state.activeBill?.syncState, DraftSyncState.pending);

    fakeBillingRepo.emitDrafts([
      pending.copyWith(syncState: DraftSyncState.synced),
    ]);
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.activeBill?.syncState, DraftSyncState.synced);
  });

  test(
    'store switch discards a delayed load from the previous store',
    () async {
      container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');

      final oldStoreLoad = Completer<BillPage>();
      fakeBillingRepo.customList = (_, _) => oldStoreLoad.future;
      final pendingLoad = controller.loadInitial();
      await Future<void>.delayed(Duration.zero);

      container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
      fakeBillingRepo.customList = null;
      final storeBBill = _createBill(id: 'store-b-bill', number: 2);
      fakeBillingRepo.drafts = [storeBBill];
      final storeBController = container.read(
        billingWorkspaceControllerProvider.notifier,
      );
      await storeBController.loadInitial();

      oldStoreLoad.complete(
        BillPage(items: [_createBill(id: 'store-a-bill', number: 1)]),
      );
      await pendingLoad;

      final currentState = container.read(billingWorkspaceControllerProvider);
      expect(currentState.storeId, 'store-b');
      expect(currentState.drafts, [storeBBill]);
    },
  );

  test('store switch discards a delayed draft creation result', () async {
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');
    fakeBillingRepo.drafts = [
      _createBill(
        id: 'store-a-full',
        number: 1,
        lines: [_createLine(billId: 'store-a-full')],
      ),
    ];
    await controller.loadInitial();

    final oldStoreCreate = Completer<Bill>();
    fakeBillingRepo.customCreate = (_) => oldStoreCreate.future;
    final pendingCreate = controller.createOrReuseEmptyDraft();
    await Future<void>.delayed(Duration.zero);

    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
    fakeBillingRepo.customList = null;
    final storeBBill = _createBill(id: 'store-b-bill', number: 2);
    fakeBillingRepo.drafts = [storeBBill];
    final storeBController = container.read(
      billingWorkspaceControllerProvider.notifier,
    );
    await storeBController.loadInitial();

    final createdForStoreA = _createBill(id: 'store-a-created', number: 3);
    oldStoreCreate.complete(createdForStoreA);
    expect(await pendingCreate, createdForStoreA);

    final currentState = container.read(billingWorkspaceControllerProvider);
    expect(currentState.storeId, 'store-b');
    expect(currentState.drafts, [storeBBill]);
    expect(currentState.activeBillId, storeBBill.id);
  });

  test(
    'switching bill before lookup completes discards the detection session',
    () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      final b2 = _createBill(id: 'bill-2', number: 2);
      fakeBillingRepo.drafts = [b1, b2];
      await controller.loadInitial();
      expect(controller.state.activeBillId, 'bill-1');

      final lookupCompleter = Completer<Product?>();
      fakeProductRepo.customLookup = (barcode) => lookupCompleter.future;

      final resolutionFuture = controller.acceptDetection('8901234567890');
      expect(controller.state.scannerStatus, ScannerStatus.lookingUp);

      // Switch to bill-2 while lookup is pending
      await controller.activateBill('bill-2');
      expect(controller.state.activeBillId, 'bill-2');

      // Complete product lookup
      final soap = _createPieceProduct(
        id: 'p-1',
        barcode: '8901234567890',
        name: 'Soap',
      );
      lookupCompleter.complete(soap);

      final resolution = await resolutionFuture;
      expect(resolution, isA<ScanResolutionDiscarded>());
      expect(fakeBillingRepo.addCalls, isEmpty);
      expect(controller.state.activeBillId, 'bill-2');
    },
  );

  test('if submission began, addLine completes against captured bill and updates only that bill', () async {
    final b1 = _createBill(id: 'bill-1', number: 1, version: 1);
    final b2 = _createBill(id: 'bill-2', number: 2, version: 1);
    fakeBillingRepo.drafts = [b1, b2];
    await controller.loadInitial();
    expect(controller.state.activeBillId, 'bill-1');

    final soap = _createPieceProduct(
      id: 'p-1',
      barcode: '8901234567890',
      name: 'Soap',
    );
    fakeProductRepo.products['8901234567890'] = soap;

    final addCompleter = Completer<Bill>();
    fakeBillingRepo.customAdd = (input, v, k) => addCompleter.future;

    final resolutionFuture = controller.acceptDetection('8901234567890');

    // Verify submission began against bill-1
    await Future<void>.delayed(Duration.zero);
    expect(fakeBillingRepo.addCalls, hasLength(1));
    expect(fakeBillingRepo.addCalls.single.billId, 'bill-1');

    // User switches to bill-2 while addLine is in flight
    await controller.activateBill('bill-2');
    expect(controller.state.activeBillId, 'bill-2');

    // addLine completes
    final updatedB1 = _createBill(
      id: 'bill-1',
      number: 1,
      version: 2,
      lines: [
        BillLine(
          id: 'line-1',
          billId: 'bill-1',
          productId: soap.id,
          productName: soap.name,
          sellingOptionId: soap.sellingOptions.single.id,
          sellingOptionLabel: 'piece',
          baseUnitsPerInputUnit: 1,
          baseQuantity: 1,
          unitPricePaise: 1000,
          pricedBaseQuantity: 1,
          lineTotalPaise: 1000,
          createdAt: DateTime.now().toUtc(),
          sellingOptionKind: SellingOptionKind.fixed,
          productBaseUnit: BaseUnit.piece,
        ),
      ],
    );
    addCompleter.complete(updatedB1);

    final resolution = await resolutionFuture;
    expect(resolution, isA<ScanResolutionDiscarded>());
    // Bill-1 was updated in drafts list, but activeBill remains bill-2!
    final bill1InState = controller.state.drafts.firstWhere(
      (b) => b.id == 'bill-1',
    );
    expect(bill1InState.lines, hasLength(1));
    expect(controller.state.activeBillId, 'bill-2');
  });

  test('detection accepted for Bill A, review opens before lookup returns: no mutation occurs', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();
    expect(controller.state.activeBillId, 'bill-1');

    final lookupCompleter = Completer<Product?>();
    fakeProductRepo.customLookup = (barcode) => lookupCompleter.future;

    final resolutionFuture = controller.acceptDetection('8901234567890');
    expect(controller.state.scannerStatus, ScannerStatus.lookingUp);

    // Review opens while lookup is in flight
    controller.beginBillReview();
    expect(controller.state.drawerState, BillingDrawerState.expanded);

    // Lookup resolves
    final soap = _createPieceProduct(
      id: 'p-1',
      barcode: '8901234567890',
      name: 'Soap',
    );
    lookupCompleter.complete(soap);

    final resolution = await resolutionFuture;
    expect(resolution, isA<ScanResolutionDiscarded>());
    expect(fakeBillingRepo.addCalls, isEmpty);
  });

  test('rapid A -> B -> A selection: only the final loaded identity resumes scanning', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    final b2 = _createBill(id: 'bill-2', number: 2);
    fakeBillingRepo.drafts = [b1, b2];
    await controller.loadInitial();
    expect(controller.state.activeBillId, 'bill-1');

    // Rapid selection: switch to bill-2, then immediately back to bill-1
    await controller.activateBill('bill-2');
    await controller.activateBill('bill-1');

    expect(controller.state.activeBillId, 'bill-1');
    expect(controller.state.isScannerPaused, isFalse);
    expect(controller.state.scannerStatus, ScannerStatus.ready);

    // Scanning barcode now adds to bill-1
    final soap = _createPieceProduct(
      id: 'p-1',
      barcode: '8901234567890',
      name: 'Soap',
    );
    fakeProductRepo.products['8901234567890'] = soap;
    final res = await controller.acceptDetection('8901234567890');
    expect(res, isA<ScanResolutionSuccess>());
    expect(fakeBillingRepo.addCalls.single.billId, 'bill-1');
  });

  test('foreground during bill switch: no scanner-ready state until the switch settles', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    final b2 = _createBill(id: 'bill-2', number: 2);
    fakeBillingRepo.drafts = [b1, b2];
    await controller.loadInitial();

    // App is in background
    controller.pauseScanner(ScannerPauseReason.backgrounded);
    expect(controller.state.isScannerPaused, isTrue);

    // Begin bill switch
    controller.pauseScanner(ScannerPauseReason.billSwitching);
    controller.state = controller.state.copyWith(
      activeBillId: () => 'bill-2',
      scannerStatus: ScannerStatus.switchingBill,
    );

    // App resumes to foreground while billSwitching is active
    controller.resumeScanner(ScannerPauseReason.backgrounded);
    expect(controller.state.isScannerPaused, isTrue);
    expect(controller.state.scannerStatus, ScannerStatus.paused);

    // Bill switch settles
    controller.resumeScanner(ScannerPauseReason.billSwitching);
    expect(controller.state.isScannerPaused, isFalse);
    expect(controller.state.scannerStatus, ScannerStatus.ready);
    expect(controller.state.activeBillId, 'bill-2');
  });

  test('background during expansion, then collapse before resume: backgrounded keeps scanner paused', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    // Expand drawer
    controller.beginBillReview();
    expect(
      controller.state.scannerPauseReasons,
      contains(ScannerPauseReason.billExpanded),
    );

    // Background app
    controller.pauseScanner(ScannerPauseReason.backgrounded);
    expect(
      controller.state.scannerPauseReasons,
      contains(ScannerPauseReason.backgrounded),
    );

    // Collapse completes while still backgrounded
    controller.finishBillReviewCollapse();
    expect(
      controller.state.scannerPauseReasons.contains(
        ScannerPauseReason.billExpanded,
      ),
      isFalse,
    );
    expect(controller.state.isScannerPaused, isTrue);
    expect(controller.state.scannerStatus, ScannerStatus.paused);

    // Foreground app
    controller.resumeScanner(ScannerPauseReason.backgrounded);
    expect(controller.state.isScannerPaused, isFalse);
    expect(controller.state.scannerStatus, ScannerStatus.ready);
  });

  test('scanner pauses during sheet and discards detections', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    controller.pauseScanner(ScannerPauseReason.sheetOpen);
    expect(controller.state.isScannerPaused, isTrue);

    final res = await controller.acceptDetection('8901234567890');
    expect(res, isA<ScanResolutionDiscarded>());

    controller.resumeScanner(ScannerPauseReason.sheetOpen);
    expect(controller.state.isScannerPaused, isFalse);
    expect(controller.state.scannerStatus, ScannerStatus.ready);
  });

  test('beginBillReview expands once and invalidates the current scan', () {
    controller.beginBillReview();
    final once = container.read(billingWorkspaceControllerProvider);
    controller.beginBillReview();
    final twice = container.read(billingWorkspaceControllerProvider);

    expect(once.drawerState, BillingDrawerState.expanded);
    expect(once.scannerPauseReasons, contains(ScannerPauseReason.billExpanded));
    expect(once.currentSession, isNull);
    expect(twice.generation, once.generation);
  });

  test('collapse removes only billExpanded and waits for other reasons', () {
    controller.pauseScanner(ScannerPauseReason.sheetOpen);
    controller.beginBillReview();
    controller.finishBillReviewCollapse();

    final state = container.read(billingWorkspaceControllerProvider);
    expect(state.drawerState, BillingDrawerState.collapsed);
    expect(state.scannerPauseReasons, {ScannerPauseReason.sheetOpen});
    expect(state.isScannerPaused, isTrue);
  });

  test('finishBillReviewCollapse while collapsed is a no-op', () {
    final initial = container.read(billingWorkspaceControllerProvider);
    controller.finishBillReviewCollapse();
    final after = container.read(billingWorkspaceControllerProvider);
    expect(after.drawerState, BillingDrawerState.collapsed);
    expect(after.generation, initial.generation);
    expect(after.scannerPauseReasons, initial.scannerPauseReasons);
  });

  test('createOrReuseEmptyDraft reuses existing empty draft instead of creating new', () async {
    final emptyDraft = _createBill(id: 'bill-empty', number: 1, lines: []);
    final fullDraft = _createBill(
      id: 'bill-full',
      number: 2,
      lines: [
        BillLine(
          id: 'l-1',
          billId: 'bill-full',
          productId: 'p-1',
          productName: 'Soap',
          sellingOptionId: 'opt-1',
          sellingOptionLabel: 'piece',
          baseUnitsPerInputUnit: 1,
          baseQuantity: 1,
          unitPricePaise: 1000,
          pricedBaseQuantity: 1,
          lineTotalPaise: 1000,
          createdAt: DateTime.now().toUtc(),
          sellingOptionKind: SellingOptionKind.fixed,
          productBaseUnit: BaseUnit.piece,
        ),
      ],
    );
    fakeBillingRepo.drafts = [fullDraft, emptyDraft];
    await controller.loadInitial();

    expect(controller.state.activeBillId, 'bill-full');

    final reused = await controller.createOrReuseEmptyDraft();
    expect(reused.id, 'bill-empty');
    expect(controller.state.activeBillId, 'bill-empty');
    expect(fakeBillingRepo.createCalls, 0); // No new bill created!
  });

  test('cancelling active bill activates the next remaining draft or creates new if empty', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    final b2 = _createBill(id: 'bill-2', number: 2);
    fakeBillingRepo.drafts = [b1, b2];
    await controller.loadInitial();

    expect(controller.state.activeBillId, 'bill-1');

    await controller.cancelActiveBill();
    expect(controller.state.drafts.map((b) => b.id), ['bill-2']);
    expect(controller.state.activeBillId, 'bill-2');

    // Cancel last remaining draft
    await controller.cancelActiveBill();
    expect(controller.state.drafts, isNotEmpty); // Created fallback empty draft
    expect(fakeBillingRepo.createCalls, 1);
  });

  test('scanning stale or inactive option barcode makes zero addLine calls and returns rejection', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    final product = Product(
      id: 'p-rice',
      name: 'Basmati Rice',
      costPricePaise: 50,
      defaultSellingPricePaise: 100,
      baseUnit: BaseUnit.gram,
      stockBaseQuantity: 10000,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      sellingOptions: const [
        SellingOption(
          id: 'opt-kg',
          productId: 'p-rice',
          label: 'kg',
          baseUnitsPerInputUnit: 1000,
          pricePaise: 5000,
          pricedBaseQuantity: 1000,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
          isActive: true,
        ),
      ],
      retiredSellingOptions: const [
        SellingOption(
          id: 'opt-retired-sack',
          productId: 'p-rice',
          label: 'sack',
          barcode: '8909999999999',
          baseUnitsPerInputUnit: 25000,
          pricePaise: 100000,
          pricedBaseQuantity: 25000,
          sortOrder: 1,
          kind: SellingOptionKind.fixed,
          isActive: false,
        ),
      ],
    );
    fakeProductRepo.products['8909999999999'] = product;

    final res = await controller.acceptDetection('8909999999999');
    expect(res, isA<ScanResolutionRejected>());
    expect(
      (res as ScanResolutionRejected).reason,
      'That pack barcode is no longer valid. Review the product before selling.',
    );
    expect(fakeBillingRepo.addCalls, isEmpty);
  });

  test('scanning generic measured product transitions to needsQuantity and makes zero addLine calls', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    final product = Product(
      id: 'p-loose',
      barcode: '8901111111111',
      name: 'Loose Rice',
      costPricePaise: 50,
      defaultSellingPricePaise: 100,
      baseUnit: BaseUnit.gram,
      stockBaseQuantity: 10000,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      sellingOptions: const [
        SellingOption(
          id: 'opt-kg',
          productId: 'p-loose',
          label: 'kg',
          baseUnitsPerInputUnit: 1000,
          pricePaise: 5000,
          pricedBaseQuantity: 1000,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
          isActive: true,
        ),
      ],
    );
    fakeProductRepo.products['8901111111111'] = product;

    final res = await controller.acceptDetection('8901111111111');
    expect(res, isA<ScanResolutionNeedsQuantity>());
    expect((res as ScanResolutionNeedsQuantity).preselected.id, 'opt-kg');
    expect(fakeBillingRepo.addCalls, isEmpty);
  });

  test('scanning product with no active options makes zero addLine calls and returns rejection', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    final product = Product(
      id: 'p-retired',
      barcode: '8902222222222',
      name: 'Discontinued Item',
      costPricePaise: 50,
      defaultSellingPricePaise: 100,
      baseUnit: BaseUnit.piece,
      stockBaseQuantity: 0,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      sellingOptions: const [],
      retiredSellingOptions: const [
        SellingOption(
          id: 'opt-1',
          productId: 'p-retired',
          label: 'piece',
          baseUnitsPerInputUnit: 1,
          pricePaise: 100,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
          isActive: false,
        ),
      ],
    );
    fakeProductRepo.products['8902222222222'] = product;

    final res = await controller.acceptDetection('8902222222222');
    expect(res, isA<ScanResolutionRejected>());
    expect(
      (res as ScanResolutionRejected).reason,
      'This product has no active selling option',
    );
    expect(fakeBillingRepo.addCalls, isEmpty);
  });

  test(
    'fixed pack scan makes exactly one add with its pack quantity',
    () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();

      final product = Product(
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
            barcode: '8905555555555',
            baseUnitsPerInputUnit: 500,
            pricePaise: 4500,
            pricedBaseQuantity: 500,
            sortOrder: 0,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      fakeProductRepo.products['8905555555555'] = product;

      final res = await controller.acceptDetection('8905555555555');
      expect(res, isA<ScanResolutionSuccess>());
      final success = res as ScanResolutionSuccess;
      expect(success.product.id, 'p-tea');
      expect(success.option.id, 'opt-tea-500g');
      expect(success.baseQuantity, 500);

      expect(fakeBillingRepo.addCalls, hasLength(1));
      expect(fakeBillingRepo.addCalls.single.baseQuantity, 500);
      expect(fakeBillingRepo.addCalls.single.sellingOption.id, 'opt-tea-500g');
    },
  );

  test('generic one-item fixed scan directly adds one item', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    final product = _createPieceProduct(
      id: 'p-soap',
      barcode: '8901234567890',
      name: 'Soap',
    );
    fakeProductRepo.products['8901234567890'] = product;

    final res = await controller.acceptDetection('8901234567890');
    expect(res, isA<ScanResolutionSuccess>());
    final success = res as ScanResolutionSuccess;
    expect(success.baseQuantity, 1);
    expect(fakeBillingRepo.addCalls, hasLength(1));
    expect(fakeBillingRepo.addCalls.single.baseQuantity, 1);
  });

  test(
    'starting a fresh bill clears feedback from the previous bill',
    () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();

      final product = _createPieceProduct(
        id: 'p-soap',
        barcode: '8901234567890',
        name: 'Soap',
      );
      fakeProductRepo.products['8901234567890'] = product;

      expect(
        await controller.acceptDetection('8901234567890'),
        isA<ScanResolutionSuccess>(),
      );
      expect(controller.state.lastAddedProductName, 'Soap');
      expect(controller.state.scanConfirmation, isNotNull);

      await controller.createOrReuseEmptyDraft();

      expect(controller.state.lastAddedLineId, isNull);
      expect(controller.state.lastAddedProductName, isNull);
      expect(controller.state.scanConfirmation, isNull);
    },
  );

  test('catalog suggestion returns ScanResolutionSuggestion and zero addLine calls', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    fakeProductRepo.barcodeResolutions['8907777777777'] =
        const CatalogSuggestionResolution(
          CatalogSuggestion(
            catalogEntryId: 'cat-1',
            code: '8907777777777',
            suggestedName: 'Parle-G Biscuit',
            source: 'gs1',
            confidence: CatalogConfidence.high,
          ),
        );

    final res = await controller.acceptDetection('8907777777777');
    expect(res, isA<ScanResolutionSuggestion>());
    expect(fakeBillingRepo.addCalls, isEmpty);
  });

  test(
    'unknown barcode returns ScanResolutionNotFound and zero addLine calls',
    () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();

      final res = await controller.acceptDetection('8900000000000');
      expect(res, isA<ScanResolutionNotFound>());
      expect(fakeBillingRepo.addCalls, isEmpty);
    },
  );

  test('scanned option ID pointing to measured option returns InvalidScannedOption rejection', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    final product = Product(
      id: 'p-loose',
      barcode: '8901111111111',
      name: 'Loose Rice',
      costPricePaise: 50,
      defaultSellingPricePaise: 100,
      baseUnit: BaseUnit.gram,
      stockBaseQuantity: 10000,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      sellingOptions: const [
        SellingOption(
          id: 'opt-kg',
          productId: 'p-loose',
          label: 'kg',
          baseUnitsPerInputUnit: 1000,
          pricePaise: 5000,
          pricedBaseQuantity: 1000,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
          isActive: true,
        ),
      ],
    );
    fakeProductRepo.barcodeResolutions['8901111111111'] =
        StoreAssignmentResolution(product, sellingOptionId: 'opt-kg');

    final res = await controller.acceptDetection('8901111111111');
    expect(res, isA<ScanResolutionRejected>());
    expect(
      (res as ScanResolutionRejected).reason,
      'That pack barcode is no longer valid. Review the product before selling.',
    );
    expect(fakeBillingRepo.addCalls, isEmpty);
  });

  test('network-uncertain retry reuses the same idempotency key', () async {
    final b1 = _createBill(id: 'bill-1', number: 1);
    fakeBillingRepo.drafts = [b1];
    await controller.loadInitial();

    final soap = _createPieceProduct(
      id: 'p-1',
      barcode: '8901234567890',
      name: 'Soap',
    );
    fakeProductRepo.products['8901234567890'] = soap;

    var attempt = 0;
    final usedKeys = <String>[];
    fakeBillingRepo.customAdd = (input, v, key) async {
      attempt++;
      usedKeys.add(key);
      if (attempt == 1) {
        throw const NetworkUnavailableException('Connection failed');
      }
      return b1.copyWith(version: v + 1);
    };

    final res1 = await controller.acceptDetection('8901234567890');
    expect(res1, isA<ScanResolutionRejected>());

    final res2 = await controller.acceptDetection('8901234567890');
    expect(res2, isA<ScanResolutionSuccess>());

    expect(usedKeys, hasLength(2));
    expect(usedKeys[0], usedKeys[1]);
  });

  group('inactive products and packs', () {
    const inactiveProductCopy =
        'This product is not currently active. Restore it from Inventory before selling.';
    const inactivePackCopy =
        'This pack is not currently sold. Turn it on in Inventory before selling.';
    late Bill bill;

    setUp(() async {
      bill = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [bill];
      await controller.loadInitial();
    });

    ScanSession sessionFor(String barcode) => ScanSession(
      id: 'session-1',
      billId: 'bill-1',
      billVersion: bill.version,
      barcode: barcode,
      detectedAt: DateTime.utc(2026, 10, 13),
      generation: controller.state.generation,
      storeId: controller.state.storeId,
    );

    test(
      'an inactive product adds nothing and says where to restore it',
      () async {
        final soap = _createPieceProduct(
          id: 'p-1',
          barcode: '8901234567890',
          name: 'Soap',
        ).copyWith(isActive: false);
        fakeProductRepo.barcodeResolutions['8901234567890'] =
            InactiveProductResolution(soap);

        final res = await controller.acceptDetection('8901234567890');

        expect(res, isA<ScanResolutionRejected>());
        expect((res as ScanResolutionRejected).reason, inactiveProductCopy);
        expect(fakeBillingRepo.addCalls, isEmpty);
        expect(controller.state.scannerStatus, ScannerStatus.ready);
        expect(controller.state.currentSession, isNull);
      },
    );

    test('an inactive pack adds nothing and never falls back', () async {
      final soap = _createPieceProduct(
        id: 'p-1',
        barcode: '8901234567890',
        name: 'Soap',
      );
      fakeProductRepo.barcodeResolutions['8909999999999'] =
          InactiveOptionResolution(soap, sellingOptionId: 'opt-box');

      final res = await controller.acceptDetection('8909999999999');

      expect(res, isA<ScanResolutionRejected>());
      expect((res as ScanResolutionRejected).reason, inactivePackCopy);
      expect(fakeBillingRepo.addCalls, isEmpty);
      expect(controller.state.scannerStatus, ScannerStatus.ready);
    });

    test(
      'a product deactivated between scan and add is refused cleanly',
      () async {
        final soap = _createPieceProduct(
          id: 'p-1',
          barcode: '8901234567890',
          name: 'Soap',
        );
        fakeProductRepo.products['8901234567890'] = soap;
        fakeBillingRepo.customAdd = (input, v, key) async {
          throw const ProductInactiveException();
        };

        final res = await controller.acceptDetection('8901234567890');

        expect(res, isA<ScanResolutionRejected>());
        expect((res as ScanResolutionRejected).reason, inactiveProductCopy);
        expect(controller.state.errorMessage, inactiveProductCopy);
        expect(controller.state.scannerStatus, ScannerStatus.ready);
      },
    );

    test('the quantity-sheet path reports it instead of throwing', () async {
      final soap = _createPieceProduct(
        id: 'p-1',
        barcode: '8901234567890',
        name: 'Soap',
      );
      fakeBillingRepo.customAdd = (input, v, key) async {
        throw const ProductInactiveException();
      };

      await controller.addResolvedProduct(
        session: sessionFor('8901234567890'),
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      );

      expect(controller.state.errorMessage, inactiveProductCopy);
      expect(controller.state.mutationInFlight, isFalse);
      expect(controller.state.scannerStatus, ScannerStatus.ready);
    });

    test('a pack switched off meanwhile is refused cleanly on add', () async {
      final soap = _createPieceProduct(
        id: 'p-1',
        barcode: '8901234567890',
        name: 'Soap',
      );
      fakeBillingRepo.customAdd = (input, v, key) async {
        throw const SellingOptionInactiveException();
      };

      await controller.addResolvedProduct(
        session: sessionFor('8901234567890'),
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      );

      expect(controller.state.errorMessage, inactivePackCopy);
      expect(controller.state.mutationInFlight, isFalse);
    });

    test(
      'changing the way to sell on an inactive product keeps the line',
      () async {
        fakeBillingRepo.customUpdate = (lineId, qty, optionId, key) async {
          throw const ProductInactiveException();
        };

        await controller.updateActiveBillLineQuantity(
          'l-1',
          25000,
          sellingOptionId: 'opt-sack',
        );

        expect(controller.state.activeBill?.id, 'bill-1');
        expect(controller.state.mutationInFlight, isFalse);
        expect(
          controller.state.errorMessage,
          'This product is not currently active. Its quantity can still be '
          'changed, but not the way it is sold.',
        );
      },
    );
  });

  group('stock shortage marker', () {
    const shortage = StockShortage(
      productId: 'p-1',
      availableBaseQuantity: 25000,
      requiredBaseQuantity: 30000,
    );

    test('applies to the active bill only', () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      final b2 = _createBill(id: 'bill-2', number: 2);
      fakeBillingRepo.drafts = [b1, b2];
      await controller.loadInitial();
      final activeId = controller.state.activeBill!.id;
      final otherId = activeId == 'bill-1' ? 'bill-2' : 'bill-1';

      controller.applyStockShortage(
        BillStockShortage(billId: otherId, shortage: shortage),
      );
      expect(controller.state.stockShortage, isNull);

      controller.applyStockShortage(
        BillStockShortage(billId: activeId, shortage: shortage),
      );
      expect(controller.state.stockShortage?.billId, activeId);
      expect(controller.state.drafts, hasLength(2));
    });

    test('clears on refresh and when the active bill changes', () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      final b2 = _createBill(id: 'bill-2', number: 2);
      fakeBillingRepo.drafts = [b1, b2];
      await controller.loadInitial();
      final activeId = controller.state.activeBill!.id;

      controller.applyStockShortage(
        BillStockShortage(billId: activeId, shortage: shortage),
      );
      await controller.refresh();
      expect(controller.state.stockShortage, isNull);

      controller.applyStockShortage(
        BillStockShortage(billId: activeId, shortage: shortage),
      );
      final other = activeId == 'bill-1' ? 'bill-2' : 'bill-1';
      await controller.activateBill(other);
      expect(controller.state.stockShortage, isNull);
    });

    test('clears when a line mutation succeeds', () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();
      controller.applyStockShortage(
        const BillStockShortage(billId: 'bill-1', shortage: shortage),
      );

      await controller.updateActiveBillLineQuantity('l-1', 1000);

      expect(controller.state.stockShortage, isNull);
    });

    test('localShortagesForBill sums quantities per product, ignores unknown products, and returns all short products', () async {
      fakeProductRepo.products['b-1'] = _createPieceProduct(
        id: 'p-1',
        barcode: 'b-1',
        name: 'Apollo Hand Sanitizer',
      ).copyWith(stockBaseQuantity: 0);
      fakeProductRepo.products['b-2'] = _createPieceProduct(
        id: 'p-2',
        barcode: 'b-2',
        name: 'Sugar',
      ).copyWith(baseUnit: BaseUnit.gram, stockBaseQuantity: 500);
      fakeProductRepo.products['b-ok'] = _createPieceProduct(
        id: 'p-ok',
        barcode: 'b-ok',
        name: 'Soap',
      ).copyWith(stockBaseQuantity: 10);

      final bill = _createBill(
        id: 'bill-1',
        number: 1,
        lines: [
          _createLine(billId: 'bill-1'),
          BillLine(
            id: 'l-2',
            billId: 'bill-1',
            productId: 'p-1',
            productName: 'Soap',
            sellingOptionId: 'opt-1',
            sellingOptionLabel: 'piece',
            baseUnitsPerInputUnit: 1,
            baseQuantity: 3,
            unitPricePaise: 1000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 3000,
            createdAt: DateTime.utc(2026, 10, 1),
            sellingOptionKind: SellingOptionKind.fixed,
            productBaseUnit: BaseUnit.piece,
          ),
          BillLine(
            id: 'l-3',
            billId: 'bill-1',
            productId: 'p-2',
            productName: 'Sugar',
            sellingOptionId: 'opt-kg',
            sellingOptionLabel: 'kg',
            baseUnitsPerInputUnit: 1000,
            baseQuantity: 1000,
            unitPricePaise: 5000,
            pricedBaseQuantity: 1000,
            lineTotalPaise: 5000,
            createdAt: DateTime.utc(2026, 10, 1),
            sellingOptionKind: SellingOptionKind.measured,
            productBaseUnit: BaseUnit.gram,
          ),
          BillLine(
            id: 'l-4',
            billId: 'bill-1',
            productId: 'p-ok',
            productName: 'Soap',
            sellingOptionId: 'opt-ok',
            sellingOptionLabel: 'piece',
            baseUnitsPerInputUnit: 1,
            baseQuantity: 2,
            unitPricePaise: 1000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 2000,
            createdAt: DateTime.utc(2026, 10, 1),
            sellingOptionKind: SellingOptionKind.fixed,
            productBaseUnit: BaseUnit.piece,
          ),
          BillLine(
            id: 'l-5',
            billId: 'bill-1',
            productId: 'p-unknown',
            productName: 'Unknown',
            sellingOptionId: 'opt-u',
            sellingOptionLabel: 'piece',
            baseUnitsPerInputUnit: 1,
            baseQuantity: 5,
            unitPricePaise: 1000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 5000,
            createdAt: DateTime.utc(2026, 10, 1),
            sellingOptionKind: SellingOptionKind.fixed,
            productBaseUnit: BaseUnit.piece,
          ),
        ],
      );

      final shortages = await controller.localShortagesForBill(bill);
      expect(shortages, [
        const BillLineShortage(
          productId: 'p-1',
          productName: 'Soap',
          baseUnit: BaseUnit.piece,
          requiredBaseQuantity: 4,
          availableBaseQuantity: 0,
        ),
        const BillLineShortage(
          productId: 'p-2',
          productName: 'Sugar',
          baseUnit: BaseUnit.gram,
          requiredBaseQuantity: 1000,
          availableBaseQuantity: 500,
        ),
      ]);
    });

    test(
      'applyStockShortages marks multiple shortages on the active bill',
      () async {
        final b1 = _createBill(id: 'bill-1', number: 1);
        fakeBillingRepo.drafts = [b1];
        await controller.loadInitial();

        const second = StockShortage(
          productId: 'p-2',
          availableBaseQuantity: 0,
          requiredBaseQuantity: 2,
        );
        controller.applyStockShortages('bill-1', const [shortage, second]);
        expect(controller.state.stockShortages.map((s) => s.shortage), [
          shortage,
          second,
        ]);

        await controller.updateActiveBillLineQuantity('l-1', 1000);
        expect(controller.state.stockShortages, isEmpty);
      },
    );

    test('draft stream keeps shortage markers while active bill lines are unchanged and clears them when lines change', () async {
      final line = _createLine(billId: 'bill-1');
      final b1 = _createBill(
        id: 'bill-1',
        number: 1,
        lines: [line],
      ).copyWith(syncState: DraftSyncState.pending);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();

      const second = StockShortage(
        productId: 'p-2',
        availableBaseQuantity: 0,
        requiredBaseQuantity: 2,
      );
      controller.applyStockShortages('bill-1', const [shortage, second]);

      // Simulate a draft-sync acknowledgement writing to the bills table:
      // syncState, version, and line IDs can update while product + quantity
      // stay the same.
      fakeBillingRepo.emitDrafts([
        b1.copyWith(
          syncState: DraftSyncState.synced,
          version: b1.version + 1,
          lines: [
            BillLine(
              id: 'server-line-1',
              billId: line.billId,
              productId: line.productId,
              productName: line.productName,
              sellingOptionId: line.sellingOptionId,
              sellingOptionLabel: line.sellingOptionLabel,
              baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
              baseQuantity: line.baseQuantity,
              unitPricePaise: line.unitPricePaise,
              pricedBaseQuantity: line.pricedBaseQuantity,
              lineTotalPaise: line.lineTotalPaise,
              createdAt: line.createdAt,
              sellingOptionKind: line.sellingOptionKind,
              productBaseUnit: line.productBaseUnit,
            ),
          ],
        ),
        _createBill(id: 'bill-2', number: 2),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.stockShortages.map((s) => s.shortage), [
        shortage,
        second,
      ]);

      // Once the active bill's lines change (quantity or product), markers clear.
      fakeBillingRepo.emitDrafts([
        b1.copyWith(
          syncState: DraftSyncState.synced,
          version: b1.version + 2,
          lines: [
            BillLine(
              id: 'server-line-1',
              billId: line.billId,
              productId: line.productId,
              productName: line.productName,
              sellingOptionId: line.sellingOptionId,
              sellingOptionLabel: line.sellingOptionLabel,
              baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
              baseQuantity: 2,
              unitPricePaise: line.unitPricePaise,
              pricedBaseQuantity: line.pricedBaseQuantity,
              lineTotalPaise: 2000,
              createdAt: line.createdAt,
              sellingOptionKind: line.sellingOptionKind,
              productBaseUnit: line.productBaseUnit,
            ),
          ],
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.stockShortages, isEmpty);
    });
  });

  group('line updates', () {
    late Bill bill;

    setUp(() async {
      bill = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [bill];
      await controller.loadInitial();
    });

    test('uncertain retry of the same option change reuses its key', () async {
      var attempt = 0;
      final used = <(String?, String)>[];
      fakeBillingRepo.customUpdate = (lineId, qty, optionId, key) async {
        attempt++;
        used.add((optionId, key));
        if (attempt == 1) {
          throw const NetworkUnavailableException('Connection failed');
        }
        return bill.copyWith(version: 2);
      };

      await controller.updateActiveBillLineQuantity(
        'l-1',
        25000,
        sellingOptionId: 'opt-sack',
      );
      await controller.updateActiveBillLineQuantity(
        'l-1',
        25000,
        sellingOptionId: 'opt-sack',
      );

      expect(used, hasLength(2));
      expect(used[0].$1, 'opt-sack');
      expect(used[0].$2, used[1].$2);
    });

    test('a changed payload gets a new key', () async {
      final keys = <String>[];
      fakeBillingRepo.customUpdate = (lineId, qty, optionId, key) async {
        keys.add(key);
        throw const NetworkUnavailableException('Connection failed');
      };

      await controller.updateActiveBillLineQuantity('l-1', 25000);
      await controller.updateActiveBillLineQuantity(
        'l-1',
        25000,
        sellingOptionId: 'opt-sack',
      );

      expect(keys, hasLength(2));
      expect(keys[0], isNot(keys[1]));
    });

    test('inactive target reloads the bill and keeps the draft', () async {
      fakeBillingRepo.customUpdate = (lineId, qty, optionId, key) async {
        throw const SellingOptionInactiveException();
      };

      await controller.updateActiveBillLineQuantity(
        'l-1',
        25000,
        sellingOptionId: 'opt-retired',
      );

      expect(controller.state.activeBill?.id, 'bill-1');
      expect(controller.state.mutationInFlight, isFalse);
      expect(controller.state.errorMessage, contains('no longer available'));
    });
  });

  group('Scanner readiness centralization and retry pause-reason preservation', () {
    test(
      'resetScanner preserves existing pause reasons and clears only error',
      () {
        controller.pauseScanner(ScannerPauseReason.billExpanded);
        controller.pauseScanner(ScannerPauseReason.error);
        expect(controller.state.scannerPauseReasons, {
          ScannerPauseReason.billExpanded,
          ScannerPauseReason.error,
        });

        controller.resetScanner();
        expect(controller.state.scannerPauseReasons, {
          ScannerPauseReason.billExpanded,
        });
        expect(controller.state.isCameraAvailable, isTrue);
        expect(controller.state.scannerStatus, ScannerStatus.paused);
        expect(controller.state.isScannerPaused, isTrue);
      },
    );

    test(
      'setCameraAvailable(true) does not jump to ready if pause reasons exist',
      () {
        controller.pauseScanner(ScannerPauseReason.sheetOpen);
        controller.setCameraAvailable(false);
        expect(controller.state.scannerStatus, ScannerStatus.cameraUnavailable);

        controller.setCameraAvailable(true);
        expect(controller.state.scannerStatus, ScannerStatus.paused);
        expect(controller.state.isScannerPaused, isTrue);

        controller.resumeScanner(ScannerPauseReason.sheetOpen);
        expect(
          controller.state.scannerStatus,
          ScannerStatus.paused,
        ); // No active bill yet
      },
    );

    test(
      'resumeScanner respects camera unavailability and activeBill existence',
      () async {
        final b1 = _createBill(id: 'bill-1', number: 1);
        fakeBillingRepo.drafts = [b1];
        await controller.loadInitial();

        // 1. Camera unavailable keeps status cameraUnavailable on resume
        controller.setCameraAvailable(false);
        controller.pauseScanner(ScannerPauseReason.sheetOpen);
        expect(controller.state.scannerStatus, ScannerStatus.cameraUnavailable);
        controller.resumeScanner(ScannerPauseReason.sheetOpen);
        expect(controller.state.scannerStatus, ScannerStatus.cameraUnavailable);

        // 2. Camera becomes available, returns to ready with active bill
        controller.setCameraAvailable(true);
        expect(controller.state.scannerStatus, ScannerStatus.ready);

        // 3. If activeBill is null, resume leaves status paused
        fakeBillingRepo.drafts = [];
        await controller.refresh();
        expect(controller.state.activeBill, isNull);
        controller.pauseScanner(ScannerPauseReason.backgrounded);
        controller.resumeScanner(ScannerPauseReason.backgrounded);
        expect(controller.state.scannerStatus, ScannerStatus.paused);
      },
    );

    test('nested pauseScanner calls for same reason require matching releases before unpausing', () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();
      expect(controller.state.scannerStatus, ScannerStatus.ready);

      // Acquire two nested leases for sheetOpen (e.g. unknown barcode sheet -> product search)
      final lease1 = controller.pauseScanner(ScannerPauseReason.sheetOpen);
      final lease2 = controller.pauseScanner(ScannerPauseReason.sheetOpen);

      expect(controller.state.scannerPauseReasons, {
        ScannerPauseReason.sheetOpen,
      });
      expect(controller.state.scannerStatus, ScannerStatus.paused);
      expect(lease1.isReleased, isFalse);
      expect(lease2.isReleased, isFalse);

      // Releasing first lease keeps sheetOpen active and scanner paused
      lease1.release();
      expect(lease1.isReleased, isTrue);
      expect(controller.state.scannerPauseReasons, {
        ScannerPauseReason.sheetOpen,
      });
      expect(controller.state.scannerStatus, ScannerStatus.paused);

      // Releasing lease1 again is idempotent
      lease1.release();
      expect(controller.state.scannerPauseReasons, {
        ScannerPauseReason.sheetOpen,
      });

      // Releasing second lease removes sheetOpen and unpauses scanner
      lease2.release();
      expect(lease2.isReleased, isTrue);
      expect(controller.state.scannerPauseReasons, isEmpty);
      expect(controller.state.scannerStatus, ScannerStatus.ready);
    });

    test(
      'clearPauseReason clears all counts for a reason immediately',
      () async {
        final b1 = _createBill(id: 'bill-1', number: 1);
        fakeBillingRepo.drafts = [b1];
        await controller.loadInitial();

        controller.pauseScanner(ScannerPauseReason.sheetOpen);
        controller.pauseScanner(ScannerPauseReason.sheetOpen);
        expect(controller.state.scannerPauseReasons, {
          ScannerPauseReason.sheetOpen,
        });

        controller.clearPauseReason(ScannerPauseReason.sheetOpen);
        expect(controller.state.scannerPauseReasons, isEmpty);
        expect(controller.state.scannerStatus, ScannerStatus.ready);
      },
    );

    test(
      'a cleared stale lease cannot release a newer lease for the same reason',
      () async {
        final b1 = _createBill(id: 'bill-1', number: 1);
        fakeBillingRepo.drafts = [b1];
        await controller.loadInitial();

        final staleLease = controller.pauseScanner(
          ScannerPauseReason.sheetOpen,
        );
        controller.clearPauseReason(ScannerPauseReason.sheetOpen);
        final currentLease = controller.pauseScanner(
          ScannerPauseReason.sheetOpen,
        );

        staleLease.release();

        expect(controller.state.scannerPauseReasons, {
          ScannerPauseReason.sheetOpen,
        });
        expect(controller.state.scannerStatus, ScannerStatus.paused);

        currentLease.release();
        expect(controller.state.scannerPauseReasons, isEmpty);
        expect(controller.state.scannerStatus, ScannerStatus.ready);
      },
    );
  });

  group('Typed camera failures', () {
    for (final kind in CameraFailureKind.values) {
      test('reporting $kind pauses scanning as cameraUnavailable', () async {
        final b1 = _createBill(id: 'bill-1', number: 1);
        fakeBillingRepo.drafts = [b1];
        await controller.loadInitial();
        expect(controller.state.scannerStatus, ScannerStatus.ready);

        controller.reportCameraFailure(
          CameraFailure(kind, debugCause: StateError('secret-$kind')),
        );

        expect(controller.state.cameraFailure?.kind, kind);
        expect(controller.state.isCameraAvailable, isFalse);
        expect(
          controller.state.scannerPauseReasons,
          contains(ScannerPauseReason.cameraUnavailable),
        );
        expect(controller.state.scannerStatus, ScannerStatus.cameraUnavailable);
        expect(controller.state.isScannerPaused, isTrue);
      });
    }

    test(
      'clearing camera failure restores the status implied by remaining pauses',
      () async {
        final b1 = _createBill(id: 'bill-1', number: 1);
        fakeBillingRepo.drafts = [b1];
        await controller.loadInitial();
        final background = controller.pauseScanner(
          ScannerPauseReason.backgrounded,
        );

        controller.reportCameraFailure(
          const CameraFailure(CameraFailureKind.restartFailed),
        );
        controller.clearCameraFailure();

        expect(controller.state.cameraFailure, isNull);
        expect(controller.state.isCameraAvailable, isTrue);
        expect(controller.state.scannerPauseReasons, {
          ScannerPauseReason.backgrounded,
        });
        expect(controller.state.scannerStatus, ScannerStatus.paused);

        background.release();
        expect(controller.state.scannerPauseReasons, isEmpty);
        expect(controller.state.scannerStatus, ScannerStatus.ready);
      },
    );

    test('clearing camera failure leaves backgrounded and billExpanded leases intact', () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();
      final background = controller.pauseScanner(
        ScannerPauseReason.backgrounded,
      );
      controller.beginBillReview();

      controller.reportCameraFailure(
        const CameraFailure(CameraFailureKind.unavailable),
      );
      controller.clearCameraFailure();

      expect(controller.state.cameraFailure, isNull);
      expect(controller.state.scannerPauseReasons, {
        ScannerPauseReason.backgrounded,
        ScannerPauseReason.billExpanded,
      });
      expect(controller.state.scannerStatus, ScannerStatus.paused);

      // Clearing twice must not release unrelated leases.
      controller.clearCameraFailure();
      expect(controller.state.scannerPauseReasons, {
        ScannerPauseReason.backgrounded,
        ScannerPauseReason.billExpanded,
      });

      background.release();
      expect(controller.state.scannerPauseReasons, {
        ScannerPauseReason.billExpanded,
      });
      controller.finishBillReviewCollapse();
      expect(controller.state.scannerPauseReasons, isEmpty);
      expect(controller.state.scannerStatus, ScannerStatus.ready);
    });

    test('repeated reports share one camera pause lease', () async {
      final b1 = _createBill(id: 'bill-1', number: 1);
      fakeBillingRepo.drafts = [b1];
      await controller.loadInitial();

      controller.reportCameraFailure(
        const CameraFailure(CameraFailureKind.permissionDenied),
      );
      controller.reportCameraFailure(
        const CameraFailure(CameraFailureKind.restartFailed),
      );
      expect(
        controller.state.cameraFailure?.kind,
        CameraFailureKind.restartFailed,
      );

      controller.clearCameraFailure();

      expect(
        controller.state.scannerPauseReasons,
        isNot(contains(ScannerPauseReason.cameraUnavailable)),
      );
      expect(controller.state.scannerStatus, ScannerStatus.ready);
    });
  });

  group('open draft filtering by creator user', () {
    late _FakeBillingRepository repo;
    late _FakeProductRepository catalog;
    late ProviderContainer userContainer;
    late BillingWorkspaceController userController;

    setUp(() {
      repo = _FakeBillingRepository();
      catalog = _FakeProductRepository();
      userContainer = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(
            () => _FakeSessionController(userId: 'user-1'),
          ),
          billingWorkspaceControllerProvider.overrideWith(
            () => BillingWorkspaceController(
              billingRepository: repo,
              catalogReader: catalog,
            ),
          ),
        ],
      );
      userController = userContainer.read(
        billingWorkspaceControllerProvider.notifier,
      );
    });

    tearDown(() async {
      userContainer.dispose();
      await repo.close();
    });

    test('watchDrafts shows only current user and null-creator drafts', () async {
      final mine = _createBill(id: 'mine', number: 1, creatorUserId: 'user-1');
      final other = _createBill(id: 'other', number: 2, creatorUserId: 'user-2');
      final unknown = _createBill(id: 'unknown', number: 3);

      repo.emitDrafts([other, mine, unknown]);
      await Future<void>.delayed(Duration.zero);

      expect(userController.state.drafts, [mine, unknown]);
      expect(userController.state.activeBillId, mine.id);
    });

    test('listDrafts paths show only current user and null-creator drafts', () async {
      final mine = _createBill(id: 'mine', number: 1, creatorUserId: 'user-1');
      final other = _createBill(id: 'other', number: 2, creatorUserId: 'user-2');
      final unknown = _createBill(id: 'unknown', number: 3);
      repo.drafts = [other, mine, unknown];

      await userController.loadInitial();
      expect(userController.state.drafts, [mine, unknown]);
      expect(userController.state.activeBillId, mine.id);

      await userController.refresh();
      expect(userController.state.drafts, [mine, unknown]);
      expect(userController.state.activeBillId, mine.id);
    });

    test('active bill falls back when hidden by the filter', () async {
      final other = _createBill(id: 'other', number: 1, creatorUserId: 'user-2');
      final mine = _createBill(id: 'mine', number: 2, creatorUserId: 'user-1');

      // Seed active bill as 'other' (as if previously selected before ownership
      // was known or after a reload).
      repo.emitDrafts([_createBill(id: 'other', number: 1), mine]);
      await Future<void>.delayed(Duration.zero);
      expect(userController.state.activeBillId, other.id);

      // Stream emits 'other' as belonging to user-2 -> falls back to 'mine'.
      repo.emitDrafts([other, mine]);
      await Future<void>.delayed(Duration.zero);
      expect(userController.state.drafts, [mine]);
      expect(userController.state.activeBillId, mine.id);

      // Refresh with only another user's draft -> falls back to null.
      repo.drafts = [other];
      await userController.refresh();
      expect(userController.state.drafts, isEmpty);
      expect(userController.state.activeBillId, isNull);
    });

    test('loadMoreDrafts keeps cursor from unfiltered page', () async {
      final other1 = _createBill(id: 'o-1', number: 1, creatorUserId: 'user-2');
      final other2 = _createBill(id: 'o-2', number: 2, creatorUserId: 'user-2');
      final other3 = _createBill(id: 'o-3', number: 3, creatorUserId: 'user-2');
      final mine = _createBill(id: 'm-1', number: 4, creatorUserId: 'user-1');
      final unknown = _createBill(id: 'u-1', number: 5);
      final seenCursors = <String?>[];

      repo.customList = (limit, cursor) async {
        seenCursors.add(cursor);
        if (cursor == null) {
          return BillPage(items: [other1, other2], nextCursor: 'page-2');
        }
        if (cursor == 'page-2') {
          return BillPage(items: [other3, mine], nextCursor: 'page-3');
        }
        return BillPage(items: [unknown], nextCursor: null);
      };

      await userController.loadInitial();
      expect(userController.state.drafts, isEmpty);
      expect(userController.state.activeBillId, isNull);
      expect(userController.state.nextCursor, 'page-2');

      await userController.loadMoreDrafts();
      expect(userController.state.drafts, [mine]);
      expect(userController.state.nextCursor, 'page-3');

      await userController.loadMoreDrafts();
      expect(userController.state.drafts, [mine, unknown]);
      expect(userController.state.nextCursor, isNull);
      expect(seenCursors, [null, 'page-2', 'page-3']);
    });
  });
}

Bill _createBill({
  required String id,
  required int number,
  int version = 1,
  List<BillLine> lines = const [],
  String? creatorUserId,
}) {
  return Bill(
    id: id,
    number: number,
    status: BillStatus.draft,
    lines: lines,
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
    version: version,
    creatorUserId: creatorUserId,
  );
}

class _FakeSessionController extends SessionController {
  _FakeSessionController({required this.userId});

  final String userId;

  @override
  SessionState build() {
    return SessionReady(
      user: UserProfile(
        id: userId,
        firebaseUid: 'uid-$userId',
        phoneNumber: '+919876543210',
        displayName: 'Cashier',
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 'store-1',
        storeName: 'Kirana Store',
        isOwner: false,
        roles: const {'cashier'},
        permissions: const {'billing.read', 'billing.create', 'billing.update'},
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      allStores: const [],
    );
  }
}

Product _createPieceProduct({
  required String id,
  required String barcode,
  required String name,
}) {
  return Product(
    id: id,
    barcode: barcode,
    name: name,
    costPricePaise: 500,
    defaultSellingPricePaise: 1000,
    baseUnit: BaseUnit.piece,
    stockBaseQuantity: 50,
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
    sellingOptions: const [
      SellingOption(
        id: 'opt-piece',
        productId: 'p-1',
        label: 'piece',
        baseUnitsPerInputUnit: 1,
        pricePaise: 1000,
        pricedBaseQuantity: 1,
        sortOrder: 0,
        kind: SellingOptionKind.fixed,
        isActive: true,
      ),
    ],
  );
}

BillLine _createLine({required String billId}) {
  return BillLine(
    id: 'line-$billId',
    billId: billId,
    productId: 'p-1',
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
  );
}

class _FakeProductRepository implements BillingCatalogReader {
  final Map<String, Product> products = {};
  final Map<String, BarcodeResolution> barcodeResolutions = {};
  Future<BarcodeResolution> Function(String code)? customResolve;
  Future<Product?> Function(String barcode)? customLookup;

  @override
  Future<List<Product>> search(String query) async {
    final normalized = query.trim().toLowerCase();
    return products.values
        .where((p) => p.name.toLowerCase().contains(normalized))
        .toList();
  }

  @override
  Future<Product?> getById(String id) async =>
      products.values.where((p) => p.id == id).firstOrNull;

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async {
    if (customResolve != null) return customResolve!(code);
    if (customLookup != null) {
      final product = await customLookup!(code);
      if (product == null) return const UnknownBarcodeResolution();
      final option = product.allSellingOptions
          .where((o) => o.barcode == code)
          .firstOrNull;
      return StoreAssignmentResolution(product, sellingOptionId: option?.id);
    }
    if (barcodeResolutions.containsKey(code)) {
      return barcodeResolutions[code]!;
    }
    final product = products[code];
    if (product != null) {
      final option = product.allSellingOptions
          .where((o) => o.barcode == code)
          .firstOrNull;
      return StoreAssignmentResolution(product, sellingOptionId: option?.id);
    }
    return const UnknownBarcodeResolution();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  List<Bill> drafts = [];
  final StreamController<List<Bill>> _draftUpdates =
      StreamController<List<Bill>>.broadcast();
  final List<AddBillLine> addCalls = [];
  int createCalls = 0;
  Future<Bill> Function(
    AddBillLine input,
    int billVersion,
    String idempotencyKey,
  )?
  customAdd;
  Future<BillPage> Function(int limit, String? cursor)? customList;
  Future<Bill> Function(String idempotencyKey)? customCreate;
  Future<Bill> Function(
    String lineId,
    int baseQuantity,
    String? sellingOptionId,
    String idempotencyKey,
  )?
  customUpdate;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    if (customList != null) return customList!(limit, cursor);
    return BillPage(items: drafts);
  }

  @override
  Stream<List<Bill>> watchDrafts() => _draftUpdates.stream;

  void emitDrafts(List<Bill> value) => _draftUpdates.add(value);

  Future<void> close() => _draftUpdates.close();

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) => throw UnimplementedError('Bill history is not used by this test');

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    createCalls++;
    if (customCreate != null) return customCreate!(idempotencyKey);
    final newBill = _createBill(
      id: 'created-$createCalls',
      number: 100 + createCalls,
    );
    drafts.insert(0, newBill);
    return newBill;
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    addCalls.add(input);
    if (customAdd != null) {
      return customAdd!(input, billVersion, idempotencyKey);
    }
    return drafts.firstWhere((b) => b.id == input.billId);
  }

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) async {
    final bill = drafts.firstWhere((b) => b.id == billId);
    drafts.removeWhere((b) => b.id == billId);
    return bill.copyWith(
      status: BillStatus.cancelled,
      version: billVersion + 1,
    );
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    final bill = drafts.firstWhere((b) => b.id == billId);
    drafts.removeWhere((b) => b.id == billId);
    return bill.copyWith(
      status: BillStatus.completed,
      version: billVersion + 1,
    );
  }

  @override
  Future<Bill?> getById(String billId) async {
    return drafts.where((b) => b.id == billId).firstOrNull;
  }

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) async {
    return drafts.firstWhere((b) => b.id == billId);
  }

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) async {
    return drafts.firstWhere((b) => b.id == billId);
  }

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async {
    if (customUpdate != null) {
      return customUpdate!(
        lineId,
        baseQuantity,
        sellingOptionId,
        idempotencyKey,
      );
    }
    return drafts.firstWhere((b) => b.id == billId);
  }
}
