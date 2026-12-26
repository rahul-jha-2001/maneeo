import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';
import 'package:maneeo/features/orders/presentation/order_detail_page.dart';
import 'package:maneeo/features/orders/presentation/payment_sheet.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/billing/presentation/checkout/credit_checkout_view.dart';

import '../order_fixtures.dart';

void main() {
  late DetailFakeRepository repo;
  late _FakePaymentProfileRepository profileRepo;

  setUp(() {
    repo = DetailFakeRepository()
      ..order = makeOrder(
        status: OrderStatus.readyForPickup,
        billTotalPaise: 18000,
      );
    profileRepo = _FakePaymentProfileRepository();
  });

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ordersRepositoryProvider.overrideWithValue(repo),
          paymentProfileRepositoryProvider.overrideWithValue(profileRepo),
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

  testWidgets('cash has one received action and no amount entry', (
    tester,
  ) async {
    await openSheet(tester);
    expect(find.text('₹180.00'), findsWidgets);
    expect(find.text('Received ₹180.00'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(paymentCreditTabKey), findsOneWidget);
    expect(paidButton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();
    expect((repo.paid! as CashPayment).amountTenderedPaise, 18000);
  });

  testWidgets('UPI shows the store QR and records its generated reference', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.byKey(paymentUpiTabKey));
    await tester.pumpAndSettle();
    expect(find.byKey(paymentQrKey), findsOneWidget);
    expect(find.text('store@upi'), findsOneWidget);
    expect(find.text('Demo Shop'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(paidButton(tester).onPressed, isNotNull);
  });

  testWidgets('paid sends the chosen payment', (tester) async {
    await openSheet(tester);

    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();

    expect(repo.paid, isA<CashPayment>());
    expect((repo.paid! as CashPayment).amountTenderedPaise, 18000);
    expect(find.byKey(paymentConfirmKey), findsNothing);
  });

  testWidgets('paid sends the QR reference', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(paymentUpiTabKey));
    await tester.pumpAndSettle();
    expect(find.byKey(paymentQrKey), findsOneWidget);
    await tester.tap(find.byKey(paymentConfirmKey));
    await tester.pumpAndSettle();

    expect((repo.paid! as UpiPayment).reference, startsWith('ORDER-7-'));
  });

  testWidgets('UPI cannot be recorded without a store profile', (tester) async {
    profileRepo.configured = false;
    await openSheet(tester);
    await tester.tap(find.byKey(paymentUpiTabKey));
    await tester.pumpAndSettle();

    expect(find.byKey(paymentQrKey), findsNothing);
    expect(paidButton(tester).onPressed, isNull);
    expect(find.text('UPI has not been added'), findsOneWidget);
  });

  testWidgets('credit records the whole order against its customer', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.byKey(paymentCreditTabKey));
    await tester.pumpAndSettle();

    expect(find.text('Anita'), findsWidgets);
    expect(find.byKey(creditPhoneInputKey), findsOneWidget);
    expect(find.byKey(creditNoteInputKey), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(creditPhoneInputKey)).readOnly,
      isTrue,
    );
    await tester.enterText(find.byKey(creditNoteInputKey), 'Next week');
    await tester.ensureVisible(find.byKey(confirmCreditPaymentKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(confirmCreditPaymentKey));
    await tester.pumpAndSettle();
    expect(repo.paid, isA<CreditPayment>());
    expect((repo.paid! as CreditPayment).note, 'Next week');
  });
}

class _FakePaymentProfileRepository implements PaymentProfileRepository {
  bool configured = true;

  @override
  Future<StorePaymentProfile> getProfile() async => configured
      ? const StorePaymentProfile(
          version: 1,
          upiVpa: 'store@upi',
          upiPayeeName: 'Demo Shop',
        )
      : const StorePaymentProfile(version: 0);

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async => throw UnimplementedError();
}
