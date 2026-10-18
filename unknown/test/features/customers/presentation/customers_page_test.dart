import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/presentation/workspace_page.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_theme.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/customers/application/customer_directory_controller.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';
import 'package:unknown/features/customers/presentation/customer_credit_card.dart';
import 'package:unknown/features/customers/presentation/customer_details_page.dart';
import 'package:unknown/features/customers/presentation/customers_page.dart';

import '../../../support/compact_device.dart';

void main() {
  late _FakeCustomerRepository repo;

  setUp(() => repo = _FakeCustomerRepository());

  Widget app({BillingRepository? billing}) {
    return ProviderScope(
      overrides: [
        customerRepositoryProvider.overrideWithValue(repo),
        customerDirectoryControllerProvider.overrideWith(
          () => CustomerDirectoryController(
            customerRepository: repo,
            searchDebounce: Duration.zero,
          ),
        ),
        if (billing != null)
          billingRepositoryProvider.overrideWithValue(billing),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const WorkspacePage(title: 'Customers', child: CustomersPage()),
      ),
    );
  }

  testWidgets('lists customers amount-first, highest credit first', (
    tester,
  ) async {
    repo.listResult = (_) async => CustomerPage(
      items: [
        _summary(
          'c-1',
          name: 'Anita Sharma',
          phone: '+919876543210',
          outstanding: 282000,
          bills: 2,
          overdue: 50000,
          overdueBills: 1,
          lastPurchase: DateTime.utc(2026, 10, 12),
        ),
        _summary('c-2', name: 'Ravi Patel'),
      ],
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('₹2,820.00'), findsOneWidget);
    expect(find.text('Outstanding credit'), findsOneWidget);
    expect(find.text('Anita Sharma'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(customerCreditCardKey('c-1')),
        matching: find.text('+919876543210'),
      ),
      findsOneWidget,
    );
    expect(find.text('Overdue ₹500.00'), findsOneWidget);
    expect(find.text('No credit due'), findsOneWidget);
    expect(find.byType(CustomerCreditCard), findsNWidgets(2));
    // Amount must be read before the name on every row.
    final amountTop = tester.getTopLeft(find.text('₹2,820.00')).dy;
    final nameTop = tester.getTopLeft(find.text('Anita Sharma')).dy;
    expect(amountTop, lessThan(nameTop));
  });

  testWidgets('shows a skeleton while the first page loads', (tester) async {
    final completer = Completer<CustomerPage>();
    repo.listResult = (_) => completer.future;

    await tester.pumpWidget(app());
    await tester.pump();

    expect(find.byKey(customersSkeletonKey), findsOneWidget);

    completer.complete(CustomerPage(items: [_summary('c-1')]));
    await tester.pumpAndSettle();
    expect(find.byKey(customersSkeletonKey), findsNothing);
  });

  testWidgets('shows an explanatory empty state when there are none', (
    tester,
  ) async {
    repo.listResult = (_) async => const CustomerPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.byKey(customersEmptyKey), findsOneWidget);
    expect(find.text('No customers yet'), findsOneWidget);
  });

  testWidgets('surfaces a load error inline and retries', (tester) async {
    repo.listResult = (_) =>
        Future.error(const NetworkUnavailableException('offline'));

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(customersErrorKey), findsOneWidget);
    expect(find.text('offline'), findsOneWidget);

    repo.listResult = (_) async => CustomerPage(items: [_summary('c-1')]);
    await tester.tap(find.byKey(customersRetryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(customersErrorKey), findsNothing);
    expect(find.text('Customer c-1'), findsOneWidget);
  });

  testWidgets('debounced search narrows by trimmed term', (tester) async {
    repo.listResult = (_) async => const CustomerPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(customersSearchFieldKey), '  Anita ');
    await tester.pumpAndSettle();

    expect(repo.queries.last.q, 'Anita');
    expect(find.text('No matching customers'), findsOneWidget);
  });

  testWidgets('credit filters narrow the query', (tester) async {
    repo.listResult = (_) async => const CustomerPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(customersCreditFilterKey(CustomerCreditState.overdue)),
    );
    await tester.pumpAndSettle();

    expect(repo.queries.last.creditState, CustomerCreditState.overdue);
  });

  testWidgets('the sort menu changes the query', (tester) async {
    repo.listResult = (_) async => const CustomerPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(customersSortButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(customersSortItemKey(CustomerSort.nameAsc)));
    await tester.pumpAndSettle();

    expect(repo.queries.last.sort, CustomerSort.nameAsc);
  });

  testWidgets('loads more customers from the footer without duplicates', (
    tester,
  ) async {
    repo.listResult = (query) async => query.cursor == null
        ? CustomerPage(items: [_summary('c-3')], nextCursor: 'c-3')
        : CustomerPage(items: [_summary('c-3'), _summary('c-2')]);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(customersLoadMoreKey));
    await tester.pumpAndSettle();

    expect(find.text('Customer c-2'), findsOneWidget);
    expect(find.byType(CustomerCreditCard), findsNWidgets(2));
    expect(repo.queries.map((query) => query.cursor), [null, 'c-3']);
  });

  testWidgets('a zero-credit customer never looks overdue', (tester) async {
    repo.listResult = (_) async => CustomerPage(
      items: [
        _summary('c-zero', name: 'No Credit', outstanding: 0),
        _summary(
          'c-over',
          name: 'Late Payer',
          outstanding: 40000,
          bills: 1,
          overdue: 40000,
          overdueBills: 1,
        ),
      ],
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(customerCreditCardKey('c-zero')),
        matching: find.textContaining('Overdue'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(customerCreditCardKey('c-over')),
        matching: find.textContaining('Overdue'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a null last purchase date renders safely', (tester) async {
    repo.listResult = (_) async =>
        CustomerPage(items: [_summary('c-1', name: 'Fresh Customer')]);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('No purchases yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('overdue meaning is exposed to assistive technology', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    repo.listResult = (_) async => CustomerPage(
      items: [
        _summary(
          'c-over',
          name: 'Overdue Customer',
          outstanding: 40000,
          bills: 1,
          overdue: 40000,
          overdueBills: 1,
        ),
      ],
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(RegExp('Overdue Customer.*overdue')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('opening a customer pushes Customer Details', (tester) async {
    repo.listResult = (_) async => CustomerPage(
      items: [_summary('c-1', name: 'Anita Sharma', outstanding: 1000)],
    );
    repo.summaryResult = (_) async =>
        _summary('c-1', name: 'Anita Sharma', outstanding: 1000);

    await tester.pumpWidget(app(billing: _FakeBillingRepository()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(customerCreditCardKey('c-1')));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerDetailsPage), findsOneWidget);
  });

  testWidgets('survives 360x640 at 200% text scale', (tester) async {
    repo.listResult = (_) async => CustomerPage(
      items: [
        _summary(
          'c-1',
          name: 'Anita Sharma Kumari Devi',
          phone: '+919876543210',
          outstanding: 12345678,
          bills: 12,
          overdue: 5000000,
          overdueBills: 4,
          lastPurchase: DateTime.utc(2026, 10, 12),
        ),
        _summary('c-2', name: 'Ravi Patel'),
      ],
    );

    await pumpCompactDevice(tester, app());

    expect(find.byType(CustomerCreditCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

CustomerSummary _summary(
  String id, {
  String? name,
  String phone = '+919876543210',
  int outstanding = 0,
  int bills = 0,
  int overdue = 0,
  int overdueBills = 0,
  DateTime? lastPurchase,
}) {
  return CustomerSummary(
    id: id,
    phoneNumber: phone,
    displayName: name ?? 'Customer $id',
    outstandingCreditPaise: outstanding,
    outstandingBillCount: bills,
    overdueCreditPaise: overdue,
    overdueBillCount: overdueBills,
    lastPurchaseAt: lastPurchase,
  );
}

class _FakeCustomerRepository implements CustomerRepository {
  Future<CustomerPage> Function(CustomerDirectoryQuery query)? listResult;
  Future<CustomerSummary> Function(String customerId)? summaryResult;
  final List<CustomerDirectoryQuery> queries = [];

  @override
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query) {
    queries.add(query);
    return listResult?.call(query) ??
        Future.value(const CustomerPage(items: []));
  }

  @override
  Future<CustomerSummary> getCustomerSummary(String customerId) {
    return summaryResult?.call(customerId) ??
        Future.error(UnimplementedError());
  }

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async => const BillPage(items: []);

  @override
  Future<Bill?> getById(String billId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
