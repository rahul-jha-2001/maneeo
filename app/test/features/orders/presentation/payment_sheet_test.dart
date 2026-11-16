import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';
import 'package:maneeo/features/orders/presentation/order_detail_page.dart';
import 'package:maneeo/features/orders/presentation/payment_sheet.dart';

import '../order_fixtures.dart';

void main() {
  late DetailFakeRepository repo;

  setUp(() {
    repo = DetailFakeRepository()
      ..order = makeOrder(
        status: OrderStatus.readyForPickup,
        billTotalPaise: 18000,
      );
  });

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ordersRepositoryProvider.overrideWithValue(repo),
          sessionControllerProvider.overrideWith(
            () => FakeOrderSession(const {'orders.manage'}),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const OrderDetailPage(orderId: 'o1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(orderActionKey(OrderAction.pay)));
    await tester.pumpAndSettle();
  }

  FilledButton paidButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(paymentConfirmKey));

  testWidgets('cash below the total keeps Paid disabled', (tester) async {
    await openSheet(tester);
    expect(find.text('₹180.00'), findsWidgets);

    await tester.enterText(find.byKey(paymentCashFieldKey), '100');
    await tester.pump();

    expect(paidButton(tester).onPressed, isNull);
  });

  testWidgets('exact cash fills the full amount without typing', (tester) async {
    await openSheet(tester);

    await tester.tap(find.byKey(paymentExactCashKey));
    await tester.pump();

    expect(paidButton(tester).onPressed, isNotNull);
    expect(
      tester.widget<TextField>(find.byKey(paymentCashFieldKey)).controller!.text,
      '180',
    );
    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();
    expect((repo.paid! as CashPayment).amountTenderedPaise, 18000);
  });

  testWidgets('cash shows the change', (tester) async {
    await openSheet(tester);

    await tester.enterText(find.byKey(paymentCashFieldKey), '200');
    await tester.pump();

    expect(find.byKey(paymentChangeKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(paymentChangeKey),
        matching: find.textContaining('₹20.00'),
      ),
      findsOneWidget,
    );
    expect(paidButton(tester).onPressed, isNotNull);
  });

  testWidgets('upi needs a reference', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(paymentUpiTabKey));
    await tester.pumpAndSettle();

    expect(paidButton(tester).onPressed, isNull);
    await tester.enterText(find.byKey(paymentUpiFieldKey), '   ');
    await tester.pump();
    expect(paidButton(tester).onPressed, isNull);

    await tester.enterText(find.byKey(paymentUpiFieldKey), ' REF123 ');
    await tester.pump();
    expect(paidButton(tester).onPressed, isNotNull);
  });

  testWidgets('paid sends the chosen payment', (tester) async {
    await openSheet(tester);

    await tester.enterText(find.byKey(paymentCashFieldKey), '200');
    await tester.pump();
    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();

    expect(repo.paid, isA<CashPayment>());
    expect((repo.paid! as CashPayment).amountTenderedPaise, 20000);
    expect(find.byKey(paymentConfirmKey), findsNothing);
  });

  testWidgets('paid sends a trimmed UPI reference', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(paymentUpiTabKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(paymentUpiFieldKey), ' REF123 ');
    await tester.pump();
    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();

    expect((repo.paid! as UpiPayment).reference, 'REF123');
  });

  testWidgets('credit records the whole order against its customer', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.byKey(paymentCreditTabKey));
    await tester.pumpAndSettle();

    expect(find.text('Anita'), findsWidgets);
    expect(find.byKey(paymentCashFieldKey), findsNothing);
    expect(paidButton(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();
    expect(repo.paid, isA<CreditPayment>());
  });
}
