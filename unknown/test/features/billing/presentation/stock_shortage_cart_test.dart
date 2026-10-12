import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/bill_cart.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

BillLine _line(
  String id, {
  String productId = 'rice',
  String productName = 'Rice',
  int baseQuantity = 25000,
  SellingOptionKind kind = SellingOptionKind.fixed,
  String label = 'sack',
  int unitsPer = 25000,
}) {
  return BillLine(
    id: id,
    billId: 'b-1',
    productId: productId,
    productName: productName,
    sellingOptionId: 'opt-$id',
    sellingOptionLabel: label,
    baseUnitsPerInputUnit: unitsPer,
    baseQuantity: baseQuantity,
    unitPricePaise: 135000,
    pricedBaseQuantity: unitsPer,
    lineTotalPaise: 135000,
    createdAt: DateTime.utc(2026, 10, 12),
    sellingOptionKind: kind,
    productBaseUnit: BaseUnit.gram,
  );
}

Bill _bill(List<BillLine> lines) => Bill(
  id: 'b-1',
  number: 1,
  status: BillStatus.draft,
  version: 3,
  lines: lines,
  createdAt: DateTime.utc(2026, 10, 12),
  updatedAt: DateTime.utc(2026, 10, 12),
);

Widget _cart(Bill bill, {StockShortage? shortage, bool canEdit = true}) =>
    MaterialApp(
      home: Scaffold(
        body: BillCart(
          bill: bill,
          stockShortage: shortage,
          canEdit: canEdit,
          onIncrementLine: (_) {},
          onDecrementLine: (_) {},
          onEditQuantity: (_) {},
          onDeleteLine: (_) {},
        ),
      ),
    );

const _shortage = StockShortage(
  productId: 'rice',
  availableBaseQuantity: 25000,
  requiredBaseQuantity: 30000,
);

void main() {
  final lines = [
    _line('l-1'),
    _line('l-other', productId: 'salt', productName: 'Salt', baseQuantity: 1),
    _line(
      'l-2',
      baseQuantity: 5000,
      kind: SellingOptionKind.measured,
      label: 'kg',
      unitsPer: 1000,
    ),
  ];

  testWidgets('one aggregate message sits before the first matching line', (
    tester,
  ) async {
    await tester.pumpWidget(_cart(_bill(lines), shortage: _shortage));

    final message = find.text(
      'These items need 30 kg; only 25 kg is available',
    );
    expect(message, findsOneWidget);
    final bannerY = tester.getTopLeft(message).dy;
    final firstLineY = tester
        .getTopLeft(find.byKey(const ValueKey('cart-line-l-1')))
        .dy;
    expect(bannerY, lessThan(firstLineY));
  });

  testWidgets('every line of the short product is marked, others are not', (
    tester,
  ) async {
    await tester.pumpWidget(_cart(_bill(lines), shortage: _shortage));

    expect(find.byKey(const ValueKey('shortage-line-l-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('shortage-line-l-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('shortage-line-l-other')), findsNothing);
  });

  testWidgets('focus lands on the first editable matching quantity control', (
    tester,
  ) async {
    await tester.pumpWidget(_cart(_bill(lines), shortage: _shortage));
    await tester.pump();

    final first = tester.widget<InkWell>(
      find.byKey(const ValueKey('edit-quantity-line-l-1')),
    );
    expect(first.focusNode?.hasFocus, isTrue);
  });

  testWidgets('no focus is forced when the cart is read-only', (tester) async {
    await tester.pumpWidget(
      _cart(_bill(lines), shortage: _shortage, canEdit: false),
    );
    await tester.pump();

    final first = tester.widget<InkWell>(
      find.byKey(const ValueKey('edit-quantity-line-l-1')),
    );
    expect(first.focusNode?.hasFocus ?? false, isFalse);
  });

  testWidgets('no marker or message without a shortage', (tester) async {
    await tester.pumpWidget(_cart(_bill(lines)));

    expect(find.textContaining('These items need'), findsNothing);
    expect(find.byKey(const ValueKey('shortage-line-l-1')), findsNothing);
  });

  testWidgets('message is a live region and fits at 200% text on 360 x 640', (
    tester,
  ) async {
    await pumpCompactDevice(tester, _cart(_bill(lines), shortage: _shortage));

    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel(
        RegExp('These items need 30 kg; only 25 kg is available'),
      ),
      findsWidgets,
    );
  });
}
