import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/data/billing_catalog_reader.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/billing/presentation/checkout/cash_checkout_view.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_sheet.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_success_view.dart';
import 'package:unknown/features/billing/presentation/checkout/payment_selection_view.dart';
import 'package:unknown/features/billing/presentation/workspace/all_bills_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/camera_first_billing_workspace.dart'
    show billingHeaderTorchKey, billingScannerPaneKey;
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/scanner/application/camera_failure.dart';
import 'package:unknown/features/scanner/application/camera_lifecycle_coordinator.dart';
import 'package:unknown/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:unknown/features/suggestions/application/suggestion_providers.dart';
import 'package:unknown/features/sync/application/sync_controller.dart';
import 'package:unknown/features/sync/application/sync_providers.dart';
import 'package:unknown/features/sync/data/sync_repository.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

class _LifecycleTestBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  final draftUpdates = StreamController<List<Bill>>.broadcast(sync: true);
  List<Bill> store1Drafts = [];
  List<Bill> store2Drafts = [];
  String currentStoreId = 's-1';
  int addLineCallCount = 0;

  List<Bill> get activeDrafts =>
      currentStoreId == 's-1' ? store1Drafts : store2Drafts;

  int refreshCallCount = 0;

  @override
  Stream<List<Bill>> watchDrafts() => draftUpdates.stream;

  void emitDrafts() => draftUpdates.add(List<Bill>.of(activeDrafts));

  Completer<void>? refreshGate;
  Object? refreshError;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    refreshCallCount++;
    if (refreshGate != null) await refreshGate!.future;
    if (refreshError != null) throw refreshError!;
    return BillPage(items: activeDrafts, nextCursor: null);
  }

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    final drafts = activeDrafts;
    final bill = Bill(
      id: 'draft-$currentStoreId-${drafts.length + 1}',
      number: drafts.length + 1,
      status: BillStatus.draft,
      version: 1,
      lines: const [],
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    drafts.insert(0, bill);
    emitDrafts();
    return bill;
  }

  @override
  Future<Bill?> getById(String billId) async {
    return activeDrafts.where((b) => b.id == billId).firstOrNull;
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    addLineCallCount++;
    return activeDrafts.first;
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    final bill = activeDrafts.firstWhere((b) => b.id == billId);
    final completed = bill.copyWith(
      status: BillStatus.completed,
      version: billVersion + 1,
    );
    activeDrafts.removeWhere((draft) => draft.id == billId);
    emitDrafts();
    return completed;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLifecycleScannerController extends MobileScannerController {
  _FakeLifecycleScannerController({
    TorchState torchState = TorchState.off,
    this.torchCompleter,
    this.throwOnToggle = false,
  }) {
    value = value.copyWith(torchState: torchState);
  }

  final Completer<void>? torchCompleter;
  final bool throwOnToggle;
  int disposeCallCount = 0;
  int toggleTorchCallCount = 0;
  bool disposedWhileTorchPending = false;

  void setTorchState(TorchState newState) {
    value = value.copyWith(torchState: newState);
  }

  @override
  Future<void> toggleTorch() async {
    toggleTorchCallCount++;
    if (throwOnToggle) {
      throw Exception('Hardware failure');
    }
    if (torchCompleter != null) {
      await torchCompleter!.future;
    }
    final next = value.torchState == TorchState.on
        ? TorchState.off
        : TorchState.on;
    value = value.copyWith(torchState: next);
  }

  @override
  Future<void> dispose() async {
    if (torchCompleter != null && !torchCompleter!.isCompleted) {
      disposedWhileTorchPending = true;
    }
    disposeCallCount++;
    return super.dispose();
  }
}

/// A workspace controller whose resume refresh throws instead of returning
/// `false`, so the page's defensive error path is exercised as well.
class _ThrowingRefreshBillingController extends BillingWorkspaceController {
  @override
  Future<bool> refresh() async {
    throw StateError('refresh exploded');
  }
}

class _FakeCameraLifecycle implements CameraLifecycle {
  final actions = <String>[];
  CameraFailureSink? onFailure;
  bool active = false;
  bool disposed = false;
  bool failNextStart = false;

  /// Whether a successful activation publishes `null` through the failure
  /// sink. The production coordinator only clears a failure it published
  /// itself; a denial reported out-of-band by the scanner view is never
  /// echoed back as `null`. Set false to model that coordinator.
  bool publishClearOnSuccess = true;
  Completer<void>? startGate;
  Completer<void>? startBegun;

  @override
  Future<bool> setActive(bool nextActive) async {
    if (disposed) return false;
    actions.add(nextActive ? 'start' : 'stop');
    if (!nextActive) {
      active = false;
      return true;
    }
    startBegun?.complete();
    startBegun = null;
    final gate = startGate;
    startGate = null;
    if (gate != null) await gate.future;
    if (failNextStart) {
      failNextStart = false;
      active = false;
      onFailure?.call(const CameraFailure(CameraFailureKind.restartFailed));
      return false;
    }
    active = true;
    if (publishClearOnSuccess) onFailure?.call(null);
    return true;
  }

  @override
  Future<bool> retry() => setActive(true);

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    active = false;
  }
}

class _AcknowledgedCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => true;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {}
}

