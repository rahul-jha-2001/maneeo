import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/orders/application/order_list_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';

/// How many orders are still being worked on, from the first page of the
/// Waiting list. [more] is true when that page was full.
class WaitingOrdersCount {
  const WaitingOrdersCount({
    required this.count,
    required this.newCount,
    required this.more,
  });

  factory WaitingOrdersCount.fromPage(OrderPage page) => WaitingOrdersCount(
    count: page.items.length,
    newCount: page.items
        .where((order) => order.status == OrderStatus.placed)
        .length,
    more: page.nextCursor != null,
  );

  /// Waiting orders on the first page.
  final int count;

  /// Of those, orders placed and not yet accepted: they need a decision.
  final int newCount;

  final bool more;
}

/// The selected store's waiting-order count. Invalidate it to refresh: on a
/// new-order push, on app resume, and when the Orders list reloads. Only read
/// it for a store whose membership has `orders.read`.
final waitingOrdersCountProvider = FutureProvider<WaitingOrdersCount>((
  ref,
) async {
  ref.watch(selectedStoreIdProvider);
  final page = await ref
      .watch(ordersRepositoryProvider)
      .list(statuses: waitingStatuses);
  return WaitingOrdersCount.fromPage(page);
});
