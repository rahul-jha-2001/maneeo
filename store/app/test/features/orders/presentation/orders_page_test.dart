import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/presentation/order_labels.dart';
import 'package:maneeo/features/orders/presentation/orders_page.dart';
import 'package:maneeo/l10n/app_localizations_en.dart';

import '../application/order_list_controller_test.dart'
    show FakeOrdersRepository, summary;
import '../order_fixtures.dart' show FakeOrderSession;

void main() {
  late FakeOrdersRepository repo;

  setUp(() => repo = FakeOrdersRepository());

  Widget app() => ProviderScope(
    overrides: [
      ordersRepositoryProvider.overrideWithValue(repo),
      sessionControllerProvider.overrideWith(
        () => FakeOrderSession(const {'orders.manage'}),
      ),
    ],
    child: MaterialApp(theme: AppTheme.light(), home: const OrdersPage()),
  );

  testWidgets('rows show number, customer, fulfilment, total and status', (
    tester,
  ) async {
    repo.onList = (_, _) async => OrderPage(items: [summary('a', number: 12)]);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('#12'), findsOneWidget);
    expect(find.text('Anita'), findsOneWidget);
    expect(find.text('Pickup'), findsOneWidget);
    expect(find.text('₹50.00'), findsOneWidget);
    expect(find.text('Placed'), findsOneWidget);
  });

  testWidgets('empty waiting tab says No orders right now', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('No orders right now'), findsOneWidget);
  });

  testWidgets('pull to refresh reloads', (tester) async {
    repo.onList = (_, _) async => OrderPage(items: [summary('a')]);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    // The list and the Waiting tab count each read the first page.
    final before = repo.calls.length;

    await tester.fling(find.text('Anita'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(repo.calls.length, greaterThan(before));
  });

  testWidgets('the Done tab loads the closed statuses', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(
      repo.calls.any((c) => c.statuses.contains(OrderStatus.completed)),
      isTrue,
    );
  });

  testWidgets('tapping a row opens the order', (tester) async {
    repo.onList = (_, _) async => OrderPage(items: [summary('a', number: 7)]);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Anita'));
    await tester.pumpAndSettle();

    expect(find.text('#7'), findsOneWidget);
    expect(find.text('Atta'), findsOneWidget);
  });

  test('orderAge buckets', () {
    final l10n = AppLocalizationsEn();
    final now = DateTime.utc(2026, 11, 15, 12);
    String age(Duration d) => orderAge(l10n, now.subtract(d), now);

    expect(age(const Duration(seconds: 30)), 'Just now');
    expect(age(const Duration(minutes: 12)), '12 min ago');
    expect(age(const Duration(hours: 1)), '1 hr ago');
    expect(age(const Duration(hours: 3)), '3 hrs ago');
    expect(age(const Duration(days: 2)), '2 days ago');
  });

  test('displayPhone groups an Indian mobile number', () {
    expect(displayPhone('+919800000123'), '98000 00123');
    expect(displayPhone('+14155550100'), '+14155550100');
  });

  testWidgets('the Waiting tab shows its count', (tester) async {
    repo.onList = (_, _) async =>
        OrderPage(items: [summary('a'), summary('b')]);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Waiting (2)'), findsOneWidget);
  });

  testWidgets('an empty Waiting tab says where orders come from', (
    tester,
  ) async {
    repo.onList = (_, _) async => const OrderPage(items: []);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('No orders right now'), findsOneWidget);
    expect(find.text('New WhatsApp orders show up here.'), findsOneWidget);
  });
}
