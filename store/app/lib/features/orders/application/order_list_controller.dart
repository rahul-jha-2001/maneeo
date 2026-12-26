import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/orders/domain/order.dart';

enum OrdersTab { waiting, done }

const waitingStatuses = [
  OrderStatus.placed,
  OrderStatus.accepted,
  OrderStatus.packed,
  OrderStatus.outForDelivery,
  OrderStatus.readyForPickup,
];

const doneStatuses = [
  OrderStatus.completed,
  OrderStatus.declined,
  OrderStatus.cancelled,
  OrderStatus.returned,
];

List<OrderStatus> statusesFor(OrdersTab tab) =>
    tab == OrdersTab.waiting ? waitingStatuses : doneStatuses;

class OrderListState {
  const OrderListState({
    this.tab = OrdersTab.waiting,
    this.items = const [],
    this.nextCursor,
    this.loading = false,
    this.error,
  });

  final OrdersTab tab;
  final List<OrderSummary> items;
  final String? nextCursor;
  final bool loading;
  final Object? error;
}

/// Pages through the orders of the selected tab. Rebuilt (and so emptied) when
/// the selected store changes; a late response from an older request, tab or
/// store is discarded.
class OrderListController extends Notifier<OrderListState> {
  int _seq = 0;

  @override
  OrderListState build() {
    ref.watch(selectedStoreIdProvider);
    _seq++;
    return const OrderListState();
  }

  /// Loads the first page of the current tab.
  Future<void> load() => _fetch(cursor: null);

  Future<void> refresh() => load();

  Future<void> loadMore() async {
    final cursor = state.nextCursor;
    if (cursor == null || state.loading) return;
    await _fetch(cursor: cursor);
  }

  void selectTab(OrdersTab tab) {
    if (tab == state.tab) return;
    _seq++;
    state = OrderListState(tab: tab);
  }

  Future<void> _fetch({required String? cursor}) async {
    final seq = ++_seq;
    final tab = state.tab;
    state = OrderListState(
      tab: tab,
      items: state.items,
      nextCursor: state.nextCursor,
      loading: true,
    );
    try {
      final page = await ref
          .read(ordersRepositoryProvider)
          .list(statuses: statusesFor(tab), cursor: cursor);
      if (seq != _seq) return;
      state = OrderListState(
        tab: tab,
        items: cursor == null ? page.items : [...state.items, ...page.items],
        nextCursor: page.nextCursor,
      );
    } catch (error) {
      if (seq != _seq) return;
      state = OrderListState(
        tab: tab,
        items: state.items,
        nextCursor: state.nextCursor,
        error: error,
      );
    }
  }
}

final orderListControllerProvider =
    NotifierProvider<OrderListController, OrderListState>(
      OrderListController.new,
    );
