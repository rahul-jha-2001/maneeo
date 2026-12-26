import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';

import '../order_fixtures.dart';

void main() {
  late DetailFakeRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = DetailFakeRepository();
    container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
  });

  OrderDetailController controller() =>
      container.read(orderDetailControllerProvider('o1').notifier);
  OrderDetailState state() =>
      container.read(orderDetailControllerProvider('o1'));

  test('load fetches the order', () async {
    await controller().load();
    expect(state().order?.id, 'o1');
    expect(state().busy, isFalse);
  });

  test('accept replaces the order and refreshes the list', () async {
    var listCalls = 0;
    final listRepo = _CountingRepo(repo, () => listCalls++);
    final c = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(listRepo)],
    );
    addTearDown(c.dispose);
    final n = c.read(orderDetailControllerProvider('o1').notifier);
    await n.load();

    await n.run(OrderAction.accept);

    expect(
      c.read(orderDetailControllerProvider('o1')).order?.status,
      OrderStatus.accepted,
    );
    expect(c.read(orderDetailControllerProvider('o1')).order?.version, 2);
    expect(listCalls, 1);
  });

  test('test_retry_reuses_the_idempotency_key', () async {
    await controller().load();
    repo.failNextAction = const NetworkUnavailableException();

    await controller().run(OrderAction.accept);
    expect(state().error, isA<NetworkUnavailableException>());
    expect(state().order?.status, OrderStatus.placed);
    await controller().run(OrderAction.accept);

    expect(repo.keys, hasLength(2));
    expect(repo.keys[0], repo.keys[1]);
    expect(state().error, isNull);
  });

  test('a different action gets a different key', () async {
    await controller().load();
    repo.failNextAction = const NetworkUnavailableException();
    await controller().run(OrderAction.accept);
    await controller().run(OrderAction.decline, remark: 'out of stock');

    expect(repo.keys[0], isNot(repo.keys[1]));
    expect(repo.remarks[1], 'out of stock');
  });

  test('a retry with a different reason gets a new key', () async {
    await controller().load();
    repo.failNextAction = const NetworkUnavailableException();
    await controller().run(OrderAction.decline, remark: 'first');
    await controller().run(OrderAction.decline, remark: 'second');

    expect(repo.keys[0], isNot(repo.keys[1]));
  });

  test('a refused action reloads so no stale buttons remain', () async {
    await controller().load();
    final before = repo.getCalls;
    repo.order = makeOrder(version: 4, status: OrderStatus.cancelled);
    repo.failNextAction = const ConflictException();

    await controller().run(OrderAction.accept);

    expect(repo.getCalls, before + 1);
    expect(state().order?.status, OrderStatus.cancelled);
    expect(state().error, isA<ConflictException>());
    expect(state().busy, isFalse);
  });

  test('a network failure does not reload', () async {
    await controller().load();
    final before = repo.getCalls;
    repo.failNextAction = const NetworkUnavailableException();

    await controller().run(OrderAction.accept);

    expect(repo.getCalls, before);
  });

  test('version conflict reloads and sets the notice', () async {
    await controller().load();
    repo.order = makeOrder(version: 5, status: OrderStatus.cancelled);
    repo.failNextAction = const VersionConflictException();

    await controller().run(OrderAction.accept);

    expect(state().notice, 'ordersChangedReload');
    expect(state().order?.version, 5);
    expect(state().order?.status, OrderStatus.cancelled);
    expect(state().busy, isFalse);
  });
}

class _CountingRepo extends DetailFakeRepository {
  _CountingRepo(DetailFakeRepository inner, this.onList) {
    order = inner.order;
  }

  final void Function() onList;

  @override
  Future<OrderPage> list({
    required List<OrderStatus> statuses,
    String? cursor,
  }) async {
    onList();
    return const OrderPage(items: []);
  }
}
