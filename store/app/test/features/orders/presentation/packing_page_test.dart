import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/application/packing_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/presentation/packing_page.dart';

import '../order_fixtures.dart';

OrderLine _line(String id, String productId, {String kind = 'fixed'}) => OrderLine(
  id: id,
  productId: productId,
  productName: 'Item $productId',
  sellingOptionId: 'so-$id',
  sellingOptionLabel: kind == 'measured' ? 'kg' : '1 kg',
  sellingOptionKind: kind,
  productBaseUnit: 'g',
  baseUnitsPerInputUnit: 1000,
  baseQuantity: 2000,
  unitPricePaise: 2500,
  pricedBaseQuantity: 1000,
  lineTotalPaise: 5000,
  packedBaseQuantity: null,
  confirmedBy: null,
  availableBaseQuantity: 10000,
);

void main() {
  testWidgets('Packed button enables only when every line is done', (
    tester,
  ) async {
    final repo = DetailFakeRepository()
      ..order = makeOrder(
        status: OrderStatus.accepted,
        lines: [_line('l1', 'p1'), _line('l2', 'p2')],
      );
    final container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await container.read(orderDetailControllerProvider('o1').notifier).load();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PackingPage(orderId: 'o1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    bool enabled() =>
        tester.widget<FilledButton>(find.byKey(packSubmitKey)).onPressed !=
        null;
    expect(enabled(), isFalse);
    expect(find.text('0 of 2 checked'), findsOneWidget);

    await tester.tap(find.byKey(packConfirmKey('l1')));
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    expect(find.text('1 of 2 checked'), findsOneWidget);

    await tester.ensureVisible(find.byKey(packUnavailableKey('l2')));
    await tester.tap(find.byKey(packUnavailableKey('l2')));
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    expect(find.text('2 of 2 checked'), findsOneWidget);

    await tester.ensureVisible(find.byKey(packChangeKey('l2')));
    await tester.tap(find.byKey(packChangeKey('l2')));
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    expect(find.text('1 of 2 checked'), findsOneWidget);

    await tester.ensureVisible(find.byKey(packUnavailableKey('l2')));
    await tester.tap(find.byKey(packUnavailableKey('l2')));
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);

    await tester.tap(find.byKey(packSubmitKey));
    await tester.pumpAndSettle();

    expect(repo.packed?.map((l) => l.packedBaseQuantity), [2000, 0]);
    expect(repo.packed?.map((l) => l.confirmedBy), ['manual', null]);
    expect(find.byType(PackingPage), findsNothing);
  });

  Future<(DetailFakeRepository, ProviderContainer)> pumpPacking(
    WidgetTester tester,
  ) async {
    final repo = DetailFakeRepository()
      ..order = makeOrder(
        status: OrderStatus.accepted,
        lines: [_line('l1', 'p1')],
      );
    final container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await container.read(orderDetailControllerProvider('o1').notifier).load();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const PackingPage(orderId: 'o1'),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(packConfirmKey('l1')));
    await tester.pumpAndSettle();
    return (repo, container);
  }

  testWidgets('a failed pack is shown and the page stays open', (tester) async {
    final (repo, _) = await pumpPacking(tester);
    repo.failNextAction = Exception('offline');

    await tester.tap(find.byKey(packSubmitKey));
    await tester.pumpAndSettle();

    expect(find.text('Could not complete. Try again.'), findsOneWidget);
    expect(find.byType(PackingPage), findsOneWidget);
  });

  testWidgets('closing a new weight sheet leaves the item unchecked', (
    tester,
  ) async {
    final repo = DetailFakeRepository()
      ..order = makeOrder(
        status: OrderStatus.accepted,
        lines: [_line('l1', 'p1', kind: 'measured')],
      );
    final container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await container.read(orderDetailControllerProvider('o1').notifier).load();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PackingPage(orderId: 'o1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(packConfirmKey('l1')));
    await tester.pumpAndSettle();
    expect(find.byKey(packWeightFieldKey), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 1 checked'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byKey(packSubmitKey)).onPressed,
      isNull,
    );
  });

  testWidgets('a refusal that moved the order on leaves the page', (
    tester,
  ) async {
    final (repo, _) = await pumpPacking(tester);
    repo.failNextAction = const ConflictException();
    repo.order = makeOrder(status: OrderStatus.cancelled, version: 5);

    await tester.tap(find.byKey(packSubmitKey));
    await tester.pumpAndSettle();

    expect(find.byType(PackingPage), findsNothing);
  });

  testWidgets('Packed stays off and a hint shows when every line is missing', (
    tester,
  ) async {
    final (repo, _) = await pumpPacking(tester);
    // pumpPacking confirmed l1; mark it missing instead.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PackingPage)),
    );
    container
        .read(packingControllerProvider('o1').notifier)
        .markUnavailable('l1');
    await tester.pumpAndSettle();

    expect(
      tester.widget<FilledButton>(find.byKey(packSubmitKey)).onPressed,
      isNull,
    );
    expect(
      find.text('Nothing to pack. Use Cancel on the order instead.'),
      findsOneWidget,
    );
    expect(repo.packed, isNull);
  });

  testWidgets('nothing_packed from the server gets its own message', (
    tester,
  ) async {
    final (repo, _) = await pumpPacking(tester);
    repo.failNextAction = const ConflictException('nothing', 'nothing_packed');

    await tester.tap(find.byKey(packSubmitKey));
    await tester.pumpAndSettle();

    expect(
      find.text('Nothing was packed. Use Cancel on the order instead.'),
      findsOneWidget,
    );
  });

  testWidgets('invalid_packed_quantity gets its own message', (tester) async {
    final (repo, _) = await pumpPacking(tester);
    repo.failNextAction = const ValidationException(
      'bad',
      code: 'invalid_packed_quantity',
    );

    await tester.tap(find.byKey(packSubmitKey));
    await tester.pumpAndSettle();

    expect(
      find.text('A packed amount is more than is in stock or ordered.'),
      findsOneWidget,
    );
  });
}