class _LifecyclePaymentProfileRepo implements PaymentProfileRepository {
  @override
  Future<StorePaymentProfile> getProfile() async => const StorePaymentProfile(
    version: 1,
    upiVpa: 'store@upi',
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

class _LifecycleCustomerRepo implements CustomerRepository {
  @override
  Future<Customer?> lookupByPhone(String e164Phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LifecycleProductRepo implements ProductRepository, BillingCatalogReader {
  @override
  Future<List<Product>> search(String query) async => const [];

  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async =>
      const UnknownBarcodeResolution();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LifecycleSessionController extends SessionController {
  _LifecycleSessionController({required this.session});

  SessionReady session;

  @override
  SessionState build() => session;

  void updatePermissions(Set<String> newPermissions) {
    session = SessionReady(
      user: session.user,
      selectedStore: StoreMembershipSummary(
        storeId: session.selectedStore.storeId,
        storeName: session.selectedStore.storeName,
        isOwner: session.selectedStore.isOwner,
        roles: session.selectedStore.roles,
        permissions: newPermissions,
        membershipStatus: session.selectedStore.membershipStatus,
        membershipVersion: session.selectedStore.membershipVersion,
        createdAt: session.selectedStore.createdAt,
      ),
      allStores: session.allStores,
    );
    state = session;
  }

  void switchStore(String storeId) {
    final next = session.allStores.firstWhere((s) => s.storeId == storeId);
    session = SessionReady(
      user: session.user,
      selectedStore: next,
      allStores: session.allStores,
    );
    ref.read(selectedStoreIdProvider.notifier).setStoreId(storeId);
    state = session;
  }
}

/// A minimal [SyncRepository] whose manifest request can be held in flight, so
/// the Billing-entry trigger's coalescing behaviour is observable without any
/// real network or polling.
class _LifecycleSyncRepo implements SyncRepository {
  SyncManifest? manifest;
  Completer<void>? manifestGate;
  Completer<void>? manifestRequested;

  CatalogSnapshot Function(int call)? catalog;
  StockSnapshot Function(int call)? stock;
  EmbeddingSnapshot Function(int call)? embeddings;

  int manifestCalls = 0;

  @override
  Future<SyncManifest> getManifest({required String expectedStoreId}) async {
    manifestCalls++;
    manifestRequested?.complete();
    if (manifestGate != null) await manifestGate!.future;
    return manifest!;
  }

  @override
  Future<CatalogSnapshot> getCatalog({required String expectedStoreId}) async =>
      catalog!(0);

  @override
  Future<StockSnapshot> getStock({required String expectedStoreId}) async =>
      stock!(0);

  @override
  Future<EmbeddingSnapshot> getEmbeddings({
    required String expectedStoreId,
    int? expectedDimension,
  }) async => embeddings!(0);
}

SyncManifest _lifecycleManifest({String storeId = 's-1'}) => SyncManifest(
  storeId: storeId,
  catalogRevision: 1,
  stockRevision: 1,
  embeddingRevision: 1,
  embeddingModel: const SyncEmbeddingModel(
    id: 'm1',
    dimension: 2,
    encoding: EmbeddingEncoding.float32LeBase64,
  ),
  generatedAt: DateTime.utc(2026, 1, 1),
);

CatalogSnapshot _lifecycleCatalog({String storeId = 's-1'}) => CatalogSnapshot(
  storeId: storeId,
  revision: 1,
  products: [
    CatalogProduct(
      id: 'p1',
      name: 'Rice',
      baseUnit: BaseUnit.piece,
      costPricePaise: 100,
      defaultSellingPricePaise: 200,
      sellingOptions: const [],
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      version: 1,
      isActive: true,
    ),
  ],
);

StockSnapshot _lifecycleStock({String storeId = 's-1'}) => StockSnapshot(
  storeId: storeId,
  revision: 1,
  items: [
    StockItem(
      productId: 'p1',
      stockBaseQuantity: 5,
      productVersion: 1,
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ],
);

EmbeddingSnapshot _lifecycleEmbeddings({String storeId = 's-1'}) =>
    EmbeddingSnapshot(
      storeId: storeId,
      revision: 1,
      modelId: 'm1',
      dimension: 2,
      encoding: EmbeddingEncoding.float32LeBase64,
      items: [
        EmbeddingItem(
          imageId: 'i1',
          productId: 'p1',
          vectorBytes: Uint8List(8),
        ),
      ],
    );

void main() {
  late _LifecycleTestBillingRepo billingRepo;
  late _LifecyclePaymentProfileRepo profileRepo;
  late _LifecycleCustomerRepo customerRepo;
  late _LifecycleProductRepo productRepo;

  final user = UserProfile(
    id: 'u-1',
    firebaseUid: 'fb-1',
    phoneNumber: '+919876543210',
    displayName: 'Test User',
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  final store1 = StoreMembershipSummary(
    storeId: 's-1',
    storeName: 'Store One',
    isOwner: false,
    roles: const {'inventory', 'cashier'},
    permissions: const {
      'store.read',
      'catalog.read',
      'catalog.write',
      'inventory.read',
      'billing.read',
      'billing.create',
      'billing.update',
      'billing.complete',
      'billing.cancel',
    },
    membershipStatus: 'active',
    membershipVersion: 1,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  final store2 = StoreMembershipSummary(
    storeId: 's-2',
    storeName: 'Store Two',
    isOwner: false,
    roles: const {'cashier'},
    permissions: const {
      'store.read',
      'catalog.read',
      'inventory.read',
      'billing.read',
      'billing.create',
      'billing.update',
      'billing.complete',
    },
    membershipStatus: 'active',
    membershipVersion: 1,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  setUp(() {
    billingRepo = _LifecycleTestBillingRepo();
    profileRepo = _LifecyclePaymentProfileRepo();
    customerRepo = _LifecycleCustomerRepo();
    productRepo = _LifecycleProductRepo();
  });

  tearDown(() async {
    await billingRepo.draftUpdates.close();
  });

  Widget buildApp({
    required _LifecycleSessionController sessionController,
    Widget home = const UnknownApp(),
    _FakeCameraLifecycle? cameraLifecycle,
    CameraSettingsOpener? settingsOpener,
    bool acknowledgeDisclosure = false,
    bool singleCameraScannerEnabled = false,
    List<Override> extraOverrides = const [],
  }) {
    final lifecycle = cameraLifecycle ?? _FakeCameraLifecycle();
    return ProviderScope(
      overrides: [
        autoSuggestEnabledProvider.overrideWithValue(
          singleCameraScannerEnabled,
        ),
        billingRepositoryProvider.overrideWithValue(billingRepo),
        paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
        customerRepositoryProvider.overrideWithValue(customerRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        billingCatalogReaderProvider.overrideWithValue(productRepo),
        sessionControllerProvider.overrideWith(() => sessionController),
        billingScannerBuilderProvider.overrideWithValue(
          (controller, analysisEnabled, onDetected) => const SizedBox.shrink(),
        ),
        billingCameraLifecycleFactoryProvider.overrideWithValue(({
          required start,
          required stop,
          required onFailure,
        }) {
          lifecycle.onFailure = onFailure;
          return lifecycle;
        }),
        if (settingsOpener != null)
          cameraSettingsOpenerProvider.overrideWithValue(settingsOpener),
        if (acknowledgeDisclosure)
          cameraDisclosurePreferencesProvider.overrideWithValue(
            _AcknowledgedCameraDisclosurePreferences(),
          ),
        ...extraOverrides,
      ],
      child: home,
    );
  }

  /// The focus node that the given control uses for keyboard or switch access.
  FocusNode focusNodeInside(WidgetTester tester, Finder finder) {
    final focusWidget = find
        .descendant(of: finder, matching: find.byType(Focus))
        .first;
    final inner = find
        .descendant(of: focusWidget, matching: find.byType(MouseRegion))
        .first;
    return Focus.of(tester.element(inner));
  }

  group('Billing App Lifecycle (Background / Resume)', () {
    testWidgets(
      'inactive then paused acquires one lifecycle pause and resumed releases it',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-lifecycle-sequence',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
        );

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        final state = container.read(billingWorkspaceControllerProvider);
        expect(
          state.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.backgrounded)),
        );
        expect(state.scannerStatus, ScannerStatus.ready);
      },
    );

    testWidgets(
      'pauses scanner on background and resumes with draft reload on resume',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );

        billingRepo.store1Drafts = [
          Bill(
            id: 'b-1',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);

        // Initially scanner is ready and not paused by background
        var wsState = container.read(billingWorkspaceControllerProvider);
        expect(
          wsState.scannerPauseReasons.contains(ScannerPauseReason.backgrounded),
          isFalse,
        );

        final initialRefreshCount = billingRepo.refreshCallCount;

        // Background the app
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        wsState = container.read(billingWorkspaceControllerProvider);
        expect(
          wsState.scannerPauseReasons.contains(ScannerPauseReason.backgrounded),
          isTrue,
        );
        expect(wsState.scannerStatus, ScannerStatus.paused);

        // Resume the app
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        wsState = container.read(billingWorkspaceControllerProvider);
        expect(
          wsState.scannerPauseReasons.contains(ScannerPauseReason.backgrounded),
          isFalse,
        );
        // Refresh was called on resume to reload authoritative drafts
        expect(billingRepo.refreshCallCount, greaterThan(initialRefreshCount));
      },
    );

    testWidgets(
      'repeated background transitions dismiss each newly opened bills sheet',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-1',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);

        for (var attempt = 0; attempt < 2; attempt++) {
          await tester.tap(find.byKey(allBillsButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(allBillsSheetKey), findsOneWidget);

          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          await tester.pumpAndSettle();
          expect(
            container
                .read(billingWorkspaceControllerProvider)
                .scannerPauseReasons,
            contains(ScannerPauseReason.backgrounded),
          );

          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(allBillsSheetKey),
            findsNothing,
            reason: 'sheet remained open on attempt $attempt',
          );
        }
      },
    );

    testWidgets(
      'backgrounding dismisses an open checkout and clears its state',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-checkout',
            number: 8,
            status: BillStatus.draft,
            version: 1,
            lines: [
              BillLine(
                id: 'line-1',
                billId: 'b-checkout',
                productId: 'product-1',
                productName: 'Soap',
                sellingOptionId: 'option-1',
                sellingOptionLabel: 'piece',
                sellingOptionKind: SellingOptionKind.fixed,
                productBaseUnit: BaseUnit.piece,
                baseUnitsPerInputUnit: 1,
                baseQuantity: 1,
                unitPricePaise: 2500,
                pricedBaseQuantity: 1,
                lineTotalPaise: 2500,
                createdAt: DateTime.utc(2026, 10, 1),
              ),
            ],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(checkoutSheetKey), findsOneWidget);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(find.byKey(checkoutSheetKey), findsNothing);
        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);
        expect(
          container.read(checkoutControllerProvider).status,
          CheckoutStatus.closed,
        );
      },
    );
  });

  group('Store Switching Lifecycle & Tenant Isolation', () {
    testWidgets(
      'switching stores clears drafts, checkout state, and loads target store drafts',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );

        billingRepo.store1Drafts = [
          Bill(
            id: 'b-store1',
            number: 101,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        billingRepo.store2Drafts = [
          Bill(
            id: 'b-store2',
            number: 202,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Bill #101'), findsWidgets);
        expect(find.textContaining('Bill #202'), findsNothing);

        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);

        // Open checkout controller on store 1 bill
        final bill1 = billingRepo.store1Drafts.first;
        await container.read(checkoutControllerProvider.notifier).open(bill1);
        expect(
          container.read(checkoutControllerProvider).status,
          CheckoutStatus.selectingMethod,
        );

        // Now switch to store 2
        billingRepo.currentStoreId = 's-2';
        sessionController.switchStore('s-2');
        await tester.pumpAndSettle();

        // Target store drafts loaded, previous store drafts cleared
        expect(find.textContaining('Bill #202'), findsWidgets);
        expect(find.textContaining('Bill #101'), findsNothing);

        // Checkout controller was automatically reset on store change
        expect(
          container.read(checkoutControllerProvider).status,
          CheckoutStatus.closed,
        );
        expect(container.read(checkoutControllerProvider).bill, isNull);
      },
    );
  });

  group('Permission Revocation Lifecycle', () {
    testWidgets(
      'revoked billing permission exits the Billing workspace immediately',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );

        await tester.pumpWidget(buildApp(sessionController: sessionController));
        await tester.pumpAndSettle();

        // In Store 1, user has inventory and billing
        // Tap Billing tab if not already on it
        final billingNav = find.text('Billing');
        if (billingNav.evaluate().isNotEmpty) {
          await tester.tap(billingNav);
          await tester.pumpAndSettle();
        }

        expect(find.byType(BillingPage), findsOneWidget);

        // Revoke billing.read permission
        sessionController.updatePermissions(const {
          'inventory.read',
          'catalog.read',
        });
        await tester.pumpAndSettle();

        // BillingPage is no longer accessible
        expect(find.byType(BillingPage), findsNothing);
        expect(find.text('Billing'), findsNothing);
      },
    );
  });

