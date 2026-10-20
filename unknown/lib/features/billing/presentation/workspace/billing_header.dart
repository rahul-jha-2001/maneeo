import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const billingOverflowMenuKey = ValueKey('billing-overflow-menu');
const cancelBillButtonKey = ValueKey('cancel-bill');

class BillingHeader extends StatelessWidget {
  const BillingHeader({
    required this.selectedStore,
    required this.activeBill,
    required this.hasMultipleStores,
    required this.onRenameBill,
    required this.onCancelBill,
    this.onNavigateWorkspace,
    this.onSwitchStore,
    this.onSignOut,
    super.key,
  });

  final StoreMembershipSummary selectedStore;
  final Bill? activeBill;
  final bool hasMultipleStores;
  final ValueChanged<String?> onRenameBill;
  final VoidCallback onCancelBill;
  final ValueChanged<String>? onNavigateWorkspace;
  final VoidCallback? onSwitchStore;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final l10n = context.l10n;
    final billTitle = activeBill != null
        ? (activeBill!.displayName != null &&
                  activeBill!.displayName!.isNotEmpty
              ? l10n.billingBillTitleNamed(
                  activeBill!.displayName!,
                  activeBill!.numberLabelFor(l10n),
                )
              : activeBill!.numberLabelFor(l10n))
        : l10n.billingTitle;

    final itemCount = activeBill?.lines.length ?? 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant.withAlpha(80)),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          billTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          l10n.billingItemCount(itemCount),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        selectedStore.storeName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        '•',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        selectedStore.roleBadgeLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              key: billingOverflowMenuKey,
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                switch (value) {
                  case 'rename':
                    _showRenameDialog(context);
                  case 'cancel':
                    _showCancelDialog(context);
                  case 'inventory':
                    onNavigateWorkspace?.call('Inventory');
                  case 'users':
                    onNavigateWorkspace?.call('Users');
                  case 'switch_store':
                    onSwitchStore?.call();
                  case 'sign_out':
                    onSignOut?.call();
                }
              },
              itemBuilder: (context) => [
                if (activeBill != null) ...[
                  if (selectedStore.can('billing.update'))
                    PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          const Icon(Icons.edit_outlined, size: 20),
                          const SizedBox(width: 12),
                          Text(context.l10n.billingMenuRenameBill),
                        ],
                      ),
                    ),
                  if (selectedStore.can('billing.cancel'))
                    PopupMenuItem(
                      value: 'cancel',
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cancel_outlined,
                            size: 20,
                            color: AppColors.error,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            context.l10n.billingMenuCancelBill,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ],
                      ),
                    ),
                  if (selectedStore.can('billing.update') ||
                      selectedStore.can('billing.cancel'))
                    const PopupMenuDivider(),
                ],
                if (selectedStore.can('inventory.read'))
                  PopupMenuItem(
                    value: 'inventory',
                    child: Row(
                      children: [
                        const Icon(Icons.inventory_2_outlined, size: 20),
                        const SizedBox(width: 12),
                        Text(context.l10n.billingMenuInventory),
                      ],
                    ),
                  ),
                if (selectedStore.can('store.users.manage'))
                  PopupMenuItem(
                    value: 'users',
                    child: Row(
                      children: [
                        const Icon(Icons.people_outline, size: 20),
                        const SizedBox(width: 12),
                        Text(context.l10n.billingMenuUsers),
                      ],
                    ),
                  ),
                if (hasMultipleStores)
                  PopupMenuItem(
                    value: 'switch_store',
                    child: Row(
                      children: [
                        const Icon(Icons.swap_horiz, size: 20),
                        const SizedBox(width: 12),
                        Text(context.l10n.billingMenuSwitchStore),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'sign_out',
                  child: Row(
                    children: [
                      const Icon(Icons.logout, size: 20),
                      const SizedBox(width: 12),
                      Text(context.l10n.billingMenuSignOut),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final textController = TextEditingController(
      text: activeBill?.displayName ?? '',
    );
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(context.l10n.billingMenuRenameBill),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.l10n.billingBillNameLabel,
            hintText: context.l10n.billingBillNameHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(context.l10n.billingCancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              final text = textController.text.trim();
              onRenameBill(text.isEmpty ? null : text);
            },
            child: Text(context.l10n.billingSave),
          ),
        ],
      ),
    );
  }

  void _showCancelDialog(BuildContext context) {
    if (activeBill == null) return;
    final count = activeBill!.lines.length;
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          context.l10n.billingCancelNamedTitle(
            activeBill!.numberLabelFor(context.l10n),
          ),
        ),
        content: Text(context.l10n.billingCancelNamedBody(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(context.l10n.billingKeepBill),
          ),
          FilledButton(
            key: cancelBillButtonKey,
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              onCancelBill();
            },
            child: Text(context.l10n.billingMenuCancelBill),
          ),
        ],
      ),
    );
  }
}
