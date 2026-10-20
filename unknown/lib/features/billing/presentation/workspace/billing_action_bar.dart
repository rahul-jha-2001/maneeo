import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const searchBillingProductKey = ValueKey('search-billing-product');
const completeBillButtonKey = ValueKey('complete-bill');

class BillingActionBar extends StatelessWidget {
  const BillingActionBar({
    required this.bill,
    required this.canCheckout,
    this.onSearchItem,
    required this.onPay,
    this.showSummary = true,
    super.key,
  });

  final Bill? bill;
  final bool canCheckout;
  final VoidCallback? onSearchItem;
  final VoidCallback onPay;
  final bool showSummary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final lines = bill?.lines ?? const [];
    final totalPaise = bill?.totalPaise ?? 0;
    final isPayEnabled = canCheckout && lines.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          top: BorderSide(color: colorScheme.outlineVariant.withAlpha(80)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(12),
            offset: const Offset(0, -2),
            blurRadius: 8,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Side by side only when the totals and both buttons fit. At large
            // text or on narrow phones the buttons move under the total and
            // share the row, so labels wrap instead of squeezing the total.
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            final stacked = textScale > 1.15 || constraints.maxWidth < 360;

            final summary = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.billingItemCount(lines.length),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  Money.fromPaise(totalPaise).format(),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            );
            final search = OutlinedButton.icon(
              key: searchBillingProductKey,
              onPressed: onSearchItem,
              icon: const Icon(Icons.search, size: 18),
              label: Text(context.l10n.billingSearchItem),
            );
            final pay = FilledButton(
              key: completeBillButtonKey,
              onPressed: isPayEnabled ? onPay : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              child: Text(
                context.l10n.billingReviewAndPay(
                  Money.fromPaise(totalPaise).format(),
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            );

            if (!showSummary) {
              if (stacked) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [search, const SizedBox(height: 8), pay],
                );
              }
              return Row(
                children: [
                  Expanded(child: search),
                  const SizedBox(width: 8),
                  Expanded(child: pay),
                ],
              );
            }

            if (!stacked) {
              return Row(
                children: [
                  Expanded(child: summary),
                  search,
                  const SizedBox(width: 8),
                  pay,
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: search),
                    const SizedBox(width: 8),
                    Expanded(child: pay),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
