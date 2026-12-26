import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maneeo/l10n/app_localizations_en.dart';
import 'package:maneeo/app.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/application/billing_workspace_controller.dart';
import 'package:maneeo/features/billing/application/billing_workspace_state.dart';
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/billing/presentation/billing_page.dart';
import 'package:maneeo/features/billing/presentation/checkout/payment_selection_view.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_bill_drawer.dart';
import 'package:maneeo/features/billing/presentation/workspace/unknown_barcode_sheet.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/presentation/inventory_page.dart';
import 'package:maneeo/features/scanner/application/camera_failure.dart';
import 'package:maneeo/features/scanner/application/camera_lifecycle_coordinator.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/scanner/presentation/camera_disclosure_gate.dart';

class _MemoryCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  _MemoryCameraDisclosurePreferences({this.acknowledged = false});

  bool acknowledged;

  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => acknowledged;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {
    acknowledged = true;
  }
}

class _RetryCameraLifecycle implements CameraLifecycle {
  CameraFailureSink? onFailure;
  int retryCalls = 0;
  int setActiveCalls = 0;
  bool active = false;

  @override
  Future<bool> setActive(bool nextActive) async {
    setActiveCalls++;
    if (nextActive) {
      active = true;
      onFailure?.call(null);
      return true;
    }
    active = false;
    return false;
  }

  @override
  Future<bool> retry() async {
    retryCalls++;
    active = true;
    onFailure?.call(null);
    return true;
  }

  @override
  Future<void> dispose() async {
    active = false;
  }
}

