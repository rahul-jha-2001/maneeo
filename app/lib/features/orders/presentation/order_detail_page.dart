import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';
import 'package:maneeo/features/orders/presentation/order_chips.dart';
import 'package:maneeo/features/orders/presentation/order_labels.dart';
import 'package:maneeo/features/orders/presentation/packing_page.dart';
import 'package:maneeo/features/orders/presentation/payment_sheet.dart';
import 'package:maneeo/l10n/app_localizations.dart';

ValueKey<OrderAction> orderActionKey(OrderAction action) => ValueKey(action);
const orderReasonFieldKey = ValueKey('order-reason-field');
const orderReasonSaveKey = ValueKey('order-reason-save');
const orderConfirmYesKey = ValueKey('order-confirm-yes');
const orderDetailRetryKey = ValueKey('order-detail-retry');

/// Actions whose screens exist.
const _availableActions = {
  OrderAction.pack,
  OrderAction.accept,
  OrderAction.decline,
  OrderAction.handOver,
  OrderAction.pay,
  OrderAction.returnOrder,
};

/// Opens one order with its lines, history and the actions its status allows.
class OrderDetailPage extends ConsumerStatefulWidget {
  const OrderDetailPage({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends ConsumerState<OrderDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(orderDetailControllerProvider(widget.orderId).notifier).load();
      }
    });
  }

  bool _can(String permission) {
    final session = ref.read(sessionControllerProvider);
    return session is SessionReady && session.selectedStore.can(permission);
  }

  Future<void> _perform(OrderAction action, Order order) async {
    final controller = ref.read(
      orderDetailControllerProvider(widget.orderId).notifier,
    );
    final l10n = context.l10n;
    switch (action) {
      case OrderAction.accept:
        if (placedShortages(order).isNotEmpty) {
          final ok = await _confirm(
            l10n.ordersAcceptShortConfirm,
            confirmLabel: l10n.ordersActionAccept,
          );
          if (ok != true) return;
        }
        await controller.run(action);
      case OrderAction.decline || OrderAction.cancel || OrderAction.returnOrder:
        final remark = await showDialog<String>(
          context: context,
          builder: (_) => const _ReasonDialog(),
        );
        if (remark == null) return;
        await controller.run(action, remark: remark);
      case OrderAction.handOver:
        await controller.run(action);
      case OrderAction.pack:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => PackingPage(orderId: widget.orderId),
          ),
        );
      case OrderAction.pay:
        final payment = await showPaymentSheet(
          context,
          orderNumber: order.number,
          customerId: order.customerId,
          totalPaise: order.billTotalPaise ?? order.placedTotalPaise,
          customerName: order.customerName,
          customerPhone: order.customerPhone,
        );
        if (payment == null) return;
        await controller.run(action, payment: payment);
    }
  }

  Future<bool?> _confirm(String message, {String? confirmLabel}) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.ordersDialogCancel),
            ),
            TextButton(
              key: orderConfirmYesKey,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(confirmLabel ?? context.l10n.ordersConfirmYes),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final provider = orderDetailControllerProvider(widget.orderId);
    final state = ref.watch(provider);
    final l10n = context.l10n;
    ref.listen(provider, (previous, next) {
      final messenger = ScaffoldMessenger.of(context);
      if (next.notice != null && next.notice != previous?.notice) {
        messenger.showSnackBar(
          SnackBar(content: Text(_noticeText(l10n, next.notice!))),
        );
      } else if (next.error != null &&
          next.order != null &&
          !identical(next.error, previous?.error)) {
        messenger.showSnackBar(
          SnackBar(content: Text(orderActionErrorText(l10n, next.error!))),
        );
      }
    });
    final order = state.order;

    return Scaffold(
      appBar: AppBar(
        title: order == null ? null : Text(l10n.ordersNumber(order.number)),
      ),
      body: order == null
          ? Center(
              child: state.error != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l10n.ordersLoadFailed),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: orderDetailRetryKey,
                          onPressed: ref.read(provider.notifier).load,
                          child: Text(l10n.appRetry),
                        ),
                      ],
                    )
                  : const CircularProgressIndicator(),
            )
          : _Detail(
              order: order,
              busy: state.busy,
              actions: allowedActions(
                order,
                _can,
              ).where(_availableActions.contains).toList(),
              onAction: (action) => _perform(action, order),
            ),
    );
  }

  String _noticeText(AppLocalizations l10n, String notice) => switch (notice) {
    ordersChangedReloadNotice => l10n.ordersChangedReload,
    _ => notice,
  };
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.order,
    required this.busy,
    required this.actions,
    required this.onAction,
  });

  final Order order;
  final bool busy;
  final List<OrderAction> actions;
  final void Function(OrderAction) onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.mutedInk,
    );
    final heading = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w800,
      color: AppColors.ink,
    );
    final events = order.events.reversed.toList();
    final shortages = placedShortages(order);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OrderStatusChip(status: order.status),
                    ),
                  ),
                  Text(
                    orderAge(l10n, order.createdAt, DateTime.now()),
                    style: muted,
                  ),
                ],
              ),
              if (order.statusReason != null) Text(order.statusReason!),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.ordersCustomer, style: heading),
                    const SizedBox(height: 6),
                    Text(
                      order.customerName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(order.customerPhone, style: muted),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(height: 1),
                    ),
                    FulfilmentTag(fulfilment: order.fulfilment),
                    if (order.deliveryAddress != null) ...[
                      const SizedBox(height: 8),
                      Text(order.deliveryAddress!),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.ordersItems, style: heading),
                    const SizedBox(height: 4),
                    for (final line in order.lines) _LineRow(line: line),
                    const Divider(height: 24),
                    Row(
                      children: [
                        Expanded(child: Text(l10n.ordersTotal, style: heading)),
                        Text(
                          Money.fromPaise(order.shownTotalPaise).format(),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (order.hasOutstandingCredit) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined, size: 18),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.billingSettlementOutstanding,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (shortages.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(l10n.ordersShortages, style: heading),
                for (final s in shortages)
                  Text(
                    _shortageText(l10n, order, s),
                    style: theme.textTheme.bodyMedium,
                  ),
              ],
              if (events.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(l10n.ordersHistory, style: heading),
                for (final event in events)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_eventStatusText(context, event.toStatus)}'
                          '${event.actorName == null ? '' : ' · ${event.actorName}'}'
                          ' · ${DateFormat('d MMM, h:mm a').format(event.createdAt.toLocal())}',
                        ),
                        if (event.remark != null)
                          Text(event.remark!, style: muted),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (actions.isNotEmpty)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (busy) const LinearProgressIndicator(),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: orderActionKey(actions.first),
                      onPressed: busy ? null : () => onAction(actions.first),
                      child: Text(_actionLabel(l10n, actions.first)),
                    ),
                  ),
                  if (actions.length > 1)
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        for (final action in actions.skip(1))
                          TextButton(
                            key: orderActionKey(action),
                            onPressed: busy ? null : () => onAction(action),
                            child: Text(_actionLabel(l10n, action)),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// A status this app does not know yet is shown as the server sent it.
  String _eventStatusText(BuildContext context, String wire) {
    for (final status in OrderStatus.values) {
      if (status.wire == wire) return orderStatusLabel(context, status);
    }
    return wire;
  }

  String _actionLabel(AppLocalizations l10n, OrderAction action) =>
      switch (action) {
        OrderAction.accept => l10n.ordersActionAccept,
        OrderAction.decline => l10n.ordersActionDecline,
        OrderAction.cancel => l10n.ordersActionCancel,
        OrderAction.pack => l10n.ordersActionPack,
        OrderAction.handOver =>
          order.fulfilment == 'delivery'
              ? l10n.ordersOutForDelivery
              : l10n.ordersReadyForPickup,
        OrderAction.pay => l10n.ordersPayTitle,
        OrderAction.returnOrder => l10n.ordersActionReturned,
      };

  String _shortageText(AppLocalizations l10n, Order order, Shortage s) {
    final perUnit = order.lines
        .where((l) => l.productId == s.productId)
        .map((l) => l.baseUnitsPerInputUnit)
        .firstOrNull;
    String qty(int base) =>
        formatQuantity(baseQuantity: base, baseUnitsPerInputUnit: perUnit ?? 1);
    return l10n.ordersShortageLine(
      s.productName,
      qty(s.available < 0 ? 0 : s.available),
      qty(s.required),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});

  final OrderLine line;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    String qty(int base) => formatQuantity(
      baseQuantity: base,
      baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
    );
    final packed = line.packedBaseQuantity;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.productName),
                Text(
                  l10n.ordersLineQuantity(
                    qty(line.baseQuantity),
                    line.sellingOptionLabel,
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.mutedInk,
                  ),
                ),
                if (packed != null)
                  Text(
                    l10n.ordersLinePacked(qty(packed)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.mutedInk,
                    ),
                  ),
              ],
            ),
          ),
          Text(Money.fromPaise(line.lineTotalPaise).format()),
        ],
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = _controller.text.trim();
    final valid = text.isNotEmpty && text.length <= 500;
    return AlertDialog(
      title: Text(l10n.ordersReasonTitle),
      content: TextField(
        key: orderReasonFieldKey,
        controller: _controller,
        autofocus: true,
        maxLength: 500,
        maxLines: 3,
        decoration: InputDecoration(hintText: l10n.ordersReasonHint),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ordersDialogCancel),
        ),
        TextButton(
          key: orderReasonSaveKey,
          onPressed: valid ? () => Navigator.of(context).pop(text) : null,
          child: Text(l10n.ordersReasonSave),
        ),
      ],
    );
  }
}
