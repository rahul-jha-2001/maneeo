import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/all_bills_sheet.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/core/models/quantity.dart';

class _LifecycleTestBillingRepo implements BillingRepository {
  List<Bill> store1Drafts = [];
  List<Bill> store2Drafts = [];
  String currentStoreId = 's-1';
  int addLineCallCount = 0;

  List<Bill> get activeDrafts =>
      currentStoreId == 's-1' ? store1Drafts : store2Drafts;

  int refreshCallCount = 0;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    refreshCallCount++;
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLifecycleScannerController extends MobileScannerController {
  _FakeLifecycleScannerController({TorchState torchState = TorchState.off}) {
    value = value.copyWith(torchState: torchState);
  }

  int disposeCallCount = 0;
  int toggleTorchCallCount = 0;

  @override
  Future<void> toggleTorch() async {
    toggleTorchCallCount++;
  }

  @override
  Future<void> dispose() async {
    disposeCallCount++;
    return super.dispose();
  }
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

class _LifecycleProductRepo implements ProductRepository {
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

  Widget buildApp({
    required _LifecycleSessionController sessionController,
    Widget home = const UnknownApp(),
  }) {
    return ProviderScope(
      overrides: [
        billingRepositoryProvider.overrideWithValue(billingRepo),
        paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
        customerRepositoryProvider.overrideWithValue(customerRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        sessionControllerProvider.overrideWith(() => sessionController),
        billingScannerBuilderProvider.overrideWithValue(
          (controller, analysisEnabled, onDetected) => const SizedBox.shrink(),
        ),
      ],
      child: home,
    );
  }

  group('Billing App Lifecycle (Background / Resume)', () {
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

      ValueChanged<String>? capturedOnDetected;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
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

        final fakeController = _FakeLifecycleScannerController(
          torchState: TorchState.on,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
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
        await tester.pumpAndSettle();

        expect(fakeController.toggleTorchCallCount, 1);
        expect(fakeController.disposeCallCount, 1);
      },
    );
  });
}