class _PermissionsBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  List<Bill> drafts = [];

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    return BillPage(items: drafts, nextCursor: null);
  }

  @override
  Future<Bill?> getById(String billId) async {
    return drafts.where((b) => b.id == billId).firstOrNull;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PermissionsProfileRepo implements PaymentProfileRepository {
  StorePaymentProfile profile = const StorePaymentProfile(
    version: 1,
    upiVpa: null,
    upiPayeeName: null,
  );

  @override
  Future<StorePaymentProfile> getProfile() async => profile;

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async {
    profile = StorePaymentProfile(
      version: expectedVersion + 1,
      upiVpa: upiVpa,
      upiPayeeName: upiPayeeName,
    );
    return profile;
  }
}

class _PermissionsCustomerRepo implements CustomerRepository {
  @override
  Future<Customer?> lookupByPhone(String e164Phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PermissionsProductRepo
    implements ProductRepository, BillingCatalogReader {
  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<List<Product>> search(String query) async => const [];

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async =>
      const UnknownBarcodeResolution();

  @override
  Stream<List<Product>> watchProducts({String query = ''}) =>
      Stream.value(const []);

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PermissionsSessionController extends SessionController {
  _PermissionsSessionController({required this.session});

  SessionState session;
  int bootstrapCallCount = 0;
  SessionState? nextBootstrapSession;

  @override
  SessionState build() => session;

  @override
  Future<void> bootstrap() async {
    bootstrapCallCount++;
    if (nextBootstrapSession != null) {
      state = nextBootstrapSession!;
    }
  }

  void updateSession(SessionState newSession) {
    state = newSession;
  }
}

void main() {
  late _PermissionsBillingRepo billingRepo;
  late _PermissionsProfileRepo profileRepo;
  late _PermissionsCustomerRepo customerRepo;
  late _PermissionsProductRepo productRepo;

  final user = UserProfile(
    id: 'u-1',
    firebaseUid: 'fb-1',
    phoneNumber: '+919876543210',
    displayName: 'Test User',
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  setUp(() {
    billingRepo = _PermissionsBillingRepo();
    profileRepo = _PermissionsProfileRepo();
    customerRepo = _PermissionsCustomerRepo();
    productRepo = _PermissionsProductRepo();
  });

  Bill makeBill({int totalPaise = 1000}) {
    return Bill(
      id: 'b-1',
      number: 1,
      status: BillStatus.draft,
      version: 1,
      lines: [
        BillLine(
          id: 'l-1',
          billId: 'b-1',
          productId: 'p-1',
          productName: 'Soap',
          sellingOptionId: 'opt-1',
          sellingOptionLabel: 'piece',
          sellingOptionKind: SellingOptionKind.fixed,
          productBaseUnit: BaseUnit.piece,
          baseUnitsPerInputUnit: 1,
          baseQuantity: 1,
          unitPricePaise: totalPaise,
          pricedBaseQuantity: 1,
          lineTotalPaise: totalPaise,
          createdAt: DateTime.utc(2026, 10, 1),
        ),
      ],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
  }

  StoreMembershipSummary makeCameraStore() {
    return StoreMembershipSummary(
      storeId: 's-camera',
      storeName: 'Camera Store',
      isOwner: true,
      roles: const {'owner'},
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
  }

  Widget buildApp({
    required _PermissionsSessionController sessionController,
    Widget? home,
    BillingScannerBuilder? scannerBuilder,
    BillingSingleCameraScannerBuilder? singleCameraScannerBuilder,
    bool autoSingleCamera = false,
    CameraDisclosurePreferences? disclosurePreferences,
    CameraSettingsOpener? settingsOpener,
    BillingCameraLifecycleFactory? cameraLifecycleFactory,
  }) {
    return ProviderScope(
      overrides: [
        autoSuggestEnabledProvider.overrideWithValue(autoSingleCamera),
        billingRepositoryProvider.overrideWithValue(billingRepo),
        paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
        customerRepositoryProvider.overrideWithValue(customerRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        billingCatalogReaderProvider.overrideWithValue(productRepo),
        sessionControllerProvider.overrideWith(() => sessionController),
        billingScannerBuilderProvider.overrideWithValue(
          scannerBuilder ??
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
        ),
        cameraDisclosurePreferencesProvider.overrideWithValue(
          disclosurePreferences ??
              _MemoryCameraDisclosurePreferences(acknowledged: true),
        ),
        if (singleCameraScannerBuilder != null)
          billingSingleCameraScannerBuilderProvider.overrideWithValue(
            singleCameraScannerBuilder,
          ),
        if (settingsOpener != null)
          cameraSettingsOpenerProvider.overrideWithValue(settingsOpener),
        if (cameraLifecycleFactory != null)
          billingCameraLifecycleFactoryProvider.overrideWithValue(
            cameraLifecycleFactory,
          ),
      ],
      child: home ?? const ManeeoApp(),
    );
  }

  Future<void> pumpCameraWorkspace(
    WidgetTester tester, {
    BillingScannerBuilder? scannerBuilder,
    BillingSingleCameraScannerBuilder? singleCameraScannerBuilder,
    bool autoSingleCamera = false,
    CameraDisclosurePreferences? disclosurePreferences,
    CameraSettingsOpener? settingsOpener,
    BillingCameraLifecycleFactory? cameraLifecycleFactory,
    Bill? bill,
  }) async {
    billingRepo.drafts = [bill ?? makeBill()];
    final store = makeCameraStore();
    final sessionController = _PermissionsSessionController(
      session: SessionReady(
        user: user,
        selectedStore: store,
        allStores: [store],
      ),
    );

    await tester.pumpWidget(
      buildApp(
        sessionController: sessionController,
        home: const MaterialApp(home: Scaffold(body: BillingPage())),
        scannerBuilder: scannerBuilder,
        singleCameraScannerBuilder: singleCameraScannerBuilder,
        autoSingleCamera: autoSingleCamera,
        disclosurePreferences: disclosurePreferences,
        settingsOpener: settingsOpener,
        cameraLifecycleFactory: cameraLifecycleFactory,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Owner Permissions Matrix', () {
    testWidgets(
      'Owner has complete and cancel buttons enabled and can configure store UPI',
      (tester) async {
        final bill = makeBill();
        billingRepo.drafts = [bill];

        final ownerStore = StoreMembershipSummary(
          storeId: 's-owner',
          storeName: 'Owner Store',
          isOwner: true,
          roles: const {'owner'},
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
            'store.users.manage',
          },
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: ownerStore,
            allStores: [ownerStore],
          ),
        );

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        // Complete bill button is visible and enabled
        final payButtonFinder = find.byKey(completeBillButtonKey);
        expect(payButtonFinder, findsOneWidget);
        expect(
          tester.widget<FilledButton>(payButtonFinder).onPressed,
          isNotNull,
        );

        // Cancel bill menu item is present in overflow menu for owner
        final overflowMenu = find.byKey(billingOverflowMenuKey);
        expect(overflowMenu, findsOneWidget);
        await tester.tap(overflowMenu);
        await tester.pumpAndSettle();

        expect(find.text('Cancel Bill'), findsOneWidget);
        await tester.tap(find.text('Cancel Bill'));
        await tester.pumpAndSettle();

        expect(find.byKey(cancelBillButtonKey), findsOneWidget);
        // Dismiss dialog via 'Keep Bill'
        await tester.tap(find.text('Keep Bill'));
        await tester.pumpAndSettle();

        // Open checkout
        await tester.tap(payButtonFinder);
        await tester.pumpAndSettle();

        // Owner sees UPI setup button since profile is not configured
        expect(find.byKey(setupUpiKey), findsOneWidget);
        expect(find.text('Set up'), findsOneWidget);
      },
    );
  });

  group('Cashier Permissions Matrix', () {
    testWidgets(
      'Cashier can complete bill, cannot cancel bill, and cannot setup UPI (owner prompt shown)',
      (tester) async {
        final bill = makeBill();
        billingRepo.drafts = [bill];

        final cashierStore = StoreMembershipSummary(
          storeId: 's-cashier',
          storeName: 'Cashier Store',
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

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: cashierStore,
            allStores: [cashierStore],
          ),
        );

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        // New bill, Search item, and Line editing are enabled for cashier
        final newBillButton = tester.widget<IconButton>(
          find.byKey(createDraftButtonKey),
        );
        expect(newBillButton.onPressed, isNotNull);

        final searchButton = tester.widget<OutlinedButton>(
          find.byKey(searchBillingProductKey),
        );
        expect(searchButton.onPressed, isNotNull);

        // Expand drawer to expose cart lines
        await tester.tap(find.byKey(billingDrawerHeaderKey));
        await tester.pumpAndSettle();

        final incBtn = tester.widget<IconButton>(
          find.byKey(const ValueKey('increment-line-l-1')),
        );
        expect(incBtn.onPressed, isNotNull);

        // Complete is enabled
        final payButtonFinder = find.byKey(completeBillButtonKey);
        expect(payButtonFinder, findsOneWidget);
        expect(
          tester.widget<FilledButton>(payButtonFinder).onPressed,
          isNotNull,
        );

        // Rename is present (billing.update), Cancel bill is NOT present (missing billing.cancel)
        final overflowMenu = find.byKey(billingOverflowMenuKey);
        expect(overflowMenu, findsOneWidget);
        await tester.tap(overflowMenu);
        await tester.pumpAndSettle();

        expect(find.text('Rename Bill'), findsOneWidget);
        expect(find.text('Cancel Bill'), findsNothing);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        // Open checkout
        await tester.tap(payButtonFinder);
        await tester.pumpAndSettle();

        // Unconfigured UPI for cashier shows "Ask owner to set up" without setup button
        expect(find.byKey(setupUpiKey), findsNothing);
        expect(find.text('Ask owner to set up'), findsOneWidget);
      },
    );
  });

  group('Read-Only Billing Permissions Matrix', () {
    testWidgets(
      'Read-only staff has all mutation and checkout controls disabled',
      (tester) async {
        final bill = makeBill();
        billingRepo.drafts = [bill];

        final readOnlyStore = StoreMembershipSummary(
          storeId: 's-ro',
          storeName: 'Read Only Store',
          isOwner: false,
          roles: const {'auditor'},
          permissions: const {'store.read', 'catalog.read', 'billing.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: readOnlyStore,
            allStores: [readOnlyStore],
          ),
        );

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Pay button is disabled (lacks billing.complete)
        final payButton = tester.widget<FilledButton>(
          find.byKey(completeBillButtonKey),
        );
        expect(payButton.onPressed, isNull);

        // 2. Search item is disabled (lacks billing.update)
        final searchButton = tester.widget<OutlinedButton>(
          find.byKey(searchBillingProductKey),
        );
        expect(searchButton.onPressed, isNull);

        // 3. New bill button in recent bar is disabled (lacks billing.create)
        final newBillButton = tester.widget<IconButton>(
          find.byKey(createDraftButtonKey),
        );
        expect(newBillButton.onPressed, isNull);

        // 4. Line mutation controls in BillCart are disabled
        await tester.tap(find.byKey(billingDrawerHeaderKey));
        await tester.pumpAndSettle();

        final incBtn = tester.widget<IconButton>(
          find.byKey(const ValueKey('increment-line-l-1')),
        );
        expect(incBtn.onPressed, isNull);

        final decBtn = tester.widget<IconButton>(
          find.byKey(const ValueKey('decrement-line-l-1')),
        );
        expect(decBtn.onPressed, isNull);

        final remBtn = tester.widget<IconButton>(
          find.byKey(const ValueKey('remove-line-l-1')),
        );
        expect(remBtn.onPressed, isNull);

        final editQty = tester.widget<InkWell>(
          find.byKey(const ValueKey('edit-quantity-line-l-1')),
        );
        expect(editQty.onTap, isNull);

        // 5. AllBillsSheet does not show Create New Bill
        await tester.tap(find.byKey(billingDrawerHeaderKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(allBillsButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Create New Bill'), findsNothing);
      },
    );

    testWidgets(
      'Empty state start bill button is disabled without billing.create',
      (tester) async {
        billingRepo.drafts = [];

        final readOnlyStore = StoreMembershipSummary(
          storeId: 's-ro',
          storeName: 'Read Only Store',
          isOwner: false,
          roles: const {'auditor'},
          permissions: const {'store.read', 'catalog.read', 'billing.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: readOnlyStore,
            allStores: [readOnlyStore],
          ),
        );

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        final startBillButton = tester.widget<FilledButton>(
          find.byKey(createDraftButtonKey),
        );
        expect(startBillButton.onPressed, isNull);
      },
    );
  });

  group('Role Matrix: Inventory-Only User', () {
    testWidgets('Inventory-only user cannot enter Billing workspace', (
      tester,
    ) async {
      final inventoryStore = StoreMembershipSummary(
        storeId: 's-inv',
        storeName: 'Inventory Store',
        isOwner: false,
        roles: const {'stock_keeper'},
        permissions: const {'store.read', 'catalog.read', 'inventory.read'},
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 1, 1),
      );

      final sessionController = _PermissionsSessionController(
        session: SessionReady(
          user: user,
          selectedStore: inventoryStore,
          allStores: [inventoryStore],
        ),
      );

      await tester.pumpWidget(buildApp(sessionController: sessionController));
      await tester.pumpAndSettle();

      expect(find.text('Inventory'), findsWidgets);
      expect(find.text('Billing'), findsNothing);
      expect(find.byType(BillingPage), findsNothing);
    });
  });

  group('Role Matrix: Combined Inventory + Cashier User', () {
    testWidgets(
      'Combined user has both destinations and can access Billing with full mutations',
      (tester) async {
        final bill = makeBill();
        billingRepo.drafts = [bill];

        final combinedStore = StoreMembershipSummary(
          storeId: 's-comb',
          storeName: 'Combined Store',
          isOwner: false,
          roles: const {'inventory', 'cashier'},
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

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: combinedStore,
            allStores: [combinedStore],
          ),
        );

        await tester.pumpWidget(buildApp(sessionController: sessionController));
        await tester.pumpAndSettle();

        expect(find.text('Inventory'), findsWidgets);
        expect(find.text('Billing'), findsOneWidget);

        // Switch to Billing
        await tester.tap(find.text('Billing'));
        await tester.pumpAndSettle();

        expect(find.byType(BillingPage), findsOneWidget);

        // Pay button and search button are enabled
        final payButton = tester.widget<FilledButton>(
          find.byKey(completeBillButtonKey),
        );
        expect(payButton.onPressed, isNotNull);

        final searchButton = tester.widget<OutlinedButton>(
          find.byKey(searchBillingProductKey),
        );
        expect(searchButton.onPressed, isNotNull);

        // Expand drawer to expose cart lines
        await tester.tap(find.byKey(billingDrawerHeaderKey));
        await tester.pumpAndSettle();

        // Stepper buttons are enabled
        final incBtn = tester.widget<IconButton>(
          find.byKey(const ValueKey('increment-line-l-1')),
        );
        expect(incBtn.onPressed, isNotNull);
      },
    );
  });

  group('Role Matrix: catalog.write on Unknown Barcode', () {
    testWidgets(
      'catalog.write controls Create and Assign actions on UnknownBarcodeSheet',
      (tester) async {
        // 1. With catalog.write
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UnknownBarcodeSheet(
                barcode: '112233',
                hasCatalogWrite: true,
                catalogActionsEnabled: true,
                onCreateProduct: () {},
                onAssignBarcode: () {},
                onSearchItem: () {},
                onScanAgain: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(unknownBarcodeCreateKey), findsOneWidget);
        expect(find.byKey(unknownBarcodeAssignKey), findsOneWidget);
        expect(find.byKey(unknownBarcodeAskOwnerKey), findsNothing);

        // 2. Without catalog.write
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UnknownBarcodeSheet(
                barcode: '112233',
                hasCatalogWrite: false,
                catalogActionsEnabled: true,
                onCreateProduct: () {},
                onAssignBarcode: () {},
                onSearchItem: () {},
                onScanAgain: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(unknownBarcodeCreateKey), findsNothing);
        expect(find.byKey(unknownBarcodeAssignKey), findsNothing);
        expect(find.byKey(unknownBarcodeAskOwnerKey), findsOneWidget);
      },
    );

    testWidgets(
      'UnknownBarcodeSheet with suggestion hides Add/Assign when lacking catalog.write and shows Ask Store Owner',
      (tester) async {
        const suggestion = CatalogSuggestion(
          catalogEntryId: 'cat-1',
          code: '112233',
          suggestedName: 'Parle-G Biscuit',
          source: 'gs1',
          confidence: CatalogConfidence.high,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UnknownBarcodeSheet(
                barcode: '112233',
                hasCatalogWrite: false,
                catalogActionsEnabled: true,
                suggestion: suggestion,
                onCreateProduct: () {},
                onAssignBarcode: () {},
                onSearchItem: () {},
                onScanAgain: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Not in this shop yet'), findsOneWidget);
        expect(find.text('Parle-G Biscuit'), findsOneWidget);
        expect(find.byKey(unknownBarcodeCreateKey), findsNothing);
        expect(find.byKey(unknownBarcodeAssignKey), findsNothing);
        expect(find.byKey(unknownBarcodeAskOwnerKey), findsOneWidget);
      },
    );
  });

  group('Unknown barcode sheet defaults', () {
    testWidgets('only offers Search Item and Scan Again by default', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnknownBarcodeSheet(
              barcode: '112233',
              hasCatalogWrite: true,
              onCreateProduct: () {},
              onAssignBarcode: () {},
              onSearchItem: () {},
              onScanAgain: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(unknownBarcodeCreateKey), findsNothing);
      expect(find.byKey(unknownBarcodeAssignKey), findsNothing);
      expect(find.byKey(unknownBarcodeAskOwnerKey), findsNothing);
      expect(find.byKey(unknownBarcodeSearchKey), findsOneWidget);
      expect(find.byKey(unknownBarcodeRetryKey), findsOneWidget);
    });
  });

  group('Role Matrix: billing.cancel Independent Control', () {
    testWidgets(
      'billing.cancel independently controls overflow Cancel Bill option',
      (tester) async {
        final bill = makeBill();
        billingRepo.drafts = [bill];

        // Store with billing.create, billing.update, and billing.complete, but NOT billing.cancel
        final noCancelStore = StoreMembershipSummary(
          storeId: 's-no-cancel',
          storeName: 'No Cancel Store',
          isOwner: false,
          roles: const {'cashier'},
          permissions: const {
            'store.read',
            'billing.read',
            'billing.create',
            'billing.update',
            'billing.complete',
          },
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: noCancelStore,
            allStores: [noCancelStore],
          ),
        );

        await tester.pumpWidget(
          buildApp(
            sessionController: sessionController,
            home: const MaterialApp(home: Scaffold(body: BillingPage())),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(billingOverflowMenuKey));
        await tester.pumpAndSettle();

        expect(find.text('Rename Bill'), findsOneWidget);
        expect(find.text('Cancel Bill'), findsNothing);

        // Dismiss menu
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        // Now grant billing.cancel
        final withCancelStore = StoreMembershipSummary(
          storeId: 's-cancel',
          storeName: 'Cancel Store',
          isOwner: false,
          roles: const {'cashier'},
          permissions: const {
            'store.read',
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

        sessionController.updateSession(
          SessionReady(
            user: user,
            selectedStore: withCancelStore,
            allStores: [withCancelStore],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(billingOverflowMenuKey));
        await tester.pumpAndSettle();

        expect(find.text('Cancel Bill'), findsOneWidget);
      },
    );
  });

  group('Backend 403 Permission Denial Re-Bootstrap & Workspace Removal', () {
    testWidgets('backend permission_denied error triggers session bootstrap', (
      tester,
    ) async {
      final sessionReady = SessionReady(
        user: user,
        selectedStore: StoreMembershipSummary(
          storeId: 's-test',
          storeName: 'Test Store',
          isOwner: false,
          roles: const {'cashier'},
          permissions: const {'billing.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        allStores: const [],
      );

      final sessionController = _PermissionsSessionController(
        session: sessionReady,
      );

      final client = ApiClient(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        tokenProvider: ({bool forceRefresh = false}) async => 'test-token',
        httpClient: MockClient((req) async {
          return http.Response(
            jsonEncode({
              'code': 'permission_denied',
              'message': 'Permission denied by server',
            }),
            403,
          );
        }),
        storeIdProvider: () => 's-test',
        onPermissionDenied: () {
          sessionController.bootstrap();
        },
      );

      expect(sessionController.bootstrapCallCount, 0);

      // Attempting an API request that returns 403
      try {
        await client.get('/api/v1/bills');
      } catch (_) {}

      // onPermissionDenied callback triggered bootstrap
      expect(sessionController.bootstrapCallCount, 1);
    });

    testWidgets(
      'Integrated: 403 triggers bootstrap which removes billing permission and exits Billing to Inventory',
      (tester) async {
        final storeWithBilling = StoreMembershipSummary(
          storeId: 's-dynamic',
          storeName: 'Dynamic Store',
          isOwner: false,
          roles: const {'staff'},
          permissions: const {'inventory.read', 'billing.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        final storeWithoutBilling = StoreMembershipSummary(
          storeId: 's-dynamic',
          storeName: 'Dynamic Store',
          isOwner: false,
          roles: const {'staff'},
          permissions: const {'inventory.read'},
          membershipStatus: 'active',
          membershipVersion: 2,
          createdAt: DateTime.utc(2026, 1, 1),
        );

        final sessionController = _PermissionsSessionController(
          session: SessionReady(
            user: user,
            selectedStore: storeWithBilling,
            allStores: [storeWithBilling],
          ),
        );

        await tester.pumpWidget(buildApp(sessionController: sessionController));
        await tester.pumpAndSettle();

        // 1. Initially both Inventory and Billing exist
        expect(find.text('Inventory'), findsWidgets);
        expect(find.text('Billing'), findsOneWidget);

        // 2. Navigate to Billing
        await tester.tap(find.text('Billing'));
        await tester.pumpAndSettle();
        expect(find.byType(BillingPage), findsOneWidget);

        // 3. Configure next bootstrap session to have revoked billing permission
        sessionController.nextBootstrapSession = SessionReady(
          user: user,
          selectedStore: storeWithoutBilling,
          allStores: [storeWithoutBilling],
        );

        // 4. Trigger bootstrap (e.g. simulated from 403 ApiClient callback)
        await sessionController.bootstrap();
        await tester.pumpAndSettle();

        // 5. Billing workspace is automatically unmounted and view falls back to Home.
        expect(find.byType(BillingPage), findsNothing);
        expect(find.byType(InventoryPage), findsNothing);
        expect(find.text('Products and stock'), findsOneWidget);
        expect(find.text('Billing'), findsNothing);
      },
    );
  });

  group('Camera failure recovery', () {
    testWidgets(
      'permission denial shows Open settings without leaking diagnostics',
      (tester) async {
        await pumpCameraWorkspace(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );

        container
            .read(billingWorkspaceControllerProvider.notifier)
            .reportCameraFailure(
              CameraFailure(
                CameraFailureKind.permissionDenied,
                debugCause: StateError('secret-permission-detail'),
              ),
            );
        await tester.pumpAndSettle();

        expect(find.text('Camera permission is off'), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
        expect(find.textContaining('StateError'), findsNothing);
        expect(find.textContaining('secret-permission-detail'), findsNothing);
      },
    );

    testWidgets('restart and general failures show Try again', (tester) async {
      await pumpCameraWorkspace(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      final notifier = container.read(
        billingWorkspaceControllerProvider.notifier,
      );

      for (final failure in [
        CameraFailure(
          CameraFailureKind.restartFailed,
          debugCause: StateError('secret-restart-detail'),
        ),
        CameraFailure(
          CameraFailureKind.unavailable,
          debugCause: StateError('secret-unavailable-detail'),
        ),
      ]) {
        notifier.reportCameraFailure(failure);
        await tester.pumpAndSettle();

        expect(find.text(failure.title(AppLocalizationsEn())), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.textContaining('StateError'), findsNothing);
        expect(find.textContaining('secret-'), findsNothing);
      }
    });

    testWidgets('a successful retry clears the presented failure', (
      tester,
    ) async {
      final lifecycle = _RetryCameraLifecycle();
      await pumpCameraWorkspace(
        tester,
        cameraLifecycleFactory:
            ({required start, required stop, required onFailure}) {
              lifecycle.onFailure = onFailure;
              return lifecycle;
            },
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      final notifier = container.read(
        billingWorkspaceControllerProvider.notifier,
      );
      notifier.reportCameraFailure(
        const CameraFailure(CameraFailureKind.restartFailed),
      );
      await tester.pumpAndSettle();

      expect(find.text('Camera did not restart'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(lifecycle.retryCalls, 1);
      expect(
        container.read(billingWorkspaceControllerProvider).cameraFailure,
        isNull,
      );
      expect(
        container.read(billingWorkspaceControllerProvider).scannerStatus,
        ScannerStatus.ready,
      );
      expect(find.text('Camera did not restart'), findsNothing);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets(
      'a Settings-open failure keeps the denial and shows safe copy only',
      (tester) async {
        await pumpCameraWorkspace(
          tester,
          settingsOpener: () async {
            throw StateError('secret-settings-plugin-detail');
          },
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(BillingPage)),
        );
        container
            .read(billingWorkspaceControllerProvider.notifier)
            .reportCameraFailure(
              const CameraFailure(CameraFailureKind.permissionDenied),
            );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open settings'));
        await tester.pumpAndSettle();

        expect(find.text('Camera permission is off'), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
        expect(
          container
              .read(billingWorkspaceControllerProvider)
              .cameraFailure
              ?.kind,
          CameraFailureKind.permissionDenied,
        );
        expect(
          find.text(
            'Could not open Settings. Open Settings and allow camera access.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('StateError'), findsNothing);
        expect(
          find.textContaining('secret-settings-plugin-detail'),
          findsNothing,
        );
      },
    );

    testWidgets('a failure is presented once while it stays reported', (
      tester,
    ) async {
      await pumpCameraWorkspace(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillingPage)),
      );
      final notifier = container.read(
        billingWorkspaceControllerProvider.notifier,
      );

      notifier.reportCameraFailure(
        const CameraFailure(CameraFailureKind.unavailable),
      );
      await tester.pumpAndSettle();
      await tester.pump();

      expect(find.text('Camera is unavailable'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('Privacy disclosure gating', () {
    const exactDisclosure =
        'This app uses your camera to scan barcodes and product labels. '
        'Barcode scanning happens on your device. '
        'When you tap Suggest and on-device matching is unavailable, a '
        'cropped product image may be sent securely to your store service '
        'to find matches. '
        'The image is not added to your product catalog.';

    testWidgets(
      'the mobile scanner mode is gated behind the exact disclosure',
      (tester) async {
        final preferences = _MemoryCameraDisclosurePreferences();
        await pumpCameraWorkspace(
          tester,
          disclosurePreferences: preferences,
          scannerBuilder: (controller, analysisEnabled, onDetected) =>
              const Text('mobile camera surface'),
        );

        expect(find.byType(CameraDisclosureGate), findsOneWidget);
        expect(find.text(exactDisclosure), findsOneWidget);
        expect(find.text('mobile camera surface'), findsNothing);

        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Allow camera'),
            )
            .onPressed!();
        await tester.pumpAndSettle();

        expect(find.text('mobile camera surface'), findsOneWidget);
        expect(preferences.acknowledged, isTrue);
      },
    );

    testWidgets('the single camera mode is gated behind the exact disclosure', (
      tester,
    ) async {
      final preferences = _MemoryCameraDisclosurePreferences();
      await pumpCameraWorkspace(
        tester,
        disclosurePreferences: preferences,
        autoSingleCamera: true,
        singleCameraScannerBuilder: (
          controller,
          analysisEnabled,
          onDetected,
          onObjectSteady,
          onCameraFailure,
        ) => const Text('single camera surface'),
      );

      expect(find.byType(CameraDisclosureGate), findsOneWidget);
      expect(find.text(exactDisclosure), findsOneWidget);
      expect(find.text('single camera surface'), findsNothing);

      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Allow camera'),
          )
          .onPressed!();
      await tester.pumpAndSettle();

      expect(find.text('single camera surface'), findsOneWidget);
      expect(preferences.acknowledged, isTrue);
    });
  });
}
