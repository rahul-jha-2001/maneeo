import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_theme.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bill_details_page.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

void main() {
  testWidgets('renders a completed cash bill from its snapshot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _FakeBillingRepository()
      ..bill = _bill(
        status: BillStatus.completed,
        displayName: 'Counter 1',
        lines: [
          _line(name: 'Rice', lineTotalPaise: 12000, baseQuantity: 2000),
          _line(
            name: 'Sugar',
            lineTotalPaise: 270000,
            kind: SellingOptionKind.fixed,
            optionLabel: 'sack',
            baseQuantity: 2000,
            unitPricePaise: 135000,
          ),
        ],
        customer: _customer,
        settlement: _settlement(),
        completedAt: DateTime(2026, 10, 12, 14, 35),
      );
    final products = _TrackingProductRepository();

    await tester.pumpWidget(buildDetailsApp(billing: repo, products: products));
    await tester.pumpAndSettle();

    expect(find.text('Bill #12'), findsWidgets);
    expect(find.text('Counter 1'), findsOneWidget);
    expect(find.byKey(billDetailsTotalKey), findsOneWidget);
    // 12,000 + 270,000 paise = ₹2,820.00
    expect(find.text('₹2,820.00'), findsWidgets);
    expect(find.text('Anita Sharma'), findsOneWidget);
    expect(find.text('+919876543210'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('₹50.00'), findsOneWidget);
    expect(find.text('₹5.00'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('2 kg at ₹60/kg'), findsOneWidget);
    expect(find.text('Sugar'), findsOneWidget);
    expect(find.textContaining('sack'), findsOneWidget);

    expect(repo.getByIdCalls, ['bill-1']);
    expect(products.calls, 0);
  });

  testWidgets('renders a UPI bill with its reference', (tester) async {
    final repo = _FakeBillingRepository()
      ..bill = _bill(
        lines: [_line(name: 'Oil', lineTotalPaise: 90000)],
        settlement: _settlement(
          method: SettlementMethod.upi,
          upiReference: 'UPI-7766',
        ),
      );

    await tester.pumpWidget(buildDetailsApp(billing: repo));
    await tester.pumpAndSettle();

    expect(find.text('UPI'), findsOneWidget);
    expect(find.text('Reference'), findsOneWidget);
    expect(find.text('UPI-7766'), findsOneWidget);
    expect(find.text('Tendered'), findsNothing);
  });

  testWidgets('renders credit due date and note', (tester) async {
    final repo = _FakeBillingRepository()
      ..bill = _bill(
        lines: [_line(name: 'Atta', lineTotalPaise: 50000)],
        settlement: _settlement(
          method: SettlementMethod.credit,
          status: SettlementStatus.outstanding,
          amountTenderedPaise: 0,
          changeDuePaise: 0,
          creditDueDate: DateTime(2026, 10, 20),
          note: 'promised on salary day',
        ),
      );

    await tester.pumpWidget(buildDetailsApp(billing: repo));
    await tester.pumpAndSettle();

    expect(find.text('Credit'), findsOneWidget);
    expect(find.text('Outstanding'), findsOneWidget);
    expect(find.text('20 Oct 2026'), findsOneWidget);
    expect(find.text('promised on salary day'), findsOneWidget);
  });

  testWidgets('renders a cancelled bill with no settlement or items', (
    tester,
  ) async {
    final repo = _FakeBillingRepository()
      ..bill = _bill(status: BillStatus.cancelled);

    await tester.pumpWidget(buildDetailsApp(billing: repo));
    await tester.pumpAndSettle();

    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Payment'), findsNothing);
    expect(find.text('Customer'), findsNothing);
    expect(find.text('No items on this bill.'), findsOneWidget);
  });

  testWidgets('shows a loading state until the snapshot arrives', (
    tester,
  ) async {
    final completer = Completer<Bill?>();
    final repo = _FakeBillingRepository()..onGetById = (_) => completer.future;

    await tester.pumpWidget(buildDetailsApp(billing: repo));
    await tester.pump();
    expect(find.byKey(billDetailsLoadingKey), findsOneWidget);

    completer.complete(
      _bill(lines: [_line(name: 'Rice', lineTotalPaise: 12000)]),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(billDetailsLoadingKey), findsNothing);
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets('surfaces a load error and retries', (tester) async {
    final repo = _FakeBillingRepository()
      ..error = const NetworkUnavailableException('offline');

    await tester.pumpWidget(buildDetailsApp(billing: repo));
    await tester.pumpAndSettle();
    expect(find.byKey(billDetailsErrorKey), findsOneWidget);
    expect(find.text('offline'), findsOneWidget);

    repo
      ..error = null
      ..bill = _bill(lines: [_line(name: 'Rice', lineTotalPaise: 12000)]);
    await tester.tap(find.byKey(billDetailsRetryKey));
    await tester.pumpAndSettle();

    expect(find.byKey(billDetailsErrorKey), findsNothing);
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets('shows the cached snapshot immediately and refreshes it', (
    tester,
  ) async {
    final completer = Completer<Bill?>();
    final repo = _FakeBillingRepository()..onGetById = (_) => completer.future;
    final cached = _bill(
      number: 1,
      lines: [_line(name: 'Cached', lineTotalPaise: 100)],
    );

    await tester.pumpWidget(
      buildDetailsApp(billing: repo, initialBill: cached),
    );
    await tester.pump();

    expect(find.text('Bill #1'), findsWidgets);
    expect(find.text('Cached'), findsOneWidget);
    expect(find.byKey(billDetailsLoadingKey), findsNothing);

    completer.complete(
      _bill(number: 2, lines: [_line(name: 'Fresh', lineTotalPaise: 200)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bill #2'), findsWidgets);
    expect(find.text('Fresh'), findsOneWidget);
    expect(find.text('Cached'), findsNothing);
  });

  testWidgets('shows not-found when the snapshot is missing', (tester) async {
    final repo = _FakeBillingRepository()..bill = null;

    await tester.pumpWidget(buildDetailsApp(billing: repo));
    await tester.pumpAndSettle();

    expect(find.byKey(billDetailsErrorKey), findsOneWidget);
    expect(find.text('This bill could not be found.'), findsOneWidget);
  });

  testWidgets('survives 360x640 at 200% text scale', (tester) async {
    final repo = _FakeBillingRepository()
      ..bill = _bill(
        displayName: 'A very long counter name that should still wrap cleanly',
        lines: [
          _line(
            name: 'Premium Basmati Rice Extra Long Grain',
            lineTotalPaise: 123456,
          ),
          _line(
            name: 'Sugar',
            lineTotalPaise: 270000,
            kind: SellingOptionKind.fixed,
            optionLabel: 'sack',
            baseQuantity: 2000,
            unitPricePaise: 135000,
          ),
        ],
        customer: const Customer(
          id: 'c-1',
          phoneNumber: '+919876543210',
          displayName: 'Anita Sharma Kumari',
        ),
        settlement: _settlement(
          method: SettlementMethod.credit,
          status: SettlementStatus.outstanding,
          amountTenderedPaise: 0,
          changeDuePaise: 0,
          creditDueDate: DateTime(2026, 10, 20),
          note: 'promised on salary day after the monthly settlement',
        ),
      );

    await pumpCompactDevice(tester, buildDetailsApp(billing: repo));

    expect(find.byKey(billDetailsTotalKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget buildDetailsApp({
  required BillingRepository billing,
  ProductRepository? products,
  String billId = 'bill-1',
  Bill? initialBill,
}) {
  return ProviderScope(
    overrides: [
      billingRepositoryProvider.overrideWithValue(billing),
      if (products != null)
        productRepositoryProvider.overrideWithValue(products),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: BillDetailsPage(billId: billId, initialBill: initialBill),
    ),
  );
}

const _customer = Customer(
  id: 'c-1',
  phoneNumber: '+919876543210',
  displayName: 'Anita Sharma',
);

Bill _bill({
  String id = 'bill-1',
  int number = 12,
  BillStatus status = BillStatus.completed,
  List<BillLine> lines = const [],
  Customer? customer,
  BillSettlement? settlement,
  String? displayName,
  DateTime? createdAt,
  DateTime? completedAt,
}) => Bill(
  id: id,
  number: number,
  status: status,
  lines: lines,
  createdAt: createdAt ?? DateTime(2026, 10, 12, 14, 30),
  updatedAt: createdAt ?? DateTime(2026, 10, 12, 14, 30),
  completedAt: completedAt,
  displayName: displayName,
  customer: customer,
  settlement: settlement,
);

BillLine _line({
  required String name,
  required int lineTotalPaise,
  int baseQuantity = 1000,
  BaseUnit baseUnit = BaseUnit.gram,
  SellingOptionKind kind = SellingOptionKind.measured,
  String optionLabel = 'kg',
  int unitPricePaise = 6000,
  int pricedBaseQuantity = 1000,
  int baseUnitsPerInputUnit = 1000,
}) => BillLine(
  id: 'line-$name',
  billId: 'bill-1',
  productId: 'p-$name',
  productName: name,
  sellingOptionId: 'opt-$name',
  sellingOptionLabel: optionLabel,
  baseUnitsPerInputUnit: baseUnitsPerInputUnit,
  baseQuantity: baseQuantity,
  unitPricePaise: unitPricePaise,
  pricedBaseQuantity: pricedBaseQuantity,
  lineTotalPaise: lineTotalPaise,
  createdAt: DateTime(2026, 10, 12, 14, 0),
  sellingOptionKind: kind,
  productBaseUnit: baseUnit,
);

BillSettlement _settlement({
  SettlementMethod method = SettlementMethod.cash,
  SettlementStatus status = SettlementStatus.paid,
  int amountDuePaise = 282000,
  int amountTenderedPaise = 5000,
  int changeDuePaise = 500,
  String? upiReference,
  DateTime? creditDueDate,
  String? note,
}) => BillSettlement(
  id: 'set-1',
  method: method,
  status: status,
  amountDuePaise: amountDuePaise,
  amountTenderedPaise: amountTenderedPaise,
  changeDuePaise: changeDuePaise,
  recordedByUserId: 'u-1',
  createdAt: DateTime(2026, 10, 12, 14, 30),
  customerId: 'c-1',
  upiReference: upiReference,
  creditDueDate: creditDueDate,
  note: note,
);

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  Bill? bill;
  Object? error;
  Future<Bill?> Function(String billId)? onGetById;
  final List<String> getByIdCalls = [];

  @override
  Future<Bill?> getById(String billId) {
    getByIdCalls.add(billId);
    if (onGetById != null) return onGetById!(billId);
    if (error != null) return Future.error(error!);
    return Future.value(bill);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TrackingProductRepository implements ProductRepository {
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    throw UnsupportedError(
      'Bill Details must not query the live product catalog',
    );
  }
}