  group('Billing Scanner Controller Lifecycle', () {
    testWidgets('billing retains one scanner controller across rebuilds', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [
        Bill(
          id: 'b-1',
          number: 1,
          status: BillStatus.draft,
          version: 1,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      final capturedControllers = <MobileScannerController>[];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autoSuggestEnabledProvider.overrideWithValue(false),
            billingRepositoryProvider.overrideWithValue(billingRepo),
            paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
            customerRepositoryProvider.overrideWithValue(customerRepo),
            productRepositoryProvider.overrideWithValue(productRepo),
            sessionControllerProvider.overrideWith(() => sessionController),
            billingScannerBuilderProvider.overrideWithValue((
              controller,
              analysisEnabled,
              onDetected,
            ) {
              capturedControllers.add(controller);
              return const SizedBox.shrink();
            }),
          ],
          child: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      expect(capturedControllers, isNotEmpty);
      final initialController = capturedControllers.first;

      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);
      container
          .read(billingWorkspaceControllerProvider.notifier)
          .clearHighlight();
      await tester.pump();

      expect(capturedControllers.length, greaterThan(1));
      for (final c in capturedControllers) {
        expect(identical(c, initialController), isTrue);
      }
    });

    testWidgets('review starts rejecting scanner callbacks before animation', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [
        Bill(
          id: 'b-1',
          number: 1,
          status: BillStatus.draft,
          version: 1,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      Future<void> Function(String)? capturedOnDetected;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autoSuggestEnabledProvider.overrideWithValue(false),
            billingRepositoryProvider.overrideWithValue(billingRepo),
            paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
            customerRepositoryProvider.overrideWithValue(customerRepo),
            productRepositoryProvider.overrideWithValue(productRepo),
            sessionControllerProvider.overrideWith(() => sessionController),
            billingScannerBuilderProvider.overrideWithValue((
              controller,
              analysisEnabled,
              onDetected,
            ) {
              capturedOnDetected = onDetected;
              return const SizedBox.shrink();
            }),
          ],
          child: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);

      container
          .read(billingWorkspaceControllerProvider.notifier)
          .beginBillReview();
      capturedOnDetected?.call('123456');

      expect(billingRepo.addLineCallCount, 0);
    });

