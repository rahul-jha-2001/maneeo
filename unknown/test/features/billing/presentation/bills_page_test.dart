import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/presentation/workspace_page.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_theme.dart';
import 'package:unknown/features/billing/application/bill_history_controller.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bill_details_page.dart';
import 'package:unknown/features/billing/presentation/history/bill_history_card.dart';
import 'package:unknown/features/billing/presentation/history/bills_page.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

void main() {
  late _FakeBillingRepository repo;

  setUp(() => repo = _FakeBillingRepository());

  Widget app({ProductRepository? products}) {
    return ProviderScope(
      overrides: [
        billingRepositoryProvider.overrideWithValue(repo),
        billHistoryControllerProvider.overrideWith(
          () => BillHistoryController(
            billingRepository: repo,
            searchDebounce: Duration.zero,
          ),
        ),
        if (products != null)
          productRepositoryProvider.overrideWithValue(products),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const WorkspacePage(title: 'Bills', child: BillsPage()),
      ),
    );
  }

  testWidgets('lists bills newest first, amount first', (tester) async {
    repo.listResult = (_) async => BillPage(
      items: [
        _bill(12, totalPaise: 282000, customer: _anita),
        _bill(11, totalPaise: 90000, status: BillStatus.cancelled),
      ],
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('₹2,820.00'), findsOneWidget);
    expect(find.text('Bill #12'), findsOneWidget);
    expect(find.text('Bill #11'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Cash'), findsNWidgets(2));
    expect(find.text('Anita Sharma'), findsOneWidget);
    expect(find.byType(BillHistoryCard), findsNWidgets(2));
    // Newest bill must render above the older one.
    final firstTop = tester.getTopLeft(find.text('Bill #12')).dy;
    final secondTop = tester.getTopLeft(find.text('Bill #11')).dy;
    expect(firstTop, lessThan(secondTop));
  });

  testWidgets('shows a skeleton while the first page loads', (tester) async {
    final completer = Completer<BillPage>();
    repo.listResult = (_) => completer.future;

    await tester.pumpWidget(app());
    await tester.pump();

    expect(find.byKey(billsSkeletonKey), findsOneWidget);

    completer.complete(BillPage(items: [_bill(1, totalPaise: 1000)]));
    await tester.pumpAndSettle();
    expect(find.byKey(billsSkeletonKey), findsNothing);
  });

  testWidgets('shows an explanatory empty state when there are no bills', (
    tester,
  ) async {
    repo.listResult = (_) async => const BillPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.byKey(billsEmptyKey), findsOneWidget);
    expect(find.text('No bills yet'), findsOneWidget);
  });

  testWidgets('surfaces a load error inline and retries', (tester) async {
    repo.listResult = (_) =>
        Future.error(const NetworkUnavailableException('offline'));

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byKey(billsErrorKey), findsOneWidget);
    expect(find.text('offline'), findsOneWidget);

    repo.listResult = (_) async =>
        BillPage(items: [_bill(3, totalPaise: 5000)]);
    await tester.tap(find.byKey(billsRetryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(billsErrorKey), findsNothing);
    expect(find.text('Bill #3'), findsOneWidget);
  });

  testWidgets('debounced search narrows the list by number, name or phone', (
    tester,
  ) async {
    repo.listResult = (_) async => const BillPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(billsSearchFieldKey), '  12 ');
    await tester.pumpAndSettle();

    expect(repo.queries.last.search, '12');

    // A non-matching search still produces an empty state, never an error.
    expect(find.byKey(billsEmptyKey), findsOneWidget);
    expect(find.text('No matching bills'), findsOneWidget);
  });

  testWidgets('filters by status from the filter sheet', (tester) async {
    repo.listResult = (_) async => const BillPage(items: []);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(billsFilterButtonKey));
    await tester.pumpAndSettle();
    expect(find.byKey(billsFilterSheetKey), findsOneWidget);

    await tester.tap(find.byKey(billsStatusChipKey(BillStatus.completed)));
    await tester.pumpAndSettle();

    expect(repo.queries.last.status, 'completed');
  });

  testWidgets('clearing active filters resets the query', (tester) async {
    repo.listResult = (_) async => const BillPage(items: []);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(billsFilterButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(billsMethodChipKey(SettlementMethod.credit)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(repo.queries.last.method, SettlementMethod.credit);

    await tester.tap(find.byKey(billsActiveFilterClearKey));
    await tester.pumpAndSettle();

    expect(repo.queries.last.method, isNull);
    expect(repo.queries.last.status, isNull);
  });

  testWidgets('loads older bills from the footer without duplicates', (
    tester,
  ) async {
    repo.listResult = (query) async => query.cursor == null
        ? BillPage(items: [_bill(3, totalPaise: 300)], nextCursor: '3')
        : BillPage(items: [_bill(2, totalPaise: 200)]);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(billsLoadMoreKey));
    await tester.pumpAndSettle();

    expect(find.text('Bill #3'), findsOneWidget);
    expect(find.text('Bill #2'), findsOneWidget);
    expect(repo.queries.map((query) => query.cursor), [null, '3']);
  });

  testWidgets('opens the shared Bill Details when a bill is tapped', (
    tester,
  ) async {
    final bill = _bill(12, totalPaise: 282000, customer: _anita);
    repo.listResult = (_) async => BillPage(items: [bill]);
    repo.getByIdResult = (_) async => bill;

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bill #12'));
    await tester.pumpAndSettle();

    expect(find.byType(BillDetailsPage), findsOneWidget);
    expect(repo.getByIdCalls, ['bill-12']);
    expect(find.text('Total due'), findsWidgets);
  });

  testWidgets('never queries the live product catalog for history', (
    tester,
  ) async {
    repo.listResult = (_) async =>
        BillPage(items: [_bill(9, totalPaise: 1500, customer: _anita)]);

    await tester.pumpWidget(app(products: _TrackingProductRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Bill #9'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('survives 360x640 at 200% text scale', (tester) async {
    repo.listResult = (_) async => BillPage(
      items: [
        _bill(
          1234,
          totalPaise: 12345678,
          customer: const Customer(
            id: 'c-1',
            phoneNumber: '+919876543210',
            displayName: 'Anita Sharma Kumari Devi',
          ),
          settlement: _outstandingCredit(12345678),
        ),
        _bill(1233, totalPaise: 999999),
      ],
    );

    await pumpCompactDevice(tester, app());

    expect(find.byType(BillHistoryCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

const _anita = Customer(
  id: 'c-1',
  phoneNumber: '+919876543210',
  displayName: 'Anita Sharma',
);

Bill _bill(
  int number, {
  required int totalPaise,
  BillStatus status = BillStatus.completed,
  Customer? customer,
  BillSettlement? settlement,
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
    settlement: settlement ?? _cashSettlement(totalPaise),
  );
}

BillSettlement _cashSettlement(int totalPaise) => BillSettlement(
  id: 'set-1',
  method: SettlementMethod.cash,
  status: SettlementStatus.paid,
  amountDuePaise: totalPaise,
  amountTenderedPaise: totalPaise,
  changeDuePaise: 0,
  recordedByUserId: 'u-1',
  createdAt: DateTime(2026, 10, 12, 14, 30),
);

BillSettlement _outstandingCredit(int duePaise) => BillSettlement(
  id: 'set-credit',
  method: SettlementMethod.credit,
  status: SettlementStatus.outstanding,
  amountDuePaise: duePaise,
  amountTenderedPaise: 0,
  changeDuePaise: 0,
  recordedByUserId: 'u-1',
  createdAt: DateTime(2026, 10, 12, 14, 30),
  customerId: 'c-1',
  creditDueDate: DateTime(2026, 10, 20),
);

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  Future<BillPage> Function(BillHistoryQuery query)? listResult;
  Future<Bill?> Function(String billId)? getByIdResult;
  final List<BillHistoryQuery> queries = [];
  final List<String> getByIdCalls = [];

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) {
    queries.add(query);
    return listResult?.call(query) ?? Future.value(const BillPage(items: []));
  }

  @override
  Future<Bill?> getById(String billId) {
    getByIdCalls.add(billId);
    return getByIdResult?.call(billId) ?? Future.value(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TrackingProductRepository implements ProductRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError(
      'Bills history must not query the live product catalog',
    );
  }
}
