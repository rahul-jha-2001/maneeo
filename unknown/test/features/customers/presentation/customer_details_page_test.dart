import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/presentation/workspace_page.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_theme.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bill_details_page.dart';
import 'package:unknown/features/billing/presentation/history/bills_page.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';
import 'package:unknown/features/customers/presentation/customer_details_page.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

void main() {
  Widget app({
    required BillingRepository billing,
    required CustomerRepository customers,
    CustomerSummary? initialSummary,
    String customerId = 'c-1',
  }) {
    return ProviderScope(
      overrides: [
        billingRepositoryProvider.overrideWithValue(billing),
        customerRepositoryProvider.overrideWithValue(customers),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: CustomerDetailsPage(
          customerId: customerId,
          initialSummary: initialSummary,
        ),
      ),
    );
  }

  testWidgets('shows identity, credit summaries and newest-first history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(440, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final billing = _FakeBillingRepository()
      ..listResult = (_) async => BillPage(
        items: [
          _bill(12, totalPaise: 282000),
          _bill(11, totalPaise: 90000, status: BillStatus.cancelled),
        ],
      );
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary(
        outstanding: 282000,
        bills: 2,
        overdue: 50000,
        overdueBills: 1,
        lastPurchase: DateTime.utc(2026, 10, 12),
      );

    await tester.pumpWidget(app(billing: billing, customers: customers));
    await tester.pumpAndSettle();

    expect(find.text('Anita Sharma'), findsWidgets);
    expect(find.text('+919876543210'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(customerDetailsTotalKey)).data,
      '₹2,820.00',
    );
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('₹500.00'), findsOneWidget);
    expect(find.text('1 overdue bill'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('₹2,320.00'), findsOneWidget);
    expect(find.text('1 upcoming bill'), findsOneWidget);
    expect(find.text('Bill #12'), findsOneWidget);
    expect(find.text('Bill #11'), findsOneWidget);
    // Newest bill must render above the older one.
    final firstTop = tester.getTopLeft(find.text('Bill #12')).dy;
    final secondTop = tester.getTopLeft(find.text('Bill #11')).dy;
    expect(firstTop, lessThan(secondTop));
  });

  testWidgets('scopes the history query to this customer', (tester) async {
    final billing = _FakeBillingRepository()
      ..listResult = (_) async => const BillPage(items: []);
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary();

    await tester.pumpWidget(app(billing: billing, customers: customers));
    await tester.pumpAndSettle();

    expect(billing.queries, hasLength(1));
    expect(billing.queries.single.customerId, 'c-1');
  });

  testWidgets('shows an empty bill history state', (tester) async {
    final billing = _FakeBillingRepository()
      ..listResult = (_) async => const BillPage(items: []);
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary();

    await tester.pumpWidget(app(billing: billing, customers: customers));
    await tester.pumpAndSettle();

    expect(find.byKey(customerDetailsHistoryEmptyKey), findsOneWidget);
    expect(find.text('No bills yet'), findsOneWidget);
  });

  testWidgets('surfaces a history error and retries', (tester) async {
    final billing = _FakeBillingRepository()
      ..listResult = (_) =>
          Future.error(const NetworkUnavailableException('offline'));
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary();

    await tester.pumpWidget(app(billing: billing, customers: customers));
    await tester.pumpAndSettle();

    expect(find.byKey(customerDetailsHistoryErrorKey), findsOneWidget);
    expect(find.text('offline'), findsOneWidget);

    billing.listResult = (_) async =>
        BillPage(items: [_bill(12, totalPaise: 1000)]);
    await tester.tap(find.byKey(customerDetailsHistoryRetryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(customerDetailsHistoryErrorKey), findsNothing);
    expect(find.text('Bill #12'), findsOneWidget);
  });

  testWidgets('surfaces a summary error and retries', (tester) async {
    final billing = _FakeBillingRepository()
      ..listResult = (_) async => const BillPage(items: []);
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) =>
          Future.error(const NetworkUnavailableException('offline'));

    await tester.pumpWidget(app(billing: billing, customers: customers));
    await tester.pumpAndSettle();

    expect(find.byKey(customerDetailsErrorKey), findsOneWidget);

    customers.summaryResult = (_) async => _summary();
    await tester.tap(find.byKey(customerDetailsRetryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(customerDetailsErrorKey), findsNothing);
    expect(find.byKey(customerDetailsTotalKey), findsOneWidget);
  });

  testWidgets('the same BillDetailsPage opens from Customers and Bills', (
    tester,
  ) async {
    final bill = _bill(12, totalPaise: 282000, customer: _anita);
    final billing = _FakeBillingRepository()
      ..listResult = ((_) async => BillPage(items: [bill]))
      ..getByIdResult = ((_) async => bill);
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary();

    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(billing),
          customerRepositoryProvider.overrideWithValue(customers),
        ],
        child: MaterialApp(
          navigatorKey: navKey,
          theme: AppTheme.light(),
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Customers workspace path.
    unawaited(
      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const CustomerDetailsPage(customerId: 'c-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bill #12'));
    await tester.pumpAndSettle();
    expect(find.byType(BillDetailsPage), findsOneWidget);
    final fromCustomers = tester
        .widget(find.byType(BillDetailsPage))
        .runtimeType;
    await tester.pageBack();
    await tester.pumpAndSettle();
    navKey.currentState!.pop();
    await tester.pumpAndSettle();

    // Bills workspace path.
    unawaited(
      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const WorkspacePage(title: 'Bills', child: BillsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bill #12'));
    await tester.pumpAndSettle();
    expect(find.byType(BillDetailsPage), findsOneWidget);
    final fromBills = tester.widget(find.byType(BillDetailsPage)).runtimeType;

    expect(fromCustomers, fromBills);
  });

  testWidgets('switching store resets this customer history with no stale '
      'bills', (tester) async {
    final billing = _FakeBillingRepository()
      ..listResult = (_) async =>
          BillPage(items: [_bill(12, totalPaise: 282000)]);
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary();

    final container = ProviderContainer(
      overrides: [
        billingRepositoryProvider.overrideWithValue(billing),
        customerRepositoryProvider.overrideWithValue(customers),
      ],
    );
    addTearDown(container.dispose);
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: CustomerDetailsPage(
            customerId: 'c-1',
            initialSummary: _summary(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bill #12'), findsOneWidget);

    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
    await tester.pumpAndSettle();

    // The store-a bill must not linger: the scoped history resets and shows an
    // empty state rather than another store's cached bills.
    expect(find.text('Bill #12'), findsNothing);
    expect(find.byKey(customerDetailsHistoryEmptyKey), findsOneWidget);
    expect(billing.queries.every((query) => query.customerId == 'c-1'), isTrue);
  });

  testWidgets('survives 360x640 at 200% text scale', (tester) async {
    final billing = _FakeBillingRepository()
      ..listResult = (_) async => BillPage(
        items: [
          _bill(
            1234,
            totalPaise: 12345678,
            customer: const Customer(
              id: 'c-1',
              phoneNumber: '+919876543210',
              displayName: 'Anita Sharma Kumari Devi',
            ),
          ),
        ],
      );
    final customers = _FakeCustomerRepository()
      ..summaryResult = (_) async => _summary(
        name: 'Anita Sharma Kumari Devi',
        outstanding: 12345678,
        bills: 12,
        overdue: 5000000,
        overdueBills: 4,
        lastPurchase: DateTime.utc(2026, 10, 12),
      );

    await pumpCompactDevice(
      tester,
      app(billing: billing, customers: customers),
    );

    expect(find.byKey(customerDetailsTotalKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

const _anita = Customer(
  id: 'c-1',
  phoneNumber: '+919876543210',
  displayName: 'Anita Sharma',
);

CustomerSummary _summary({
  String name = 'Anita Sharma',
  int outstanding = 0,
  int bills = 0,
  int overdue = 0,
  int overdueBills = 0,
  DateTime? lastPurchase,
}) => CustomerSummary(
  id: 'c-1',
  phoneNumber: '+919876543210',
  displayName: name,
  outstandingCreditPaise: outstanding,
  outstandingBillCount: bills,
  overdueCreditPaise: overdue,
  overdueBillCount: overdueBills,
  lastPurchaseAt: lastPurchase,
);

Bill _bill(
  int number, {
  required int totalPaise,
  BillStatus status = BillStatus.completed,
  Customer? customer,
}) {
  return Bill(
    id: 'bill-$number',
    number: number,
    status: status,
    lines: [
      BillLine(
        id: 'line-$number',
        billId: 'bill-$number',
        productId: 'p-$number',
        productName: 'Rice',
        sellingOptionId: 'opt-$number',
        sellingOptionLabel: 'kg',
        baseUnitsPerInputUnit: 1000,
        baseQuantity: 1000,
        unitPricePaise: totalPaise,
        pricedBaseQuantity: 1000,
        lineTotalPaise: totalPaise,
        createdAt: DateTime(2026, 10, 12, 14),
        sellingOptionKind: SellingOptionKind.measured,
        productBaseUnit: BaseUnit.gram,
      ),
    ],
    createdAt: DateTime(2026, 10, 12, 14, 30),
    updatedAt: DateTime(2026, 10, 12, 14, 30),
    customer: customer,
    settlement: _cashSettlement(totalPaise),
  );
}

BillSettlement _cashSettlement(int totalPaise) => BillSettlement(
  id: 'set-$totalPaise',
  method: SettlementMethod.cash,
  status: SettlementStatus.paid,
  amountDuePaise: totalPaise,
  amountTenderedPaise: totalPaise,
  changeDuePaise: 0,
  recordedByUserId: 'u-1',
  createdAt: DateTime(2026, 10, 12, 14, 30),
);

class _FakeCustomerRepository implements CustomerRepository {
  Future<CustomerSummary> Function(String customerId)? summaryResult;

  @override
  Future<CustomerSummary> getCustomerSummary(String customerId) {
    return summaryResult?.call(customerId) ??
        Future.error(UnimplementedError());
  }

  @override
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query) async =>
      const CustomerPage(items: []);

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  Future<BillPage> Function(BillHistoryQuery query)? listResult;
  Future<Bill?> Function(String billId)? getByIdResult;
  final List<BillHistoryQuery> queries = [];

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) {
    queries.add(query);
    return listResult?.call(query) ?? Future.value(const BillPage(items: []));
  }

  @override
  Future<Bill?> getById(String billId) {
    return getByIdResult?.call(billId) ?? Future.value(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
