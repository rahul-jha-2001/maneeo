import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/presentation/packing_page.dart';

import '../order_fixtures.dart';

OrderLine _line(String id, String productId) => OrderLine(
  id: id,
  productId: productId,
  productName: 'Item $productId',
  sellingOptionId: 'so-$id',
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

    await tester.tap(find.byKey(packConfirmKey('l1')));
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);

    await tester.tap(find.byKey(packUnavailableKey('l2')));
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);

    await tester.tap(find.byKey(packSubmitKey));
    await tester.pumpAndSettle();

    expect(repo.packed?.map((l) => l.packedBaseQuantity), [2000, 0]);
    expect(repo.packed?.map((l) => l.confirmedBy), ['manual', null]);
    expect(find.byType(PackingPage), findsNothing);
  });
}
