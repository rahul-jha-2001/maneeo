import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/reserved_stock.dart';
import 'package:maneeo/features/billing/presentation/workspace/bill_cart.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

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

Widget _cart(
  Bill bill, {
  StockShortage? shortage,
  List<StockShortage> stockShortages = const [],
  bool canEdit = true,
  Map<String, ProductStockLevel> stockLevels = const {},
}) => MaterialApp(
  home: Scaffold(
    body: BillCart(
      bill: bill,
      stockShortage: shortage,
      stockShortages: stockShortages,
      stockLevels: stockLevels,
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
      'These items need 30 kg; the stock count says 25 kg',
    );
    expect(message, findsOneWidget);
    final bannerY = tester.getTopLeft(message).dy;
    final firstLineY = tester
        .getTopLeft(find.byKey(const ValueKey('cart-line-l-1')))
        .dy;
    expect(bannerY, lessThan(firstLineY));
  });

  testWidgets('a product already below zero reads as the stock count', (
    tester,
  ) async {
    await tester.pumpWidget(
      _cart(
        _bill(lines),
        shortage: const StockShortage(
          productId: 'rice',
          availableBaseQuantity: -2500,
          requiredBaseQuantity: 30000,
        ),
      ),
    );

    expect(
      find.text('These items need 30 kg; the stock count says -2.5 kg'),
      findsOneWidget,
    );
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
        RegExp('These items need 30 kg; the stock count says 25 kg'),
      ),
      findsWidgets,
    );
  });

  testWidgets(
    'marks lines for every short product when stockShortages has multiple items',
    (tester) async {
      await tester.pumpWidget(
        _cart(
          _bill(lines),
          stockShortages: const [
            _shortage,
            StockShortage(
              productId: 'salt',
              availableBaseQuantity: 0,
              requiredBaseQuantity: 1,
            ),
          ],
        ),
      );

      expect(find.byKey(const ValueKey('shortage-line-l-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('shortage-line-l-2')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shortage-line-l-other')),
        findsOneWidget,
      );
      expect(find.byKey(stockShortageBannerKey), findsOneWidget);
    },
  );

  group('reserved for orders', () {
    const reserved = 'Some of this stock is held for orders';

    testWidgets('every line of a product billed into reserved stock warns', (
      tester,
    ) async {
      await tester.pumpWidget(
        _cart(
          _bill(lines),
          // rice: 25 kg + 5 kg on the bill against 30 kg stock, 10 kg held.
          stockLevels: const {
            'rice': ProductStockLevel(stock: 30000, committed: 10000),
            'salt': ProductStockLevel(stock: 10, committed: 0),
          },
        ),
      );

      expect(find.text(reserved), findsNWidgets(2));
      expect(find.byKey(const ValueKey('reserved-line-l-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('reserved-line-l-other')), findsNothing);
    });

    testWidgets('no warning while the bill fits the free stock', (
      tester,
    ) async {
      await tester.pumpWidget(
        _cart(
          _bill(lines),
          stockLevels: const {
            'rice': ProductStockLevel(stock: 60000, committed: 10000),
          },
        ),
      );

      expect(find.text(reserved), findsNothing);
    });
  });
}
