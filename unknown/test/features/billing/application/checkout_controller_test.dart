import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  late _MockBillingRepo billingRepo;
  late _MockCustomerRepo customerRepo;
  late _MockPaymentProfileRepo profileRepo;
  late CheckoutController controller;
  late ProviderContainer container;
  late Bill testBill;

  setUp(() {
    billingRepo = _MockBillingRepo();
    customerRepo = _MockCustomerRepo();
    profileRepo = _MockPaymentProfileRepo();

    container = ProviderContainer(
      overrides: [
        checkoutControllerProvider.overrideWith(
          () => CheckoutController(
            billingRepository: billingRepo,
            customerRepository: customerRepo,
            paymentProfileRepository: profileRepo,
          ),
        ),
      ],
    );
    controller = container.read(checkoutControllerProvider.notifier);

    testBill = Bill(
      id: 'b-1',
      number: 1,
      status: BillStatus.draft,
      version: 1,
      lines: [
        BillLine(
          id: 'l-1',
          billId: 'b-1',
          productId: 'p-1',
          productName: 'Item 1',
          sellingOptionId: 'opt-1',
          sellingOptionLabel: 'piece',
          baseUnitsPerInputUnit: 1,
          baseQuantity: 1,
          unitPricePaise: 2500, // ₹25.00
          pricedBaseQuantity: 1,
          lineTotalPaise: 2500,
          createdAt: DateTime.utc(2026, 10, 1),
          sellingOptionKind: SellingOptionKind.fixed,
          productBaseUnit: BaseUnit.piece,
        ),
      ],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
  });

  tearDown(() => container.dispose());

  test(
    'open snapshots bill with no preselected method and causes no mutation',
    () async {
      await controller.open(testBill);

      expect(controller.state.isOpen, isTrue);
      expect(controller.state.status, CheckoutStatus.selectingMethod);
      expect(controller.state.bill?.id, 'b-1');
      expect(controller.state.bill?.totalPaise, 2500);
      expect(controller.state.cashTenderedPaise, 2500);
      expect(billingRepo.checkoutCalls, isEmpty);
    },
  );

  test('store switch discards a delayed payment profile response', () async {
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');
    final profileCompleter = Completer<StorePaymentProfile>();
    profileRepo.customGet = () => profileCompleter.future;

    final pendingOpen = controller.open(testBill);
    await Future<void>.delayed(Duration.zero);
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');

    profileCompleter.complete(
      const StorePaymentProfile(
        version: 1,
        upiVpa: 'old-store@upi',
        upiPayeeName: 'Old Store',
      ),
    );
    await pendingOpen;

    expect(controller.state.status, CheckoutStatus.closed);
    expect(controller.state.paymentProfile, isNull);
  });

  test('store switch discards a delayed customer lookup response', () async {
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');
    await controller.open(testBill);
    controller.selectCredit();

    final lookupCompleter = Completer<Customer?>();
    customerRepo.customLookup = (_) => lookupCompleter.future;
    await controller.updateCreditPhone('9876543210');
    await Future<void>.delayed(const Duration(milliseconds: 350));

    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
    lookupCompleter.complete(
      const Customer(
        id: 'old-customer',
        phoneNumber: '+919876543210',
        displayName: 'Old Store Customer',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.status, CheckoutStatus.closed);
    expect(controller.state.matchedCustomer, isNull);
    expect(controller.state.creditName, isEmpty);
  });

  test('store switch discards a delayed checkout completion', () async {
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');
    await controller.open(testBill);
    controller.selectCash();

    final checkoutCompleter = Completer<Bill>();
    billingRepo.customCheckout = () => checkoutCompleter.future;
    final pendingSubmit = controller.submit();
    await Future<void>.delayed(Duration.zero);

    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
    checkoutCompleter.complete(
      testBill.copyWith(status: BillStatus.completed, version: 2),
    );
    await pendingSubmit;

    expect(controller.state.status, CheckoutStatus.closed);
    expect(controller.state.completedBill, isNull);
  });

  test(
    'cash editing pre-fills total and computes change due correctly',
    () async {
      await controller.open(testBill);
      controller.selectCash();

      expect(controller.state.status, CheckoutStatus.cashEditing);
      expect(controller.state.changeDuePaise, 0);

      // Enter 30 rupees (3000 paise)
      controller.updateCashReceived('30');
      expect(controller.state.cashTenderedPaise, 3000);
      expect(controller.state.changeDuePaise, 500); // ₹5.00 change
      expect(controller.state.isCashValid, isTrue);

      // Enter 20 rupees (less than 2500 paise total)
      controller.updateCashReceived('20');
      expect(controller.state.cashTenderedPaise, 2000);
      expect(controller.state.changeDuePaise, 0);
      expect(controller.state.isCashValid, isFalse);
    },
  );

  test('UPI selection builds deterministic reference and upi payload when profile exists', () async {
    profileRepo.profile = const StorePaymentProfile(
      version: 1,
      upiVpa: 'shop@icici',
      upiPayeeName: 'Kirana Shop',
    );

    await controller.open(testBill);
    await controller.selectUpi();

    expect(controller.state.status, CheckoutStatus.upiWaiting);
    expect(controller.state.upiReference, startsWith('BILL-1-'));
    expect(controller.state.upiPayload, contains('pa=shop%40icici'));
    expect(controller.state.upiPayload, contains('am=25.00'));
    expect(controller.state.upiPayload, contains('cu=INR'));
  });

  test(
    'credit phone debounces customer lookup and fills name if found',
    () async {
      customerRepo.customer = const Customer(
        id: 'cust-1',
        phoneNumber: '+919876543210',
        displayName: 'Ramesh Patel',
      );

      await controller.open(testBill);
      controller.selectCredit();

      await controller.updateCreditPhone('9876543210');
      // Wait for 350ms debounce
      await Future<void>.delayed(const Duration(milliseconds: 350));

      expect(controller.state.creditName, 'Ramesh Patel');
      expect(controller.state.matchedCustomer?.id, 'cust-1');
    },
  );

  test(
    'submitting cash checkout succeeds and transitions to paidSuccess',
    () async {
      await controller.open(testBill);
      controller.selectCash();
      controller.updateCashReceived('30');

      await controller.submit();

      expect(controller.state.status, CheckoutStatus.paidSuccess);
      expect(billingRepo.checkoutCalls, hasLength(1));
      final req =
          billingRepo.checkoutCalls.first.request as CashCheckoutRequest;
      expect(req.amountTenderedPaise, 3000);
    },
  );

  test(
    'network failure retains idempotency key and allows retry with same key',
    () async {
      billingRepo.throwNetworkError = true;

      await controller.open(testBill);
      controller.selectCash();
      controller.updateCashReceived('50');

      await controller.submit();

      expect(controller.state.status, CheckoutStatus.recoverableFailure);
      expect(billingRepo.checkoutKeys, hasLength(1));
      final firstKey = billingRepo.checkoutKeys.first;

      // Retry should reuse the identical key
      billingRepo.throwNetworkError = false;
      await controller.retry();

      expect(controller.state.status, CheckoutStatus.paidSuccess);
      expect(billingRepo.checkoutKeys, hasLength(2));
      expect(billingRepo.checkoutKeys[1], firstKey);
    },
  );

  test('changing tender creates a new idempotency key', () async {
    billingRepo.throwNetworkError = true;

    await controller.open(testBill);
    controller.selectCash();
    controller.updateCashReceived('50');
    await controller.submit();
    final firstKey = billingRepo.checkoutKeys.first;

    // Change tender to 60
    controller.updateCashReceived('60');
    billingRepo.throwNetworkError = false;
    await controller.submit();

    final secondKey = billingRepo.checkoutKeys.last;
    expect(secondKey, isNot(firstKey));
    expect(controller.state.status, CheckoutStatus.paidSuccess);
  });

  test('version conflict closes checkout and reports reload notice', () async {
    billingRepo.throwVersionConflict = true;

    await controller.open(testBill);
    controller.selectCash();
    await controller.submit();

    expect(controller.state.status, CheckoutStatus.closed);
    expect(controller.state.errorMessage, contains('Bill changed'));
  });

  group('stock shortage', () {
    test('ends in a terminal shortage result for the captured bill', () async {
      billingRepo.throwInsufficientStock = true;

      await controller.open(testBill);
      controller.selectCash();
      await controller.submit();

      final state = controller.state;
      expect(state.status, CheckoutStatus.stockShortage);
      expect(state.shortageBillId, 'b-1');
      expect(state.stockShortage?.productId, 'p-1');
      expect(state.stockShortage?.availableBaseQuantity, 0);
      expect(state.stockShortage?.requiredBaseQuantity, 1);
      expect(state.bill?.id, 'b-1');
      expect(state.bill?.lines, hasLength(1));
      expect(state.errorMessage, isNull);
    });

    test(
      'same payload retry keeps the key, changed bill gets a new one',
      () async {
        billingRepo.throwInsufficientStock = true;
        await controller.open(testBill);
        controller.selectCash();
        await controller.submit();
        final firstKey = billingRepo.checkoutKeys.single;

        await controller.open(testBill);
        controller.selectCash();
        await controller.submit();
        expect(billingRepo.checkoutKeys.last, firstKey);

        await controller.open(testBill.copyWith(version: 2));
        controller.selectCash();
        await controller.submit();
        expect(billingRepo.checkoutKeys.last, isNot(firstKey));
      },
    );

    test('other terminal failures keep their previous behaviour', () async {
      billingRepo.throwVersionConflict = true;

      await controller.open(testBill);
      controller.selectCash();
      await controller.submit();

      expect(controller.state.status, CheckoutStatus.closed);
      expect(controller.state.stockShortage, isNull);
    });
  });
}

class _MockBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  final List<
    ({String billId, int version, CheckoutRequest request, String key})
  >
  checkoutCalls = [];
  final List<String> checkoutKeys = [];
  bool throwNetworkError = false;
  bool throwVersionConflict = false;
  bool throwInsufficientStock = false;
  Future<Bill> Function()? customCheckout;

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    checkoutCalls.add((
      billId: billId,
      version: billVersion,
      request: request,
      key: idempotencyKey,
    ));
    checkoutKeys.add(idempotencyKey);

    if (customCheckout != null) return customCheckout!();

    if (throwNetworkError) {
      throw const NetworkUnavailableException('Connection timed out');
    }
    if (throwVersionConflict) {
      throw const VersionConflictException('Conflict');
    }
    if (throwInsufficientStock) {
      throw const InsufficientStockException(
        'Insufficient stock for Item 1',
        shortage: StockShortage(
          productId: 'p-1',
          availableBaseQuantity: 0,
          requiredBaseQuantity: 1,
        ),
      );
    }

    return Bill(
      id: billId,
      number: 1,
      status: BillStatus.completed,
      version: billVersion + 1,
      lines: const [],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockCustomerRepo implements CustomerRepository {
  Customer? customer;
  Future<Customer?> Function(String phone)? customLookup;

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async {
    if (customLookup != null) return customLookup!(e164Phone);
    return customer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockPaymentProfileRepo implements PaymentProfileRepository {
  StorePaymentProfile? profile;
  Future<StorePaymentProfile> Function()? customGet;

  @override
  Future<StorePaymentProfile> getProfile() async {
    if (customGet != null) return customGet!();
    return profile ?? const StorePaymentProfile(version: 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
