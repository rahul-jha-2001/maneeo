import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';

import '../order_fixtures.dart';

void main() {
  bool all(String _) => true;
  List<OrderAction> allowed(OrderStatus s, [bool Function(String)? can]) =>
      allowedActions(makeOrder(status: s), can ?? all);

  test('allowed actions per status follow the transition table', () {
    expect(allowed(OrderStatus.placed), [
      OrderAction.accept,
      OrderAction.decline,
      OrderAction.cancel,
    ]);
    expect(allowed(OrderStatus.accepted), [
      OrderAction.pack,
      OrderAction.cancel,
    ]);
    expect(allowed(OrderStatus.packed), [
      OrderAction.handOver,
      OrderAction.returnOrder,
    ]);
    for (final s in [OrderStatus.outForDelivery, OrderStatus.readyForPickup]) {
      expect(allowed(s), [OrderAction.pay, OrderAction.returnOrder]);
    }
    for (final s in [
      OrderStatus.completed,
      OrderStatus.declined,
      OrderStatus.cancelled,
      OrderStatus.returned,
    ]) {
      expect(allowed(s), isEmpty);
    }
  });

  test('a cashier without orders.pack has no pack, keeps the rest', () {
    bool can(String p) => p == 'orders.manage';
    expect(allowed(OrderStatus.accepted, can), [OrderAction.cancel]);
  });

  test('a packer without orders.manage can only pack', () {
    bool can(String p) => p == 'orders.pack';
    expect(allowed(OrderStatus.accepted, can), [OrderAction.pack]);
    expect(allowed(OrderStatus.placed, can), isEmpty);
  });

  test('no orders.manage means no actions', () {
    expect(allowed(OrderStatus.placed, (_) => false), isEmpty);
  });
}
