import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/domain/bill.dart';

/// One row in the newest-first Bills list. The amount leads; status, payment
/// method and credit state are always spelled out in words next to an icon so
/// meaning never depends on colour alone.
class BillHistoryCard extends StatelessWidget {
  const BillHistoryCard({required this.bill, required this.onTap, super.key});

  final Bill bill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settlement = bill.settlement;
    final customer = bill.customer;
    final isOutstandingCredit =
        settlement?.method == SettlementMethod.credit &&
        settlement?.status == SettlementStatus.outstanding;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Amount leads: the total is the first and largest thing
                    // read on every row.
                    Text(
                      Money.fromPaise(bill.totalPaise).format(),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (isOutstandingCredit) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              context.l10n.billingHistoryOutstanding(
                                Money.fromPaise(settlement!.amountDuePaise)
                                    .format(),
                              ),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.warning,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      bill.numberLabelFor(context.l10n),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatDateTime(bill.createdAt),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _BillBadge(
                          label: billStatusLabel(context.l10n, bill.status),
                          icon: billStatusIcon(bill.status),
                          background: _statusBackground(bill.status),
                          foreground: _statusForeground(bill.status),
                        ),
                        if (settlement != null)
                          _BillBadge(
                            label: settlementMethodLabel(
                              context.l10n,
                              settlement.method,
                            ),
                            icon: settlementMethodIcon(settlement.method),
                            background:
                                theme.colorScheme.surfaceContainerHighest,
                            foreground: theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    if (customer != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        customer.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Icon(
                  Icons.chevron_right,
                  color: AppColors.outline,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String billStatusLabel(AppLocalizations l10n, BillStatus status) =>
    switch (status) {
      BillStatus.draft => l10n.billingStatusDraftBadge,
      BillStatus.completed => l10n.billingStatusCompletedBadge,
      BillStatus.cancelled => l10n.billingStatusCancelledBadge,
    };

IconData billStatusIcon(BillStatus status) => switch (status) {
  BillStatus.draft => Icons.edit_note,
  BillStatus.completed => Icons.check_circle,
  BillStatus.cancelled => Icons.cancel,
};

Color _statusBackground(BillStatus status) => switch (status) {
  BillStatus.draft => AppColors.warningContainer,
  BillStatus.completed => AppColors.successContainer,
  BillStatus.cancelled => AppColors.errorContainer,
};

Color _statusForeground(BillStatus status) => switch (status) {
  BillStatus.draft => AppColors.warning,
  BillStatus.completed => AppColors.success,
  BillStatus.cancelled => AppColors.error,
};

String settlementMethodLabel(AppLocalizations l10n, SettlementMethod method) =>
    switch (method) {
      SettlementMethod.cash => l10n.billingMethodCash,
      SettlementMethod.upi => l10n.billingMethodUpi,
      SettlementMethod.credit => l10n.billingMethodCredit,
    };

IconData settlementMethodIcon(SettlementMethod method) => switch (method) {
  SettlementMethod.cash => Icons.payments_outlined,
  SettlementMethod.upi => Icons.qr_code,
  SettlementMethod.credit => Icons.bookmark_outline,
};

class _BillBadge extends StatelessWidget {
  const _BillBadge({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  return '${DateFormat('d MMM yyyy').format(local)}, '
      '${DateFormat('h:mm a').format(local)}';
}
