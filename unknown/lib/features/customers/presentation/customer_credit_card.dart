import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

ValueKey<String> customerCreditCardKey(String customerId) =>
    ValueKey('customer-credit-card-$customerId');

/// One row in the credit-first customer directory.
///
/// The outstanding amount leads as the largest thing read on the card. Overdue
/// credit is spelled out in words next to an icon and a zero-credit customer is
/// labelled "No credit due" so meaning never depends on colour. The whole card
/// is one generous tap target.
class CustomerCreditCard extends StatelessWidget {
  const CustomerCreditCard({
    required this.customer,
    required this.onTap,
    super.key,
  });

  final CustomerSummary customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outstanding = Money.fromPaise(customer.outstandingCreditPaise);

    return Semantics(
      button: true,
      label: customerCreditCardSemanticsLabel(context.l10n, customer),
      child: Card(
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
                      Text(
                        outstanding.format(),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        customer.hasCredit
                            ? context.l10n.customersOutstandingCredit
                            : context.l10n.customersNoCreditDue,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (customer.hasOverdue) ...[
                        const SizedBox(height: 8),
                        _OverdueBadge(customer: customer),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        customer.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        customer.phoneNumber,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _MetaLine(customer: customer),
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
      ),
    );
  }
}

/// A single spoken sentence describing the card for assistive technology.
String customerCreditCardSemanticsLabel(
  AppLocalizations l10n,
  CustomerSummary customer,
) {
  final parts = <String>[
    customer.displayName,
    l10n.customersCardOutstandingSemantic(
      Money.fromPaise(customer.outstandingCreditPaise).format(),
    ),
  ];
  if (customer.hasOverdue) {
    parts.add(
      l10n.customersCardOverdueSemantic(
        Money.fromPaise(customer.overdueCreditPaise).format(),
      ),
    );
  }
  if (customer.outstandingBillCount > 0) {
    parts.add(l10n.customersOpenBills(customer.outstandingBillCount));
  }
  return parts.join(', ');
}

class _OverdueBadge extends StatelessWidget {
  const _OverdueBadge({required this.customer});

  final CustomerSummary customer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = customer.overdueBillCount;
    final amount = Money.fromPaise(customer.overdueCreditPaise).format();
    final label = count > 1
        ? context.l10n.customersOverdueBadgeBills(amount, count)
        : context.l10n.customersOverdueBadge(amount);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.warningContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 15, color: AppColors.warning),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.warning,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.customer});

  final CustomerSummary customer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[];
    if (customer.outstandingBillCount > 0) {
      parts.add(context.l10n.customersOpenBills(customer.outstandingBillCount));
    }
    final lastPurchaseAt = customer.lastPurchaseAt;
    parts.add(
      lastPurchaseAt == null
          ? context.l10n.customersNoPurchasesYet
          : context.l10n.customersLastPurchase(
              DateFormat('d MMM yyyy').format(lastPurchaseAt.toLocal()),
            ),
    );
    return Row(
      children: [
        Icon(
          Icons.receipt_long_outlined,
          size: 14,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            parts.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
