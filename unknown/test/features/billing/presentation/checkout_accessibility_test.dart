import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/data/billing_catalog_reader.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/billing/presentation/checkout/cash_checkout_view.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_sheet.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_success_view.dart';
import 'package:unknown/features/billing/presentation/checkout/credit_checkout_view.dart';
import 'package:unknown/features/billing/presentation/checkout/payment_selection_view.dart';
import 'package:unknown/features/billing/presentation/checkout/upi_checkout_view.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

class _MockBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  List<Bill> drafts = [];

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    return BillPage(items: drafts, nextCursor: null);
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    final bill = drafts.firstWhere((b) => b.id == billId);
    return bill.copyWith(
      status: BillStatus.completed,
      version: billVersion + 1,
    );
  }

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    final nextNumber = drafts.length + 1;
    final b = Bill(
      id: 'draft-$nextNumber',
      number: nextNumber,
      status: BillStatus.draft,
      version: 1,
      lines: const [],
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    drafts.insert(0, b);
    return b;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockPaymentProfileRepo implements PaymentProfileRepository {
  StorePaymentProfile currentProfile = const StorePaymentProfile(
    version: 1,
    upiVpa: 'shop@upi',
    upiPayeeName: 'Test Kirana Store',
  );

  @override
  Future<StorePaymentProfile> getProfile() async => currentProfile;

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async => currentProfile;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockCustomerRepo implements CustomerRepository {
  @override
  Future<Customer?> lookupByPhone(String phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockProductRepo implements ProductRepository, BillingCatalogReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockSessionController extends SessionController {
  @override
  SessionState build() {
    return SessionReady(
      user: UserProfile(
        id: 'u-1',
        firebaseUid: 'uid-1',
        phoneNumber: '+919876543210',
        displayName: 'Test User',
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 's-1',
        storeName: 'Test Store',
        isOwner: true,
        roles: const {'owner'},
        permissions: const {
          'billing.read',
          'billing.create',
          'billing.update',
          'billing.complete',
        },
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      allStores: const [],
    );
  }
}

Bill _makeTestBill({int totalPaise = 2500}) {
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
        productName: 'Good Day Biscuit',
        sellingOptionId: 'opt-1',
        sellingOptionLabel: 'piece',
        baseUnitsPerInputUnit: 1,
        baseQuantity: 1,
        unitPricePaise: totalPaise,
        pricedBaseQuantity: 1,
        lineTotalPaise: totalPaise,
        createdAt: DateTime.utc(2026, 10, 1),
        sellingOptionKind: SellingOptionKind.fixed,
        productBaseUnit: BaseUnit.piece,
      ),
    ],
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
  );
}

void main() {
  late _MockBillingRepo billingRepo;
  late _MockPaymentProfileRepo profileRepo;
  late _MockCustomerRepo customerRepo;
  late _MockProductRepo productRepo;

  setUp(() {
    billingRepo = _MockBillingRepo();
    profileRepo = _MockPaymentProfileRepo();
    customerRepo = _MockCustomerRepo();
    productRepo = _MockProductRepo();
  });

  Widget buildCheckoutApp({
    required Bill bill,
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) {
    billingRepo.drafts = [bill];
    return ProviderScope(
      overrides: [
        billingRepositoryProvider.overrideWithValue(billingRepo),
        paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
        customerRepositoryProvider.overrideWithValue(customerRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        sessionControllerProvider.overrideWith(_MockSessionController.new),
        checkoutControllerProvider.overrideWith(
          () => CheckoutController(
            billingRepository: billingRepo,
            customerRepository: customerRepo,
            paymentProfileRepository: profileRepo,
          ),
        ),
        billingWorkspaceControllerProvider.overrideWith(
          () => BillingWorkspaceController(
            billingRepository: billingRepo,
            catalogReader: productRepo,
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
            viewInsets: viewInsets,
          ),
          child: child!,
        ),
        home: const Scaffold(body: CheckoutSheet()),
      ),
    );
  }

  testWidgets(
    'checkout flow has no RenderFlex overflow at 1.3x text scale on 360x640 with IME insets',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final bill = _makeTestBill();
      final widget = buildCheckoutApp(
        bill: bill,
        viewInsets: const EdgeInsets.only(bottom: 220),
      );

      await tester.pumpWidget(widget);
      // Initialize controller
      final element = tester.element(find.byType(CheckoutSheet));
      final container = ProviderScope.containerOf(element);
      await container.read(checkoutControllerProvider.notifier).open(bill);
      await tester.pumpAndSettle();

      // Selection View: no overflow
      expect(find.byKey(checkoutSheetKey), findsOneWidget);
      expect(find.byKey(payByCashKey), findsOneWidget);

      // Open Cash View
      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();

      expect(find.byKey(cashTenderInputKey), findsOneWidget);
      expect(find.byKey(confirmCashPaymentKey), findsOneWidget);

      // Go back to selection
      await tester.tap(find.byKey(checkoutBackKey));
      await tester.pumpAndSettle();

      // Scroll to make UPI visible if covered by bottom inset
      await tester.scrollUntilVisible(
        find.byKey(payByUpiKey),
        50.0,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(payByUpiKey));
      await tester.pumpAndSettle();

      expect(find.byKey(upiQrImageKey), findsOneWidget);
      expect(find.byKey(confirmUpiPaymentKey), findsOneWidget);

      // Go back to selection
      await tester.tap(find.byKey(checkoutBackKey));
      await tester.pumpAndSettle();

      // Scroll to make Credit visible
      await tester.scrollUntilVisible(
        find.byKey(payByCreditKey),
        50.0,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(payByCreditKey));
      await tester.pumpAndSettle();

      expect(find.byKey(creditPhoneInputKey), findsOneWidget);
      expect(find.byKey(creditNameInputKey), findsOneWidget);
    },
  );

  testWidgets('verifies semantics tree for all critical checkout elements', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final bill = _makeTestBill();
      await tester.pumpWidget(buildCheckoutApp(bill: bill));

      final element = tester.element(find.byType(CheckoutSheet));
      final container = ProviderScope.containerOf(element);
      await container.read(checkoutControllerProvider.notifier).open(bill);
      await tester.pumpAndSettle();

      // 1. Method Selection semantics labels
      expect(
        tester.getSemantics(find.byKey(payByCashKey)).label,
        contains('Cash'),
      );
      expect(
        tester.getSemantics(find.byKey(payByUpiKey)).label,
        contains('UPI'),
      );
      expect(
        tester.getSemantics(find.byKey(payByCreditKey)).label,
        contains('Credit'),
      );

      // 2. UPI semantics: QR purpose, waiting state, manual confirmation
      await tester.tap(find.byKey(payByUpiKey));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byKey(upiQrImageKey)).label,
        contains('UPI QR Code'),
      );
      expect(find.text('Waiting for customer payment…'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(confirmUpiPaymentKey)).label,
        contains('I Have Received'),
      );

      // Confirm UPI -> Paid success semantics
      await tester.scrollUntilVisible(
        find.byKey(confirmUpiPaymentKey),
        50.0,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(confirmUpiPaymentKey));
      await tester.pumpAndSettle();

      expect(find.text('Payment Received'), findsOneWidget);
      expect(find.byKey(doneNextBillKey), findsOneWidget);

      // 3. Test Cash tender & change semantics
      await container.read(checkoutControllerProvider.notifier).open(bill);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();

      expect(find.textContaining('Cash Received'), findsOneWidget);
      expect(find.textContaining('Change'), findsOneWidget);

      // 4. Test Credit outstanding semantics
      await container.read(checkoutControllerProvider.notifier).open(bill);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(payByCreditKey));
      await tester.pumpAndSettle();

      expect(find.textContaining('Customer Mobile Number'), findsOneWidget);
    } finally {
      handle.dispose();
    }
  });
}
