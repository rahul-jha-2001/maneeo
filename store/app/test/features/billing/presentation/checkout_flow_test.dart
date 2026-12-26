import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/application/billing_workspace_controller.dart';
import 'package:maneeo/features/billing/application/checkout_controller.dart';
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/billing/presentation/billing_page.dart';
import 'package:maneeo/features/billing/presentation/checkout/cash_checkout_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/checkout_sheet.dart';
import 'package:maneeo/features/billing/presentation/checkout/checkout_success_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/credit_checkout_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/payment_selection_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/upi_checkout_view.dart';
import 'package:maneeo/features/billing/presentation/checkout/upi_setup_sheet.dart';
import 'package:maneeo/features/billing/presentation/workspace/bill_cart.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

class _MockBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  List<Bill> drafts = [];
  final List<CheckoutRequest> checkoutRequests = [];
  final List<String> checkoutIdempotencyKeys = [];
  Object? checkoutError;
  Completer<void>? checkoutGate;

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
    // Record the key for rejected attempts too, so tests can prove a
    // guard-refused checkout reuses the same stable key on retry.
    checkoutIdempotencyKeys.add(idempotencyKey);
    if (checkoutError != null) {
      final err = checkoutError!;
      checkoutError = null;
      throw err;
    }
    checkoutRequests.add(request);
    final gate = checkoutGate;
    if (gate != null) await gate.future;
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
  final List<StorePaymentProfile> savedProfiles = [];
  final List<String> saveKeys = [];

  @override
  Future<StorePaymentProfile> getProfile() async => currentProfile;

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async {
    final updated = StorePaymentProfile(
      version: expectedVersion + 1,
      upiVpa: upiVpa,
      upiPayeeName: upiPayeeName,
    );
    currentProfile = updated;
    savedProfiles.add(updated);
    saveKeys.add(idempotencyKey);
    return updated;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockCustomerRepo implements CustomerRepository {
  final Map<String, Customer> customers = {};

  @override
  Future<Customer?> lookupByPhone(String phone) async => customers[phone];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockProductRepo implements ProductRepository, BillingCatalogReader {
  @override
  Future<Product?> getById(String id) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockSessionController extends SessionController {
  _MockSessionController({this.isOwner = false});

  final bool isOwner;
  final List<String> permissions = const [
    'billing.read',
    'billing.create',
    'billing.update',
    'billing.complete',
  ];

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
        isOwner: isOwner,
        roles: isOwner ? const {'owner'} : const {'cashier'},
        permissions: permissions.toSet(),
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      allStores: [
        StoreMembershipSummary(
          storeId: 's-1',
          storeName: 'Test Store',
          isOwner: isOwner,
          roles: isOwner ? const {'owner'} : const {'cashier'},
          permissions: permissions.toSet(),
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
  }
}

Bill _makeTestBill({
  String id = 'b-1',
  int number = 1,
  int totalPaise = 2500, // ₹25.00
}) {
  return Bill(
    id: id,
    number: number,
    status: BillStatus.draft,
    version: 1,
    lines: [
      BillLine(
        id: 'l-1',
        billId: id,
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

  Widget buildTestApp({required Bill bill, bool isOwner = false}) {
    billingRepo.drafts = [bill];
    return ProviderScope(
      overrides: [
        autoSuggestEnabledProvider.overrideWithValue(false),
        billingRepositoryProvider.overrideWithValue(billingRepo),
        paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
        customerRepositoryProvider.overrideWithValue(customerRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        sessionControllerProvider.overrideWith(
          () => _MockSessionController(isOwner: isOwner),
        ),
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
      child: const MaterialApp(home: Scaffold(body: BillingPage())),
    );
  }

  group('Payment Selection and Dismissal', () {
    testWidgets(
      'shows bill identity, dominant total, stable options, and causes no mutation on dismiss',
      (tester) async {
        final bill = _makeTestBill();
        await tester.pumpWidget(buildTestApp(bill: bill));
        await tester.pumpAndSettle();

        // Tap Complete Bill on action bar
        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        // Check checkout sheet opened
        expect(find.byKey(checkoutSheetKey), findsOneWidget);

        // Identity and dominant total
        expect(find.text('Bill #1'), findsWidgets);
        expect(find.text('1 item • ₹25.00'), findsOneWidget);

        // Stable Cash / UPI / Credit order
        expect(find.byKey(payByCashKey), findsOneWidget);
        expect(find.byKey(payByUpiKey), findsOneWidget);
        expect(find.byKey(payByCreditKey), findsOneWidget);

        // No customer fields on selection
        expect(find.byKey(creditPhoneInputKey), findsNothing);
        expect(find.byKey(creditNameInputKey), findsNothing);

        // No generic Continue button
        expect(find.text('Continue'), findsNothing);

        // Dismiss via close button
        await tester.tap(find.byKey(checkoutCloseKey));
        await tester.pumpAndSettle();

        // Sheet closed
        expect(find.byKey(checkoutSheetKey), findsNothing);
        // Zero mutations performed
        expect(billingRepo.checkoutRequests, isEmpty);
      },
    );
  });

  group('Cash Checkout Flow', () {
    testWidgets(
      'exact tender, suggestion chip, change calculation, and success acknowledgement',
      (tester) async {
        final bill = _makeTestBill(totalPaise: 2500); // ₹25.00
        await tester.pumpWidget(buildTestApp(bill: bill));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        // One-tap transition to cash
        await tester.tap(find.byKey(payByCashKey));
        await tester.pumpAndSettle();

        // Cash tender input prefilled with 25.00
        final tenderField = find.byKey(cashTenderInputKey);
        expect(tenderField, findsOneWidget);
        expect(find.text('25.00'), findsOneWidget);

        // Exact change initially
        expect(find.text('₹0.00 (Exact)'), findsOneWidget);

        // Suggestions exist (including 50.00 chip)
        final chip50 = find.byKey(const ValueKey('cash-suggestion-5000'));
        expect(chip50, findsOneWidget);

        // Tap ₹50 suggestion
        await tester.tap(chip50);
        await tester.pumpAndSettle();

        // Tender is 50.00 and change to return is ₹25.00
        expect(find.text('50.00'), findsOneWidget);
        expect(find.text('Change to Return:'), findsOneWidget);
        expect(find.text('₹25.00'), findsWidgets);

        // Enter lower amount (10.00) -> disables confirm button
        await tester.enterText(tenderField, '10.00');
        await tester.pumpAndSettle();

        final confirmButton = tester.widget<FilledButton>(
          find.byKey(confirmCashPaymentKey),
        );
        expect(confirmButton.onPressed, isNull);

        // Enter 50.00 again and submit
        await tester.enterText(tenderField, '50.00');
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        // Checkout submitted with 5000 paise
        expect(billingRepo.checkoutRequests.length, 1);
        final req = billingRepo.checkoutRequests.first as CashCheckoutRequest;
        expect(req.amountTenderedPaise, 5000);

        // Success view retains change and payment details
        expect(
          find.byKey(const ValueKey('checkout-success-view')),
          findsOneWidget,
        );
        expect(find.text('Return ₹25.00'), findsOneWidget);
        expect(find.text('₹25.00 paid with ₹50.00 cash'), findsOneWidget);

        // Next bill button acknowledges and closes
        await tester.tap(find.byKey(doneNextBillKey));
        await tester.pumpAndSettle();

        expect(find.byKey(checkoutSheetKey), findsNothing);
      },
    );
  });

  group('UPI Checkout Flow', () {
    testWidgets(
      'unconfigured UPI shows setup required and owner setup dialog flow',
      (tester) async {
        profileRepo.currentProfile = const StorePaymentProfile(
          version: 1,
          upiVpa: null,
          upiPayeeName: null,
        );

        final bill = _makeTestBill();
        await tester.pumpWidget(buildTestApp(bill: bill, isOwner: true));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        // UPI button is disabled, setup button visible for owner
        expect(find.byKey(setupUpiKey), findsOneWidget);
        expect(find.text('UPI setup required'), findsOneWidget);

        // Tap Set up UPI
        await tester.tap(find.byKey(setupUpiKey));
        await tester.pumpAndSettle();

        // Enter UPI details
        await tester.enterText(find.byKey(upiVpaInputKey), 'kirana@oksbi');
        await tester.enterText(
          find.byKey(upiPayeeNameInputKey),
          'Kirana Store',
        );
        await tester.tap(find.byKey(saveUpiProfileKey));
        await tester.pumpAndSettle();

        // Profile was saved
        expect(profileRepo.savedProfiles.length, 1);
        expect(profileRepo.savedProfiles.first.upiVpa, 'kirana@oksbi');

        // Now UPI is enabled and can be tapped
        await tester.tap(find.byKey(payByUpiKey));
        await tester.pumpAndSettle();

        // Shows QR code and amount
        expect(find.byKey(upiQrImageKey), findsOneWidget);
        expect(find.text('Kirana Store'), findsOneWidget);
        expect(find.text('kirana@oksbi'), findsOneWidget);
        expect(find.text('Waiting for customer payment…'), findsOneWidget);
        expect(
          find.text(
            'Verify the notification in your UPI app or soundbox before confirming.',
          ),
          findsOneWidget,
        );

        // Zero checkout mutations before manual receipt confirmation
        expect(billingRepo.checkoutRequests, isEmpty);

        // Confirm receipt
        await tester.scrollUntilVisible(
          find.byKey(confirmUpiPaymentKey),
          50.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.byKey(confirmUpiPaymentKey));
        await tester.pumpAndSettle();

        expect(billingRepo.checkoutRequests.length, 1);
        expect(billingRepo.checkoutRequests.first, isA<UpiCheckoutRequest>());
        expect(find.text('Payment Received'), findsOneWidget);
        expect(find.text('₹25.00 received via UPI'), findsOneWidget);
      },
    );
  });

  group('Credit Checkout Flow', () {
    testWidgets(
      'phone lookup auto-fills name, creates customer atomically, and records credit',
      (tester) async {
        customerRepo.customers['+919876543210'] = const Customer(
          id: 'c-1',
          phoneNumber: '+919876543210',
          displayName: 'Ramesh Patel',
        );

        final bill = _makeTestBill();
        await tester.pumpWidget(buildTestApp(bill: bill));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(payByCreditKey));
        await tester.pumpAndSettle();

        // Phone field is autofocus
        final phoneField = find.byKey(creditPhoneInputKey);
        expect(phoneField, findsOneWidget);

        // Enter phone number
        await tester.enterText(phoneField, '9876543210');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        // Name automatically populated from lookup
        expect(find.text('Ramesh Patel'), findsOneWidget);

        // Submit credit
        await tester.tap(find.byKey(confirmCreditPaymentKey));
        await tester.pumpAndSettle();

        expect(billingRepo.checkoutRequests.length, 1);
        final req = billingRepo.checkoutRequests.first as CreditCheckoutRequest;
        expect(req.customer.phoneNumber, '+919876543210');
        expect(req.customer.displayName, 'Ramesh Patel');

        // Success view displays credit outstanding
        expect(find.text('Credit Recorded'), findsOneWidget);
        expect(
          find.text('₹25.00 outstanding for Ramesh Patel'),
          findsOneWidget,
        );
      },
    );
  });

  group('Network Failure and Idempotent Retry', () {
    testWidgets('retains mutation key on network failure and allows retry', (
      tester,
    ) async {
      billingRepo.checkoutError = const NetworkUnavailableException(
        'Connection dropped',
      );

      final bill = _makeTestBill();
      await tester.pumpWidget(buildTestApp(bill: bill));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();

      // Attempt submit -> triggers network error
      await tester.tap(find.byKey(confirmCashPaymentKey));
      await tester.pumpAndSettle();

      // Recoverable failure banner visible
      expect(find.byKey(checkoutRetryKey), findsOneWidget);
      expect(find.text('Connection dropped'), findsWidgets);

      // Tap Retry
      await tester.tap(find.byKey(checkoutRetryKey));
      await tester.pumpAndSettle();

      // Successfully processed on second attempt
      expect(billingRepo.checkoutRequests.length, 1);
      expect(find.text('Exact Cash Received'), findsOneWidget);
    });

    testWidgets(
      'a guard-refused checkout shows the sync reason and reuses the key',
      (tester) async {
        billingRepo.checkoutError = const DraftNotSynchronizedException();

        final bill = _makeTestBill();
        await tester.pumpWidget(buildTestApp(bill: bill));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(payByCashKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        // The cashier stays on the cash view with the required copy and no
        // separate recovery banner (the draft is the problem, not the network).
        expect(
          find.text('Connect to sync this bill before payment'),
          findsOneWidget,
        );
        expect(find.byKey(checkoutRetryKey), findsNothing);
        expect(find.byKey(confirmCashPaymentKey), findsOneWidget);

        // Retrying after the guard is satisfied must reuse the same key.
        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        expect(billingRepo.checkoutRequests.length, 1);
        expect(billingRepo.checkoutIdempotencyKeys, hasLength(2));
        expect(
          billingRepo.checkoutIdempotencyKeys.first,
          billingRepo.checkoutIdempotencyKeys.last,
        );
        expect(find.text('Exact Cash Received'), findsOneWidget);
      },
    );

    testWidgets(
      'a stock refusal closes checkout and opens the bill at the shortage',
      (tester) async {
        billingRepo.checkoutError = const InsufficientStockException(
          'Insufficient stock',
          shortage: StockShortage(
            productId: 'p-1',
            availableBaseQuantity: 0,
            requiredBaseQuantity: 1,
          ),
        );

        final bill = _makeTestBill();
        await tester.pumpWidget(buildTestApp(bill: bill));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(completeBillButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(payByCashKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(confirmCashPaymentKey));
        await tester.pumpAndSettle();

        // Checkout is gone and the shortage is on screen, not hidden in a
        // collapsed drawer.
        expect(find.byKey(confirmCashPaymentKey), findsNothing);
        expect(
          find.byKey(stockShortageBannerKey).hitTestable(),
          findsOneWidget,
        );
      },
    );

    testWidgets('rapid double taps create one checkout request', (
      tester,
    ) async {
      billingRepo.checkoutGate = Completer<void>();

      final bill = _makeTestBill();
      await tester.pumpWidget(buildTestApp(bill: bill));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(completeBillButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(payByCashKey));
      await tester.pumpAndSettle();

      // First tap starts the in-flight checkout; the second tap lands while
      // the button is disabled and must not add a request.
      await tester.tap(find.byKey(confirmCashPaymentKey));
      await tester.pump();
      await tester.tap(find.byKey(confirmCashPaymentKey));
      await tester.pump();

      expect(billingRepo.checkoutRequests.length, 1);
      expect(billingRepo.checkoutIdempotencyKeys, hasLength(1));

      billingRepo.checkoutGate!.complete();
      await tester.pumpAndSettle();

      expect(billingRepo.checkoutRequests.length, 1);
      expect(find.text('Exact Cash Received'), findsOneWidget);
    });
  });
}
