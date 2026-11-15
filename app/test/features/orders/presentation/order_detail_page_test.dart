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

  testWidgets('placed order shows Accept, Decline and Cancel for a manager', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byKey(orderActionKey(OrderAction.accept)), findsOneWidget);
    expect(find.byKey(orderActionKey(OrderAction.decline)), findsOneWidget);
    expect(find.byKey(orderActionKey(OrderAction.cancel)), findsOneWidget);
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

    expect(find.text('Kuch saman kam hai. Phir bhi accept karein?'), findsOne);
    expect(repo.keys, isEmpty);

    await tester.tap(find.byKey(orderConfirmYesKey));
    await tester.pumpAndSettle();
    expect(repo.keys, hasLength(1));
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
