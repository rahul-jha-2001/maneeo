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

  testWidgets('empty waiting tab says Abhi koi order nahi', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Abhi koi order nahi'), findsOneWidget);
  });

  testWidgets('pull to refresh reloads', (tester) async {
    repo.onList = (_, _) async => OrderPage(items: [summary('a')]);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(repo.calls, hasLength(1));

    await tester.fling(find.text('Anita'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(repo.calls, hasLength(2));
  });

  testWidgets('the Done tab loads the closed statuses', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(repo.calls.last.statuses, contains(OrderStatus.completed));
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

    expect(age(const Duration(seconds: 30)), 'Abhi');
    expect(age(const Duration(minutes: 12)), '12 min');
    expect(age(const Duration(hours: 3)), '3 ghante');
    expect(age(const Duration(days: 2)), '2 din');
  });
}
