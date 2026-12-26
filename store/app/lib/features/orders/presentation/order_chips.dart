import 'package:flutter/material.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/presentation/order_labels.dart';

/// Colour and icon for each status. The label always travels with them, so
/// the status never depends on colour alone.
({Color background, Color foreground, IconData icon}) _statusStyle(
  OrderStatus status,
) => switch (status) {
  // Waiting on the shop's decision: the one status that asks for attention.
  OrderStatus.placed => (
    background: AppColors.copperContainer,
    foreground: AppColors.warning,
    icon: Icons.notifications_active_outlined,
  ),
  OrderStatus.accepted => (
    background: AppColors.actionContainer,
    foreground: AppColors.action,
    icon: Icons.thumb_up_alt_outlined,
  ),
  OrderStatus.packed => (
    background: AppColors.actionContainer,
    foreground: AppColors.action,
    icon: Icons.inventory_2_outlined,
  ),
  OrderStatus.outForDelivery => (
    background: AppColors.actionContainer,
    foreground: AppColors.action,
    icon: Icons.route_outlined,
  ),
  OrderStatus.readyForPickup => (
    background: AppColors.actionContainer,
    foreground: AppColors.action,
    icon: Icons.shopping_bag_outlined,
  ),
  OrderStatus.completed => (
    background: AppColors.successContainer,
    foreground: AppColors.success,
    icon: Icons.check_circle_outline,
  ),
  OrderStatus.declined || OrderStatus.cancelled => (
    background: AppColors.surfaceHigh,
    foreground: AppColors.mutedInk,
    icon: Icons.block,
  ),
  OrderStatus.returned => (
    background: AppColors.surfaceHigh,
    foreground: AppColors.mutedInk,
    icon: Icons.undo,
  ),
};

class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip({super.key, required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final style = _statusStyle(status);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 12, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(style.icon, size: 16, color: style.foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                orderStatusLabel(context, status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: style.foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Delivery means someone has to go out, so it is marked; pickup stays quiet.
class FulfilmentTag extends StatelessWidget {
  const FulfilmentTag({super.key, required this.fulfilment});

  final String fulfilment;

  @override
  Widget build(BuildContext context) {
    final isDelivery = fulfilment == 'delivery';
    final textStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: isDelivery ? AppColors.ink : AppColors.mutedInk,
      fontWeight: isDelivery ? FontWeight.w700 : FontWeight.w500,
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isDelivery
              ? Icons.delivery_dining_outlined
              : Icons.storefront_outlined,
          size: 18,
          color: isDelivery ? AppColors.copper : AppColors.mutedInk,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            fulfilmentLabel(context, fulfilment),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ),
      ],
    );
    if (!isDelivery) return content;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.copper),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 2, 10, 2),
        child: content,
      ),
    );
  }
}