    testWidgets(
      'page disposal invokes controller disposal once and requests torch-off when needed',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-1',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        final torchCompleter = Completer<void>();
        final fakeController = _FakeLifecycleScannerController(
          torchState: TorchState.on,
          torchCompleter: torchCompleter,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              autoSuggestEnabledProvider.overrideWithValue(false),
              billingRepositoryProvider.overrideWithValue(billingRepo),
              paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
              customerRepositoryProvider.overrideWithValue(customerRepo),
              productRepositoryProvider.overrideWithValue(productRepo),
              sessionControllerProvider.overrideWith(() => sessionController),
              billingScannerControllerFactoryProvider.overrideWithValue(
                ({bool autoZoom = false}) => fakeController,
              ),
              billingScannerBuilderProvider.overrideWithValue(
                (controller, analysisEnabled, onDetected) =>
                    const SizedBox.shrink(),
              ),
            ],
            child: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: Text('Gone'))),
        );
        // Unmount triggered dispose: toggleTorch is in-flight, dispose must NOT have run yet
        await tester.pump();

        expect(fakeController.toggleTorchCallCount, 1);
        expect(fakeController.disposeCallCount, 0);
        expect(fakeController.disposedWhileTorchPending, isFalse);

        // When toggle completes, dispose executes sequentially
        torchCompleter.complete();
        await tester.pumpAndSettle();

        expect(fakeController.disposeCallCount, 1);
        expect(fakeController.disposedWhileTorchPending, isFalse);
      },
    );

    testWidgets(
      'torch button reactively reflects torch state changes and handles errors cleanly',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-torch-test',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        final fakeController = _FakeLifecycleScannerController(
          torchState: TorchState.off,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              autoSuggestEnabledProvider.overrideWithValue(false),
              billingRepositoryProvider.overrideWithValue(billingRepo),
              paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
              customerRepositoryProvider.overrideWithValue(customerRepo),
              productRepositoryProvider.overrideWithValue(productRepo),
              sessionControllerProvider.overrideWith(() => sessionController),
              billingScannerControllerFactoryProvider.overrideWithValue(
                ({bool autoZoom = false}) => fakeController,
              ),
              billingScannerBuilderProvider.overrideWithValue(
                (controller, analysisEnabled, onDetected) =>
                    const SizedBox.shrink(),
              ),
            ],
            child: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Initial torch is off: icon is flash_off and color is white
        expect(find.byKey(billingHeaderTorchKey), findsOneWidget);
        var icon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(billingHeaderTorchKey),
            matching: find.byType(Icon),
          ),
        );
        expect(icon.icon, Icons.flash_off);
        expect(icon.color, Colors.white);

        // 2. Pressing torch turns it on: the header reacts with its warm status accent.
        await tester.tap(find.byKey(billingHeaderTorchKey));
        await tester.pumpAndSettle();

        expect(fakeController.toggleTorchCallCount, 1);
        icon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(billingHeaderTorchKey),
            matching: find.byType(Icon),
          ),
        );
        expect(icon.icon, Icons.flash_on);
        expect(icon.color, const Color(0xFFFFCC66));

        // 3. External controller torchState change reactively updates header
        fakeController.setTorchState(TorchState.off);
        await tester.pumpAndSettle();

        icon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(billingHeaderTorchKey),
            matching: find.byType(Icon),
          ),
        );
        expect(icon.icon, Icons.flash_off);
      },
    );

    testWidgets('torch toggle error displays a SnackBar and does not crash', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [
        Bill(
          id: 'b-torch-err',
          number: 1,
          status: BillStatus.draft,
          version: 1,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      final fakeController = _FakeLifecycleScannerController(
        throwOnToggle: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autoSuggestEnabledProvider.overrideWithValue(false),
            billingRepositoryProvider.overrideWithValue(billingRepo),
            paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
            customerRepositoryProvider.overrideWithValue(customerRepo),
            productRepositoryProvider.overrideWithValue(productRepo),
            sessionControllerProvider.overrideWith(() => sessionController),
            billingScannerControllerFactoryProvider.overrideWithValue(
              ({bool autoZoom = false}) => fakeController,
            ),
            billingScannerBuilderProvider.overrideWithValue(
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(billingHeaderTorchKey));
      await tester.pumpAndSettle();

      expect(fakeController.toggleTorchCallCount, 1);
      expect(
        find.textContaining(
          'Flashlight could not be toggled: Exception: Hardware failure',
        ),
        findsOneWidget,
      );
    });

    testWidgets('torch toggle button is disabled when camera is unavailable', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [
        Bill(
          id: 'b-cam-unavail',
          number: 1,
          status: BillStatus.draft,
          version: 1,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      final fakeController = _FakeLifecycleScannerController();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            autoSuggestEnabledProvider.overrideWithValue(false),
            billingRepositoryProvider.overrideWithValue(billingRepo),
            paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
            customerRepositoryProvider.overrideWithValue(customerRepo),
            productRepositoryProvider.overrideWithValue(productRepo),
            sessionControllerProvider.overrideWith(() => sessionController),
            billingScannerControllerFactoryProvider.overrideWithValue(
              ({bool autoZoom = false}) => fakeController,
            ),
            billingScannerBuilderProvider.overrideWithValue(
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);

      // Mark camera unavailable
      container
          .read(billingWorkspaceControllerProvider.notifier)
          .setCameraAvailable(false);
      await tester.pumpAndSettle();

      // IconButton has null onPressed
      final iconButton = tester.widget<IconButton>(
        find.byKey(billingHeaderTorchKey),
      );
      expect(iconButton.onPressed, isNull);

      // Tapping does nothing
      await tester.tap(find.byKey(billingHeaderTorchKey));
      await tester.pump();
      expect(fakeController.toggleTorchCallCount, 0);
    });

    test('billingScannerBuilderProvider disables detection feedback in BarcodeScannerView to prevent duplicate feedback', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final builder = container.read(billingScannerBuilderProvider);
      final widget = builder(MobileScannerController(), true, (_) async {});

      expect(widget, isA<BarcodeScannerView>());
      final scannerView = widget as BarcodeScannerView;
      expect(scannerView.enableFeedback, isFalse);
      expect(scannerView.cameraFirst, isTrue);
    });
  });

  group('Child-Flow Pause and Return Lifecycle', () {
    testWidgets('product search opened while scanning returns to scanning', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [
        Bill(
          id: 'b-search',
          number: 1,
          status: BillStatus.draft,
          version: 1,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);

      var wsState = container.read(billingWorkspaceControllerProvider);
      expect(wsState.drawerState, BillingDrawerState.collapsed);

      await tester.tap(find.byKey(searchBillingProductKey));
      await tester.pumpAndSettle();
      expect(find.byKey(billingProductSearchInputKey), findsOneWidget);

      Navigator.of(tester.element(find.byKey(billingProductSearchInputKey)))
          .pop();
      await tester.pumpAndSettle();

      wsState = container.read(billingWorkspaceControllerProvider);
      expect(wsState.drawerState, BillingDrawerState.collapsed);
      expect(wsState.scannerStatus, ScannerStatus.ready);
      expect(
        wsState.scannerPauseReasons,
        isNot(contains(ScannerPauseReason.sheetOpen)),
      );
      expect(
        wsState.scannerPauseReasons,
        isNot(contains(ScannerPauseReason.billExpanded)),
      );
    });

    testWidgets('product search opened from review returns to review', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [
        Bill(
          id: 'b-search',
          number: 1,
          status: BillStatus.draft,
          version: 1,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        ),
      ];

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);

      container
          .read(billingWorkspaceControllerProvider.notifier)
          .beginBillReview();
      await tester.pumpAndSettle();
      expect(
        container.read(billingWorkspaceControllerProvider).drawerState,
        BillingDrawerState.expanded,
      );

      await tester.tap(find.byKey(searchBillingProductKey));
      await tester.pumpAndSettle();
      expect(find.byKey(billingProductSearchInputKey), findsOneWidget);

      Navigator.of(tester.element(find.byKey(billingProductSearchInputKey)))
          .pop();
      await tester.pumpAndSettle();

      final wsState = container.read(billingWorkspaceControllerProvider);
      expect(wsState.drawerState, BillingDrawerState.expanded);
      expect(wsState.scannerPauseReasons, {ScannerPauseReason.billExpanded});
    });

    testWidgets(
      'backgrounding with product search open does not add billExpanded',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-search',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);

        await tester.tap(find.byKey(searchBillingProductKey));
        await tester.pumpAndSettle();
        expect(find.byKey(billingProductSearchInputKey), findsOneWidget);

        final refreshGate = billingRepo.refreshGate = Completer<void>();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        var wsState = container.read(billingWorkspaceControllerProvider);
        expect(wsState.drawerState, BillingDrawerState.collapsed);
        expect(
          wsState.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.sheetOpen)),
        );
        expect(
          wsState.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.billExpanded)),
        );

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(billingProductSearchInputKey), findsNothing);

        refreshGate.complete();
        billingRepo.refreshGate = null;
        await tester.pumpAndSettle();

        wsState = container.read(billingWorkspaceControllerProvider);
        expect(wsState.scannerStatus, ScannerStatus.ready);
        expect(
          wsState.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.sheetOpen)),
        );
        expect(
          wsState.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.billExpanded)),
        );
      },
    );

    testWidgets('checkout opened while scanning returns to scanning', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      final bill = Bill(
        id: 'b-checkout-final',
        number: 12,
        status: BillStatus.draft,
        version: 1,
        lines: [
          BillLine(
            id: 'l-1',
            billId: 'b-checkout-final',
            productId: 'p-1',
            productName: 'Milk',
            sellingOptionId: 'o-1',
            sellingOptionLabel: 'pack',
            sellingOptionKind: SellingOptionKind.fixed,
            productBaseUnit: BaseUnit.piece,
            baseUnitsPerInputUnit: 1,
            baseQuantity: 1,
            unitPricePaise: 3000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 3000,
            createdAt: DateTime.utc(2026, 10, 1),
          ),
        ],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      billingRepo.store1Drafts = [bill];

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      final element = tester.element(find.byType(BillingPage));
      final container = ProviderScope.containerOf(element);

      // Tap Pay button
      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();

      var wsState = container.read(billingWorkspaceControllerProvider);
      expect(
        wsState.scannerPauseReasons,
        contains(ScannerPauseReason.checkoutOpen),
      );

      // Dismiss checkout sheet
      Navigator.of(tester.element(find.byKey(checkoutSheetKey))).pop();
      await tester.pumpAndSettle();

      wsState = container.read(billingWorkspaceControllerProvider);
      expect(
        wsState.scannerPauseReasons.contains(ScannerPauseReason.checkoutOpen),
        isFalse,
      );
      expect(wsState.drawerState, BillingDrawerState.collapsed);
      expect(wsState.scannerStatus, ScannerStatus.ready);
      expect(
        wsState.scannerPauseReasons,
        isNot(contains(ScannerPauseReason.billExpanded)),
      );
    });

    testWidgets(
      'child route error releases only its own pause reason and leaves backgrounded or billExpanded intact',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [
          Bill(
            id: 'b-error-test',
            number: 1,
            status: BillStatus.draft,
            version: 1,
            lines: const [],
            createdAt: DateTime.utc(2026, 10, 1),
            updatedAt: DateTime.utc(2026, 10, 1),
          ),
        ];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);

        // Put workspace in billExpanded and backgrounded state
        container
            .read(billingWorkspaceControllerProvider.notifier)
            .beginBillReview();
        container
            .read(billingWorkspaceControllerProvider.notifier)
            .pauseScanner(ScannerPauseReason.backgrounded);

        var wsState = container.read(billingWorkspaceControllerProvider);
        expect(
          wsState.scannerPauseReasons,
          contains(ScannerPauseReason.billExpanded),
        );
        expect(
          wsState.scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
        );

        // Now acquire sheetOpen and simulate route error release
        container
            .read(billingWorkspaceControllerProvider.notifier)
            .pauseScanner(ScannerPauseReason.sheetOpen);
        wsState = container.read(billingWorkspaceControllerProvider);
        expect(
          wsState.scannerPauseReasons,
          contains(ScannerPauseReason.sheetOpen),
        );

        // On error completion, only sheetOpen is resumed
        container
            .read(billingWorkspaceControllerProvider.notifier)
            .resumeScanner(ScannerPauseReason.sheetOpen);

        wsState = container.read(billingWorkspaceControllerProvider);
        expect(
          wsState.scannerPauseReasons.contains(ScannerPauseReason.sheetOpen),
          isFalse,
        );
        expect(
          wsState.scannerPauseReasons,
          contains(ScannerPauseReason.billExpanded),
        );
        expect(
          wsState.scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
        );
      },
    );

    testWidgets(
      'checking out final draft keeps scanning paused until replacement draft is active',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        final bill = Bill(
          id: 'b-only-draft',
          number: 5,
          status: BillStatus.draft,
          version: 1,
          lines: [
            BillLine(
              id: 'l-1',
              billId: 'b-only-draft',
              productId: 'p-1',
              productName: 'Soap',
              sellingOptionId: 'o-1',
              sellingOptionLabel: 'piece',
              sellingOptionKind: SellingOptionKind.fixed,
              productBaseUnit: BaseUnit.piece,
              baseUnitsPerInputUnit: 1,
              baseQuantity: 1,
              unitPricePaise: 2000,
              pricedBaseQuantity: 1,
              lineTotalPaise: 2000,
              createdAt: DateTime.utc(2026, 10, 1),
            ),
          ],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
        );
        billingRepo.store1Drafts = [bill];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        final element = tester.element(find.byType(BillingPage));
        final container = ProviderScope.containerOf(element);

        // Open checkout
        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        // While checkout sheet is open, checkoutOpen pause reason is active
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          contains(ScannerPauseReason.checkoutOpen),
        );

        // Select cash and submit
        await tester.tap(find.byKey(payByCashKey));
        await tester.pumpAndSettle();

        final cashField = find.byKey(cashTenderInputKey);
        if (cashField.evaluate().isNotEmpty) {
          await tester.enterText(cashField, '20');
        }
        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        // Success view is visible
        expect(find.byType(CheckoutSuccessView), findsOneWidget);
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          contains(ScannerPauseReason.checkoutOpen),
        );

        // Tap Done Next Bill
        await tester.tap(find.byKey(doneNextBillKey));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        // Checkout sheet is closed
        expect(find.byKey(checkoutSheetKey), findsNothing);

        // Replacement draft is selected and active
        final wsState = container.read(billingWorkspaceControllerProvider);
        expect(wsState.drafts.isNotEmpty, isTrue);
        expect(wsState.activeBill, isNotNull);
        expect(
          wsState.scannerPauseReasons.contains(ScannerPauseReason.checkoutOpen),
          isFalse,
        );
      },
    );
  });

  group('Billing Native Camera Lifecycle', () {
    Bill cameraTestBill() => Bill(
      id: 'b-camera-lifecycle',
      number: 1,
      status: BillStatus.draft,
      version: 1,
      lines: const [],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );

    testWidgets('pause stops external mobile scanner once', (tester) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [cameraTestBill()];
      final lifecycle = _FakeCameraLifecycle();

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
          cameraLifecycle: lifecycle,
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();

      expect(lifecycle.actions, ['stop']);
      expect(lifecycle.active, isFalse);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      expect(
        container.read(billingWorkspaceControllerProvider).scannerPauseReasons,
        contains(ScannerPauseReason.backgrounded),
      );
    });

    testWidgets('resume waits for refresh before starting camera', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [cameraTestBill()];
      final lifecycle = _FakeCameraLifecycle();

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
          cameraLifecycle: lifecycle,
        ),
      );
      await tester.pumpAndSettle();
      final initialRefreshCount = billingRepo.refreshCallCount;

      final refreshGate = billingRepo.refreshGate = Completer<void>();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(lifecycle.actions, ['stop']);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(billingRepo.refreshCallCount, greaterThan(initialRefreshCount));
      expect(lifecycle.actions, [
        'stop',
      ], reason: 'the camera must not start before the refresh completes');

      refreshGate.complete();
      billingRepo.refreshGate = null;
      await tester.pumpAndSettle();

      expect(lifecycle.actions, ['stop', 'start']);
      expect(lifecycle.active, isTrue);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      expect(
        container.read(billingWorkspaceControllerProvider).scannerPauseReasons,
        isNot(contains(ScannerPauseReason.backgrounded)),
      );
    });

    for (final scenario in ['returns false', 'throws']) {
      testWidgets('resume starts camera when refresh $scenario', (
        tester,
      ) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [cameraTestBill()];
        final lifecycle = _FakeCameraLifecycle();
        final startBegun = Completer<void>();
        final startGate = Completer<void>();
        lifecycle.startBegun = startBegun;
        lifecycle.startGate = startGate;

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            cameraLifecycle: lifecycle,
            acknowledgeDisclosure: true,
            extraOverrides: [
              if (scenario == 'throws')
                billingWorkspaceControllerProvider.overrideWith(
                  _ThrowingRefreshBillingController.new,
                ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        if (scenario == 'returns false') {
          billingRepo.refreshError = StateError('refresh unavailable');
        }

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
        );
        expect(lifecycle.actions, ['stop']);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        // The camera start is held open so the lease release can be observed
        // separately from the activation attempt.
        for (var frame = 0; frame < 3; frame++) {
          await tester.pump();
        }

        expect(
          startBegun.isCompleted,
          isTrue,
          reason: 'camera activation is attempted even when refresh fails',
        );
        expect(lifecycle.actions, ['stop', 'start']);
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
          reason: 'the background lease releases only after activation',
        );

        startGate.complete();
        await tester.pumpAndSettle();

        final state = container.read(billingWorkspaceControllerProvider);
        expect(lifecycle.actions, ['stop', 'start']);
        expect(lifecycle.active, isTrue);
        expect(
          state.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.backgrounded)),
        );
        expect(state.scannerStatus, ScannerStatus.ready);
        expect(find.byKey(billingCameraFailureKey), findsNothing);
      });
    }

    testWidgets(
      'camera activation failure keeps background pause and recovery action',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [cameraTestBill()];
        final lifecycle = _FakeCameraLifecycle()..failNextStart = true;

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            cameraLifecycle: lifecycle,
            acknowledgeDisclosure: true,
          ),
        );
        await tester.pumpAndSettle();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(lifecycle.actions, ['stop', 'start']);
        expect(lifecycle.active, isFalse);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        final state = container.read(billingWorkspaceControllerProvider);
        expect(
          state.scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
          reason: 'a failed activation must not strand the camera unpaused',
        );
        expect(state.cameraFailure?.kind, CameraFailureKind.restartFailed);
        expect(find.byKey(billingCameraFailureKey), findsOneWidget);
        expect(find.byKey(billingCameraFailureActionKey), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
      },
    );

    testWidgets('successful manual retry releases the background pause lease', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [cameraTestBill()];
      final lifecycle = _FakeCameraLifecycle()..failNextStart = true;

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
          cameraLifecycle: lifecycle,
          acknowledgeDisclosure: true,
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(billingCameraFailureActionKey));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      final state = container.read(billingWorkspaceControllerProvider);
      expect(lifecycle.active, isTrue);
      expect(state.cameraFailure, isNull);
      expect(
        state.scannerPauseReasons,
        isNot(contains(ScannerPauseReason.backgrounded)),
        reason: 'a verified retry must release the lease from failed resume',
      );
      expect(state.scannerStatus, ScannerStatus.ready);
    });

    testWidgets(
      'resume in single-camera mode does not activate the unused mobile scanner',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [cameraTestBill()];
        final lifecycle = _FakeCameraLifecycle();
        const singleCameraKey = ValueKey('single-camera-scanner');

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            cameraLifecycle: lifecycle,
            acknowledgeDisclosure: true,
            singleCameraScannerEnabled: true,
            extraOverrides: [
              suggestionsEnabledProvider.overrideWithValue(true),
              billingSingleCameraScannerBuilderProvider.overrideWithValue(
                (
                  controller,
                  analysisEnabled,
                  onDetected,
                  onObjectSteady,
                  onCameraFailure,
                ) => const SizedBox(key: singleCameraKey),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(singleCameraKey), findsOneWidget);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(
          lifecycle.actions,
          isEmpty,
          reason: 'the single-camera scanner owns the only camera lifecycle',
        );
        expect(find.byKey(singleCameraKey), findsOneWidget);
      },
    );

    testWidgets(
      'single-camera denial stays visible until that scanner reports ready',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [cameraTestBill()];
        final lifecycle = _FakeCameraLifecycle();
        const singleCameraKey = ValueKey('recovering-single-camera');
        CameraFailureSink? singleCameraFailureSink;

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            cameraLifecycle: lifecycle,
            acknowledgeDisclosure: true,
            singleCameraScannerEnabled: true,
            extraOverrides: [
              suggestionsEnabledProvider.overrideWithValue(true),
              billingSingleCameraScannerBuilderProvider.overrideWithValue((
                controller,
                analysisEnabled,
                onDetected,
                onObjectSteady,
                onCameraFailure,
              ) {
                singleCameraFailureSink = onCameraFailure;
                return const SizedBox(key: singleCameraKey);
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();

        final scannerElement = tester.element(find.byKey(singleCameraKey));

        singleCameraFailureSink!(
          const CameraFailure(CameraFailureKind.permissionDenied),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(billingCameraFailureKey), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
        expect(
          find.byKey(singleCameraKey),
          findsOneWidget,
          reason: 'the scanner must stay mounted so it can verify recovery',
        );
        expect(
          tester.element(find.byKey(singleCameraKey)),
          same(scannerElement),
          reason: 'showing the denial overlay must not recreate the scanner',
        );

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        var state = container.read(billingWorkspaceControllerProvider);
        expect(state.cameraFailure?.kind, CameraFailureKind.permissionDenied);
        expect(
          state.scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
          reason: 'the lease stays held until this camera confirms readiness',
        );
        expect(find.text('Open settings'), findsOneWidget);

        singleCameraFailureSink!(null);
        await tester.pumpAndSettle();

        state = container.read(billingWorkspaceControllerProvider);
        expect(state.cameraFailure, isNull);
        expect(
          state.scannerPauseReasons,
          isNot(contains(ScannerPauseReason.backgrounded)),
        );
        expect(find.byKey(billingCameraFailureKey), findsNothing);
        expect(find.byKey(singleCameraKey), findsOneWidget);
        expect(
          tester.element(find.byKey(singleCameraKey)),
          same(scannerElement),
          reason: 'removing the denial overlay must not recreate the scanner',
        );
      },
    );

    testWidgets(
      'single-camera readiness waits for the resume refresh before releasing the lease',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [cameraTestBill()];
        CameraFailureSink? singleCameraFailureSink;

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            acknowledgeDisclosure: true,
            singleCameraScannerEnabled: true,
            extraOverrides: [
              suggestionsEnabledProvider.overrideWithValue(true),
              billingSingleCameraScannerBuilderProvider.overrideWithValue((
                controller,
                analysisEnabled,
                onDetected,
                onObjectSteady,
                onCameraFailure,
              ) {
                singleCameraFailureSink = onCameraFailure;
                return const SizedBox(key: ValueKey('readiness-camera'));
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();

        singleCameraFailureSink!(
          const CameraFailure(CameraFailureKind.permissionDenied),
        );
        await tester.pump();

        final refreshGate = billingRepo.refreshGate = Completer<void>();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        singleCameraFailureSink!(null);
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          contains(ScannerPauseReason.backgrounded),
          reason: 'camera readiness alone cannot bypass the pending refresh',
        );

        refreshGate.complete();
        billingRepo.refreshGate = null;
        await tester.pumpAndSettle();

        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          isNot(contains(ScannerPauseReason.backgrounded)),
        );
      },
    );

    testWidgets('restart failure keeps scanner paused', (tester) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [cameraTestBill()];
      final lifecycle = _FakeCameraLifecycle()..failNextStart = true;

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
          cameraLifecycle: lifecycle,
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(lifecycle.actions, ['stop', 'start']);
      expect(lifecycle.active, isFalse);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      expect(
        container.read(billingWorkspaceControllerProvider).scannerPauseReasons,
        contains(ScannerPauseReason.backgrounded),
      );
    });

    testWidgets(
      'five rapid pause resume cycles finish active without duplicate transitions',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [cameraTestBill()];
        final lifecycle = _FakeCameraLifecycle();

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            cameraLifecycle: lifecycle,
          ),
        );
        await tester.pumpAndSettle();

        final refreshGate = billingRepo.refreshGate = Completer<void>();
        for (var cycle = 0; cycle < 5; cycle++) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          await tester.pump();
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
        }

        expect(lifecycle.actions, [
          'stop',
        ], reason: 'repeated background events coalesce into one stop');

        refreshGate.complete();
        billingRepo.refreshGate = null;
        await tester.pumpAndSettle();

        expect(lifecycle.actions, ['stop', 'start']);
        expect(lifecycle.active, isTrue);
        for (var index = 1; index < lifecycle.actions.length; index++) {
          expect(
            lifecycle.actions[index],
            isNot(lifecycle.actions[index - 1]),
            reason: 'duplicate adjacent camera transition',
          );
        }
        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .scannerPauseReasons,
          isNot(contains(ScannerPauseReason.backgrounded)),
        );
      },
    );
  });

  group('Billing Entry Sync Coordination', () {
    testWidgets(
      'entering Billing schedules one billingEntry refresh and coalesces with a concurrent check',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );

        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await db.customSelect('SELECT 1').get();

        final repo = _LifecycleSyncRepo()
          ..manifest = _lifecycleManifest()
          ..manifestGate = Completer<void>()
          ..manifestRequested = Completer<void>()
          ..catalog = ((_) => _lifecycleCatalog())
          ..stock = ((_) => _lifecycleStock())
          ..embeddings = ((_) => _lifecycleEmbeddings());

        final container = ProviderContainer(
          overrides: [
            autoSuggestEnabledProvider.overrideWithValue(false),
            billingRepositoryProvider.overrideWithValue(billingRepo),
            paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
            customerRepositoryProvider.overrideWithValue(customerRepo),
            productRepositoryProvider.overrideWithValue(productRepo),
            billingCatalogReaderProvider.overrideWithValue(productRepo),
            sessionControllerProvider.overrideWith(() => sessionController),
            billingScannerBuilderProvider.overrideWithValue(
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
            ),
            appDatabaseProvider.overrideWithValue(db),
            syncRepositoryProvider.overrideWithValue(repo),
          ],
        );
        addTearDown(container.dispose);
        // The selected store must exist before the entry check runs, so the
        // page's post-frame callback has a store to refresh.
        container.read(selectedStoreIdProvider.notifier).setStoreId('s-1');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pump();

        // Entering Billing asked the coordinator to check the manifest.
        await repo.manifestRequested!.future;
        expect(repo.manifestCalls, 1);

        // A concurrent startup check while the refresh is in flight coalesces
        // into the same request instead of starting a second one.
        final concurrent = container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);
        await tester.pump();
        expect(
          repo.manifestCalls,
          1,
          reason: 'the in-flight refresh was reused',
        );

        repo.manifestGate!.complete();
        await concurrent;
        await tester.pumpAndSettle();

        expect(repo.manifestCalls, 1);
        expect(container.read(syncControllerProvider).isRefreshing, isFalse);
      },
    );
  });

  group('Scanner focus recovery', () {
    Bill focusTestBill() => Bill(
      id: 'b-focus',
      number: 1,
      status: BillStatus.draft,
      version: 1,
      lines: const [],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );

    testWidgets('product search returns focus to the Search control', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [focusTestBill()];

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );
      await tester.pumpAndSettle();

      final searchFinder = find.byKey(searchBillingProductKey);
      final searchFocus = focusNodeInside(tester, searchFinder);
      searchFocus.requestFocus();
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, same(searchFocus));

      await tester.tap(searchFinder);
      await tester.pumpAndSettle();
      expect(find.byKey(billingProductSearchInputKey), findsOneWidget);

      Navigator.of(tester.element(find.byKey(billingProductSearchInputKey)))
          .pop();
      await tester.pumpAndSettle();

      expect(
        find.byKey(billingProductSearchInputKey),
        findsNothing,
        reason: 'the search route closed',
      );
      expect(
        FocusManager.instance.primaryFocus,
        same(searchFocus),
        reason: 'focus returns to the control that opened the route',
      );
    });

    testWidgets(
      'closing a paused route does not steal focus from a newer route',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [focusTestBill()];

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        // Compute the workspace's route before opening anything else.
        final workspaceRoute = ModalRoute.of(
          tester.element(find.byType(BillingPage)),
        );
        expect(workspaceRoute, isNotNull);

        await tester.tap(find.byKey(searchBillingProductKey));
        await tester.pumpAndSettle();
        final searchRoute = ModalRoute.of(
          tester.element(find.byKey(billingProductSearchInputKey)),
        );
        expect(searchRoute, isNotNull);
        expect(searchRoute, isNot(workspaceRoute));

        // A newer route opens above the search sheet.
        final navigator = Navigator.of(
          tester.element(find.byType(BillingPage)),
        );
        final newerRoute = MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('newer route')),
        );
        final pushed = navigator.push<void>(newerRoute);
        await tester.pumpAndSettle();
        expect(find.text('newer route'), findsOneWidget);
        final newerFocus = FocusManager.instance.primaryFocus;
        expect(newerFocus, isNotNull);

        // The search sheet closes while the newer route still owns the screen.
        navigator.removeRoute(searchRoute!);
        await tester.pumpAndSettle();

        expect(find.text('newer route'), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus,
          same(newerFocus),
          reason: 'a newer route keeps focus when the paused route closes',
        );

        navigator.pop();
        await pushed;
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'returning from camera Settings falls back to the Billing scanner pane',
      (tester) async {
        final sessionController = _LifecycleSessionController(
          session: SessionReady(
            user: user,
            selectedStore: store1,
            allStores: [store1, store2],
          ),
        );
        billingRepo.store1Drafts = [focusTestBill()];
        final lifecycle = _FakeCameraLifecycle();
        var settingsOpens = 0;

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
            cameraLifecycle: lifecycle,
            settingsOpener: () async => settingsOpens++,
            acknowledgeDisclosure: true,
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        container
            .read(billingWorkspaceControllerProvider.notifier)
            .reportCameraFailure(
              const CameraFailure(CameraFailureKind.permissionDenied),
            );
        await tester.pumpAndSettle();
        expect(find.text('Open settings'), findsOneWidget);

        await tester.tap(find.text('Open settings'));
        await tester.pumpAndSettle();
        expect(settingsOpens, 1);

        // The cashier returns from Android Settings: refresh and camera start
        // succeed, the denial clears, and the failure panel disappears.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(
          container.read(billingWorkspaceControllerProvider).cameraFailure,
          isNull,
        );
        expect(find.text('Open settings'), findsNothing);

        final paneFocus = tester
            .widget<Focus>(
              find
                  .descendant(
                    of: find.byKey(billingScannerPaneKey),
                    matching: find.byType(Focus),
                  )
                  .first,
            )
            .focusNode;
        expect(paneFocus, isNotNull);
        expect(
          FocusManager.instance.primaryFocus,
          same(paneFocus),
          reason: 'focus falls back to the Billing scanner pane',
        );
      },
    );

    testWidgets('successful Settings resume clears permission denial', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [focusTestBill()];
      // The production coordinator does not echo a failure it never published,
      // so a denial reported by the scanner view stays until resume recovery.
      final lifecycle = _FakeCameraLifecycle()..publishClearOnSuccess = false;
      var settingsOpens = 0;

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
          cameraLifecycle: lifecycle,
          settingsOpener: () async => settingsOpens++,
          acknowledgeDisclosure: true,
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      container
          .read(billingWorkspaceControllerProvider.notifier)
          .reportCameraFailure(
            const CameraFailure(CameraFailureKind.permissionDenied),
          );
      await tester.pumpAndSettle();
      expect(find.text('Open settings'), findsOneWidget);

      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(settingsOpens, 1);
      expect(
        container.read(billingWorkspaceControllerProvider).cameraFailure?.kind,
        CameraFailureKind.permissionDenied,
        reason: 'the denial stays until resume verifies the camera',
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(lifecycle.actions, ['stop', 'start']);
      expect(lifecycle.active, isTrue);
      expect(
        container.read(billingWorkspaceControllerProvider).cameraFailure,
        isNull,
      );
      expect(find.text('Open settings'), findsNothing);
    });

    testWidgets('failed Settings resume keeps permission denial', (
      tester,
    ) async {
      final sessionController = _LifecycleSessionController(
        session: SessionReady(
          user: user,
          selectedStore: store1,
          allStores: [store1, store2],
        ),
      );
      billingRepo.store1Drafts = [focusTestBill()];
      final lifecycle = _FakeCameraLifecycle()
        ..publishClearOnSuccess = false
        ..failNextStart = true;
      var settingsOpens = 0;

      await tester.pumpWidget(
        buildApp(
          sessionController: sessionController,
          home: const MaterialApp(home: Scaffold(body: BillingPage())),
          cameraLifecycle: lifecycle,
          settingsOpener: () async => settingsOpens++,
          acknowledgeDisclosure: true,
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      container
          .read(billingWorkspaceControllerProvider.notifier)
          .reportCameraFailure(
            const CameraFailure(CameraFailureKind.permissionDenied),
          );
      await tester.pumpAndSettle();
      expect(find.text('Open settings'), findsOneWidget);

      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(settingsOpens, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(lifecycle.actions, ['stop', 'start']);
      expect(lifecycle.active, isFalse);
      expect(
        container.read(billingWorkspaceControllerProvider).cameraFailure?.kind,
        CameraFailureKind.permissionDenied,
      );
      expect(find.text('Open settings'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });
  });
}
