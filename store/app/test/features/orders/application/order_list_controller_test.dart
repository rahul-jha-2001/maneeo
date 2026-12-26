import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/orders/application/order_list_controller.dart';
import 'package:maneeo/features/orders/data/orders_repository.dart';
import 'package:maneeo/features/orders/domain/order.dart';

import '../order_fixtures.dart';

OrderSummary summary(String id, {int number = 1}) => OrderSummary(
  id: id,
  number: number,
  status: OrderStatus.placed,
  fulfilment: 'pickup',
  customerName: 'Anita',
  customerPhone: '+919876543210',
  placedTotalPaise: 5000,
  billTotalPaise: null,
  version: 1,
  createdAt: DateTime.utc(2026, 11, 1),
  lineCount: 1,
);

class FakeOrdersRepository implements OrdersRepository {
  final calls = <({List<OrderStatus> statuses, String? cursor})>[];
  Future<OrderPage> Function(List<OrderStatus>, String?) onList = (
    _,
    _,
  ) async => const OrderPage(items: []);

  @override
  Future<OrderPage> list({
    required List<OrderStatus> statuses,
    String? cursor,
  }) {
    calls.add((statuses: statuses, cursor: cursor));
    return onList(statuses, cursor);
  }

  @override
  Future<Order> get(String id) async => makeOrder(id: id, number: 7);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeOrdersRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = FakeOrdersRepository();
    container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
  });

  OrderListController controller() =>
      container.read(orderListControllerProvider.notifier);
  OrderListState state() => container.read(orderListControllerProvider);

  test('waiting tab asks for the five open statuses', () async {
    await controller().load();

    expect(repo.calls.single.statuses, [
      OrderStatus.placed,
      OrderStatus.accepted,
      OrderStatus.packed,
      OrderStatus.outForDelivery,
      OrderStatus.readyForPickup,
    ]);
    expect(repo.calls.single.cursor, isNull);
  });

  test('done tab asks for the four closed statuses', () async {
    controller().selectTab(OrdersTab.done);
    await controller().load();

    expect(state().tab, OrdersTab.done);
    expect(repo.calls.last.statuses, [
      OrderStatus.completed,
      OrderStatus.declined,
      OrderStatus.cancelled,
      OrderStatus.returned,
    ]);
  });

  test(
    'loadMore appends the next page and stops when there is no cursor',
    () async {
      repo.onList = (_, cursor) async => cursor == null
          ? OrderPage(items: [summary('a')], nextCursor: 'c1')
          : OrderPage(items: [summary('b')]);
      await controller().load();
      expect(state().nextCursor, 'c1');

      await controller().loadMore();
      expect(state().items.map((o) => o.id), ['a', 'b']);
      expect(state().nextCursor, isNull);
      expect(repo.calls.last.cursor, 'c1');

      await controller().loadMore();
      expect(repo.calls, hasLength(2));
    },
  );

  test('a failed load keeps the old items and sets error', () async {
    repo.onList = (_, _) async => OrderPage(items: [summary('a')]);
    await controller().load();

    repo.onList = (_, _) => Future.error(StateError('boom'));
    await controller().refresh();

    expect(state().items.map((o) => o.id), ['a']);
    expect(state().error, isA<StateError>());
    expect(state().loading, isFalse);
  });

  test('switching store resets the list', () async {
    repo.onList = (_, _) async => OrderPage(items: [summary('a')]);
    await controller().load();
    expect(state().items, isNotEmpty);

    container.read(selectedStoreIdProvider.notifier).setStoreId('s2');

    expect(state().items, isEmpty);
  });
}
