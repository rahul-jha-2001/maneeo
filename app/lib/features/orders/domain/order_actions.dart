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
