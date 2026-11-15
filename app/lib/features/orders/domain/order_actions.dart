import 'package:maneeo/features/orders/domain/order.dart';

enum OrderAction { accept, decline, cancel, pack, handOver, pay, returnOrder }

/// The actions [order] can take next, in display order.
///
/// Mirrors the backend transition table (`backend/src/orders/states.py`):
/// placed -> accept/decline/cancel; accepted -> pack/cancel;
/// packed -> hand over/return; out for delivery and ready for pickup ->
/// pay/return. Pack needs `orders.pack`; every other action `orders.manage`.
List<OrderAction> allowedActions(
  Order order,
  bool Function(String permission) can,
) {
  final candidates = switch (order.status) {
    OrderStatus.placed => const [
      OrderAction.accept,
      OrderAction.decline,
      OrderAction.cancel,
    ],
    OrderStatus.accepted => const [OrderAction.pack, OrderAction.cancel],
    OrderStatus.packed => const [OrderAction.handOver, OrderAction.returnOrder],
    OrderStatus.outForDelivery || OrderStatus.readyForPickup => const [
      OrderAction.pay,
      OrderAction.returnOrder,
    ],
    _ => const <OrderAction>[],
  };
  return candidates
      .where(
        (action) =>
            can(action == OrderAction.pack ? 'orders.pack' : 'orders.manage'),
      )
      .toList(growable: false);
}

/// What stops [order] being accepted in full.
///
/// The server fills `shortages` only in the accept response, so for a placed
/// order they are worked out from each line's `availableBaseQuantity` (stock
/// minus what other orders have committed), the same comparison accept makes.
/// A non-empty server list wins.
List<Shortage> placedShortages(Order order) {
  if (order.shortages.isNotEmpty) return order.shortages;
  if (order.status != OrderStatus.placed) return const [];
  final required = <String, int>{};
  final first = <String, OrderLine>{};
  for (final line in order.lines) {
    required.update(
      line.productId,
      (sum) => sum + line.baseQuantity,
      ifAbsent: () => line.baseQuantity,
    );
    first.putIfAbsent(line.productId, () => line);
  }
  return [
    for (final entry in required.entries)
      if (entry.value > first[entry.key]!.availableBaseQuantity)
        Shortage(
          productId: entry.key,
          productName: first[entry.key]!.productName,
          required: entry.value,
          available: first[entry.key]!.availableBaseQuantity,
        ),
  ];
}
