import 'package:flutter/material.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const searchBillingProductKey = ValueKey('search-billing-product');
const completeBillButtonKey = ValueKey('complete-bill');

class BillingActionBar extends StatelessWidget {
  const BillingActionBar({
    required this.bill,
    required this.canCheckout,
    required this.onSearchItem,
    required this.onPay,
    super.key,
  });

  final Bill? bill;
  final bool canCheckout;
  final VoidCallback onSearchItem;
  final VoidCallback onPay;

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
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${lines.length} ${lines.length == 1 ? 'item' : 'items'}',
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
              ),
            ),
            OutlinedButton.icon(
              key: searchBillingProductKey,
              onPressed: onSearchItem,
              icon: const Icon(Icons.search, size: 18),
              label: const Text('Search item'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: completeBillButtonKey,
              onPressed: isPayEnabled ? onPay : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              child: Text(
                'Pay ${Money.fromPaise(totalPaise).format()}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
