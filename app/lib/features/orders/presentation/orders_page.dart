import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/orders/application/order_list_controller.dart';
import 'package:maneeo/features/orders/application/waiting_orders_count.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/presentation/order_chips.dart';
import 'package:maneeo/features/orders/presentation/order_detail_page.dart';
import 'package:maneeo/features/orders/presentation/order_labels.dart';

const ordersTabWaitingKey = ValueKey('orders-tab-waiting');
const ordersTabDoneKey = ValueKey('orders-tab-done');
const ordersEmptyKey = ValueKey('orders-empty');
const ordersErrorKey = ValueKey('orders-error');
const ordersRetryKey = ValueKey('orders-retry');

/// Matches the home page, so a tablet shows a readable column, not a banner.
const _ordersMaxWidth = 720.0;

ValueKey<String> orderRowKey(String id) => ValueKey('order-row-$id');

/// Opens one order from the list.
void openOrder(BuildContext context, OrderSummary order) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => OrderDetailPage(orderId: order.id)),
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
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Reloads the list and the Waiting count together, so they agree.
  Future<void> _reload() {
    ref.invalidate(waitingOrdersCountProvider);
    return ref.read(orderListControllerProvider.notifier).load();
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
      if (previous != next) _reload();
    });
    final waiting = ref.watch(waitingOrdersCountProvider).value;
    final l10n = context.l10n;
    final now = DateTime.now();

    final waitingLabel = waiting == null
        ? l10n.ordersTabWaiting
        : l10n.ordersTabWaitingCount(
            waiting.more ? '${waiting.count}+' : '${waiting.count}',
          );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _ordersMaxWidth),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<OrdersTab>(
                  segments: [
                    ButtonSegment(
                      value: OrdersTab.waiting,
                      label: Text(waitingLabel, key: ordersTabWaitingKey),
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
                    _reload();
                  },
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: _body(context, state, now),
              ),
            ),
          ],
        ),
      ),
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
              onPressed: _reload,
              child: Text(l10n.appRetry),
            ),
          ],
        );
      } else {
        message = _EmptyOrders(tab: state.tab);
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _scrollController,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 72),
            child: Center(child: message),
          ),
        ],
      );
    }
    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: state.items.length + (state.nextCursor != null ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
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

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders({required this.tab});

  final OrdersTab tab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final waiting = tab == OrdersTab.waiting;
    return Column(
      key: ordersEmptyKey,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          waiting ? Icons.inbox_outlined : Icons.history,
          size: 48,
          color: AppColors.faintInk,
        ),
        const SizedBox(height: 16),
        Text(
          waiting ? l10n.ordersEmptyWaiting : l10n.ordersEmptyDone,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: AppColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (waiting) ...[
          const SizedBox(height: 6),
          Text(
            l10n.ordersEmptyWaitingHint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedInk,
            ),
          ),
        ],
      ],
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
    final strong = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
      color: AppColors.ink,
    );
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.mutedInk,
    );
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: orderRowKey(order.id),
        borderRadius: BorderRadius.circular(12),
        onTap: () => openOrder(context, order),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(l10n.ordersNumber(order.number), style: strong),
                  const SizedBox(width: 10),
                  Flexible(child: FulfilmentTag(fulfilment: order.fulfilment)),
                  const Spacer(),
                  const SizedBox(width: 12),
                  Text(
                    Money.fromPaise(order.shownTotalPaise).format(),
                    style: strong,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                orderCustomerLabel(order),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Flexible(child: OrderStatusChip(status: order.status)),
                  const Spacer(),
                  const SizedBox(width: 12),
                  Text(orderAge(l10n, order.createdAt, now), style: quiet),
                ],
              ),
              if (order.hasOutstandingCredit) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined, size: 16),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n.billingSettlementOutstanding,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
