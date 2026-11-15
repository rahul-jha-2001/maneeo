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

  group('placedShortages', () {
    OrderLine line(String id, String productId, int qty, int available) =>
        OrderLine(
          id: id,
          productId: productId,
          productName: 'Atta',
          sellingOptionId: 'so',
          sellingOptionLabel: '1 kg',
          sellingOptionKind: 'fixed',
          productBaseUnit: 'g',
          baseUnitsPerInputUnit: 1000,
          baseQuantity: qty,
          unitPricePaise: 1,
          pricedBaseQuantity: qty,
          lineTotalPaise: 1,
          packedBaseQuantity: null,
          confirmedBy: null,
          availableBaseQuantity: available,
        );

    test('sums two lines of one product against its available stock', () {
      final order = makeOrder(
        lines: [line('l1', 'p1', 3000, 5000), line('l2', 'p1', 3000, 5000)],
      );
      final shortages = placedShortages(order);
      expect(shortages, hasLength(1));
      expect(shortages.single.productId, 'p1');
      expect(shortages.single.productName, 'Atta');
      expect(shortages.single.required, 6000);
      expect(shortages.single.available, 5000);
    });

    test('exactly equal is no shortage', () {
      final order = makeOrder(lines: [line('l1', 'p1', 5000, 5000)]);
      expect(placedShortages(order), isEmpty);
    });

    test('a negative available is a shortage', () {
      final order = makeOrder(lines: [line('l1', 'p1', 1000, -500)]);
      final shortages = placedShortages(order);
      expect(shortages.single.required, 1000);
      expect(shortages.single.available, -500);
    });

    test('keeps the server list when it is not empty', () {
      const server = Shortage(
        productId: 'p9',
        productName: 'Dal',
        required: 9,
        available: 1,
      );
      final order = makeOrder(
        shortages: const [server],
        lines: [line('l1', 'p1', 9000, 1)],
      );
      expect(placedShortages(order), [server]);
    });

    test('only a placed order has computed shortages', () {
      final order = makeOrder(
        status: OrderStatus.accepted,
        lines: [line('l1', 'p1', 9000, 1)],
      );
      expect(placedShortages(order), isEmpty);
    });
  });
}
