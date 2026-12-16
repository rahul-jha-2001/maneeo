import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';
import 'package:maneeo/features/orders/presentation/order_detail_page.dart';
import 'package:maneeo/features/orders/presentation/packing_page.dart';

import '../order_fixtures.dart';

void main() {
  late DetailFakeRepository repo;

  setUp(() => repo = DetailFakeRepository());

  Widget app({Set<String> permissions = const {'orders.manage'}}) =>
      ProviderScope(
        overrides: [
          ordersRepositoryProvider.overrideWithValue(repo),
          sessionControllerProvider.overrideWith(
            () => FakeOrderSession(permissions),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const OrderDetailPage(orderId: 'o1'),
        ),
      );

  Future<void> pumpApp(WidgetTester tester, {Set<String>? permissions}) async {
    await tester.pumpWidget(
      permissions == null ? app() : app(permissions: permissions),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows header, customer, lines and totals', (tester) async {
    await pumpApp(tester);

    expect(find.text('#7'), findsWidgets);
    expect(find.text('Anita'), findsOneWidget);
    expect(find.text('+919876543210'), findsOneWidget);
    expect(find.text('Atta'), findsOneWidget);
    expect(find.text('₹50.00'), findsWidgets);
  });

  testWidgets('completed credit order still shows its unpaid balance', (
    tester,
  ) async {
    repo.order = makeOrder(
      status: OrderStatus.completed,
      billTotalPaise: 5000,
      settlementMethod: 'credit',
      settlementStatus: 'outstanding',
    );
    await pumpApp(tester);

    expect(find.text('Outstanding'), findsOneWidget);
  });

  testWidgets('placed order shows Accept and Decline for a manager', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byKey(orderActionKey(OrderAction.accept)), findsOneWidget);
    expect(find.byKey(orderActionKey(OrderAction.decline)), findsOneWidget);
    expect(find.byKey(orderActionKey(OrderAction.cancel)), findsNothing);
  });

  testWidgets('no action buttons without orders.manage', (tester) async {
    await pumpApp(tester, permissions: {'orders.read'});

    expect(find.byKey(orderActionKey(OrderAction.accept)), findsNothing);
    expect(find.byKey(orderActionKey(OrderAction.decline)), findsNothing);
    expect(find.byKey(orderActionKey(OrderAction.cancel)), findsNothing);
  });

  testWidgets('decline needs a reason', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(orderActionKey(OrderAction.decline)));
    await tester.pumpAndSettle();
    final save = find.byKey(orderReasonSaveKey);
    expect(tester.widget<TextButton>(save).onPressed, isNull);

    await tester.enterText(find.byKey(orderReasonFieldKey), '   ');
    await tester.pump();
    expect(tester.widget<TextButton>(save).onPressed, isNull);

    await tester.enterText(find.byKey(orderReasonFieldKey), 'Out of stock');
    await tester.pump();
    expect(tester.widget<TextButton>(save).onPressed, isNotNull);

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.remarks.single, 'Out of stock');
    expect(find.text('Declined'), findsWidgets);
  });

  testWidgets('accept with shortages asks first', (tester) async {
    repo.order = makeOrder(
      shortages: const [
        Shortage(
          productId: 'p1',
          productName: 'Atta',
          required: 2000,
          available: 1000,
        ),
      ],
    );
    await pumpApp(tester);
    expect(find.text('Atta: 1 of 2 available'), findsOneWidget);

    await tester.tap(find.byKey(orderActionKey(OrderAction.accept)));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Stock count is lower than this order. You can still accept it; '
        'packing will take the count below zero.',
      ),
      findsOne,
    );
    expect(repo.keys, isEmpty);

    await tester.tap(find.byKey(orderConfirmYesKey));
    await tester.pumpAndSettle();
    expect(repo.keys, hasLength(1));
  });

  testWidgets('real-shaped placed order: confirm and list from line stock', (
    tester,
  ) async {
    repo.order = Order.fromJson({
      'id': 'o1',
      'number': 7,
      'status': 'placed',
      'fulfilment': 'pickup',
      'delivery_address': null,
      'payment_method': 'cash',
      'customer': {
        'id': 'c1',
        'phone_number': '+919876543210',
        'display_name': 'Anita',
      },
      'placed_total_paise': 5000,
      'bill_id': null,
      'bill_total_paise': null,
      'status_reason': null,
      'version': 1,
      'created_at': '2026-11-01T10:00:00Z',
      'updated_at': '2026-11-01T10:00:00Z',
      'lines': [
        {
          'id': 'l1',
          'product_id': 'p1',
          'product_name': 'Atta',
          'selling_option_id': 'so1',
          'selling_option_label': '1 kg',
          'selling_option_kind': 'fixed',
          'product_base_unit': 'g',
          'base_units_per_input_unit': 1000,
          'base_quantity': 2000,
          'unit_price_paise': 2500,
          'priced_base_quantity': 1000,
          'line_total_paise': 5000,
          'packed_base_quantity': null,
          'confirmed_by': null,
          'available_base_quantity': 1000,
        },
      ],
      'events': [],
      'shortages': [],
    });
    await pumpApp(tester);
    expect(find.text('Atta: 1 of 2 available'), findsOneWidget);

    await tester.tap(find.byKey(orderActionKey(OrderAction.accept)));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Stock count is lower than this order. You can still accept it; '
        'packing will take the count below zero.',
      ),
      findsOne,
    );
    expect(repo.keys, isEmpty);
  });

  testWidgets('history shows an unknown future status as raw text', (
    tester,
  ) async {
    repo.order = makeOrder(
      events: [
        OrderEvent(
          fromStatus: 'placed',
          toStatus: 'on_the_moon',
          action: 'launch',
          actorUserId: null,
          remark: null,
          createdAt: DateTime.utc(2026, 11, 1),
        ),
      ],
    );
    await pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('on_the_moon'), findsOneWidget);
  });

  testWidgets('history shows the acting user with the event time', (
    tester,
  ) async {
    repo.order = makeOrder(
      events: [
        OrderEvent(
          fromStatus: 'placed',
          toStatus: 'accepted',
          action: 'accept',
          actorUserId: 'u1',
          actorName: 'Test Owner',
          remark: null,
          createdAt: DateTime.utc(2026, 11, 1, 10),
        ),
      ],
    );
    await pumpApp(tester);

    expect(find.textContaining('Accepted · Test Owner ·'), findsOneWidget);
  });

  testWidgets('a negative available shows as 0', (tester) async {
    repo.order = makeOrder(
      lines: const [
        OrderLine(
          id: 'l1',
          productId: 'p1',
          productName: 'Atta',
          sellingOptionId: 'so1',
          sellingOptionLabel: '1 kg',
          sellingOptionKind: 'fixed',
          productBaseUnit: 'g',
          baseUnitsPerInputUnit: 1000,
          baseQuantity: 2000,
          unitPricePaise: 2500,
          pricedBaseQuantity: 1000,
          lineTotalPaise: 5000,
          packedBaseQuantity: null,
          confirmedBy: null,
          availableBaseQuantity: -500,
        ),
      ],
    );
    await pumpApp(tester);
    expect(find.text('Atta: 0 of 2 available'), findsOneWidget);
  });

  testWidgets('accept without shortages goes straight through', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(orderActionKey(OrderAction.accept)));
    await tester.pumpAndSettle();

    expect(repo.keys, hasLength(1));
  });

  testWidgets('hand over label depends on fulfilment', (tester) async {
    repo.order = makeOrder(status: OrderStatus.packed, fulfilment: 'delivery');
    await pumpApp(tester);
    expect(
      find.descendant(
        of: find.byKey(orderActionKey(OrderAction.handOver)),
        matching: find.text('Out for delivery'),
      ),
      findsOneWidget,
    );

    repo.order = makeOrder(status: OrderStatus.packed, fulfilment: 'pickup');
    await pumpApp(tester);
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester);
    expect(
      find.descendant(
        of: find.byKey(orderActionKey(OrderAction.handOver)),
        matching: find.text('Ready for pickup'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Pack opens the packing page; Paid shows once handed over', (
    tester,
  ) async {
    repo.order = makeOrder(status: OrderStatus.accepted);
    await pumpApp(tester, permissions: {'orders.manage', 'orders.pack'});
    await tester.tap(find.byKey(orderActionKey(OrderAction.pack)));
    await tester.pumpAndSettle();
    expect(find.byType(PackingPage), findsOneWidget);

    repo.order = makeOrder(status: OrderStatus.readyForPickup);
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester);
    expect(find.byKey(orderActionKey(OrderAction.pay)), findsOneWidget);
    expect(find.byKey(orderActionKey(OrderAction.returnOrder)), findsOne);
  });
}
