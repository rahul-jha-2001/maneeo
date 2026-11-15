import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/orders/application/order_list_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/presentation/order_labels.dart';

const ordersTabWaitingKey = ValueKey('orders-tab-waiting');
const ordersTabDoneKey = ValueKey('orders-tab-done');
const ordersEmptyKey = ValueKey('orders-empty');
const ordersErrorKey = ValueKey('orders-error');
const ordersRetryKey = ValueKey('orders-retry');

ValueKey<String> orderRowKey(String id) => ValueKey('order-row-$id');

/// Opens one order from the list. Kept in one place so the detail page can
/// replace the placeholder without touching the list.
void openOrder(BuildContext context, OrderSummary order) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _OrderPlaceholderPage(number: order.number),
    ),
  );
}

/// Content-only list of the shop's orders, Waiting and Done tabs. Route chrome
/// and the `orders.read` guard come from the Home workspace shell.
class OrdersPage extends ConsumerStatefulWidget {
  const OrdersPage({super.key});

  @override
  ConsumerState<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends ConsumerState<OrdersPage> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(orderListControllerProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.extentAfter < 400) {
      ref.read(orderListControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(orderListControllerProvider);
    final controller = ref.read(orderListControllerProvider.notifier);
    // A store switch rebuilds the controller to empty; load for the new store.
    ref.listen(selectedStoreIdProvider, (previous, next) {
      if (previous != next) controller.load();
    });
    final l10n = context.l10n;
    final now = DateTime.now();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SegmentedButton<OrdersTab>(
            segments: [
              ButtonSegment(
                value: OrdersTab.waiting,
                label: Text(l10n.ordersTabWaiting, key: ordersTabWaitingKey),
              ),
              ButtonSegment(
                value: OrdersTab.done,
                label: Text(l10n.ordersTabDone, key: ordersTabDoneKey),
              ),
            ],
            selected: {state.tab},
            showSelectedIcon: false,
            onSelectionChanged: (selection) {
              controller.selectTab(selection.single);
              controller.load();
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: controller.refresh,
            child: _body(context, state, now),
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, OrderListState state, DateTime now) {
    final l10n = context.l10n;
    if (state.items.isEmpty) {
      final Widget message;
      if (state.loading) {
        message = const CircularProgressIndicator();
      } else if (state.error != null) {
        message = Column(
          key: ordersErrorKey,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.ordersLoadFailed),
            const SizedBox(height: 12),
            FilledButton(
              key: ordersRetryKey,
              onPressed: ref.read(orderListControllerProvider.notifier).load,
              child: Text(l10n.appRetry),
            ),
          ],
        );
      } else {
        message = Text(
          key: ordersEmptyKey,
          state.tab == OrdersTab.waiting
              ? l10n.ordersEmptyWaiting
              : l10n.ordersEmptyDone,
        );
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _scrollController,
        children: [SizedBox(height: 240, child: Center(child: message))],
      );
    }
    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: state.items.length + (state.nextCursor != null ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index >= state.items.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final order = state.items[index];
        return _OrderRow(order: order, now: now);
      },
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.now});

  final OrderSummary order;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: orderRowKey(order.id),
        borderRadius: BorderRadius.circular(12),
        onTap: () => openOrder(context, order),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.ordersNumber(order.number),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      order.customerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      fulfilmentLabel(context, order.fulfilment),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Money.fromPaise(order.shownTotalPaise).format(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(orderStatusLabel(context, order.status)),
                  Text(
                    orderAge(l10n, order.createdAt, now),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.mutedInk,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stand-in until the order detail page replaces it.
class _OrderPlaceholderPage extends StatelessWidget {
  const _OrderPlaceholderPage({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.ordersNumber(number))),
      body: const SizedBox.shrink(),
    );
  }
}
