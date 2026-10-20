import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const doneNextBillKey = ValueKey('done-next-bill');
const viewSaleKey = ValueKey('view-sale');

class CheckoutSuccessView extends StatelessWidget {
  const CheckoutSuccessView({
    required this.state,
    required this.onDoneNextBill,
    required this.onClose,
    super.key,
  });

  final CheckoutState state;
  final VoidCallback onDoneNextBill;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bill = state.completedBill ?? state.bill;
    if (bill == null) return const SizedBox.shrink();

    final totalStr = Money.fromPaise(bill.totalPaise).format();
    final isCredit = state.status == CheckoutStatus.creditSuccess;
    final changePaise = state.changeDuePaise;
    final isUpi =
        state.completedMethod == 'upi' ||
        bill.settlement?.method == SettlementMethod.upi;

    final l10n = context.l10n;
    String primaryHeadline;
    String secondaryDetail;

    if (isCredit) {
      primaryHeadline = l10n.billingSuccessCreditRecorded;
      secondaryDetail = l10n.billingSuccessCreditDetail(
        totalStr,
        state.creditName,
      );
    } else if (state.status == CheckoutStatus.paidSuccess) {
      if (isUpi) {
        primaryHeadline = l10n.billingSuccessPaymentReceived;
        secondaryDetail = l10n.billingSuccessUpiDetail(totalStr);
      } else if (changePaise > 0) {
        primaryHeadline = l10n.billingSuccessReturn(
          Money.fromPaise(changePaise).format(),
        );
        secondaryDetail = l10n.billingSuccessCashDetail(
          totalStr,
          Money.fromPaise(state.cashTenderedPaise).format(),
        );
      } else {
        primaryHeadline = l10n.billingSuccessExactCash;
        secondaryDetail = l10n.billingSuccessPaidInFull(totalStr);
      }
    } else {
      primaryHeadline = l10n.billingSuccessPaymentSuccessful;
      secondaryDetail = l10n.billingSuccessSettled(totalStr);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Center(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isCredit
                  ? theme.colorScheme.tertiaryContainer
                  : theme.colorScheme.tertiaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isCredit ? Icons.bookmark_added : Icons.check_circle,
              size: 56,
              color: isCredit
                  ? theme.colorScheme.onTertiaryContainer
                  : theme.colorScheme.tertiary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          primaryHeadline,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          secondaryDetail,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              l10n.billingSuccessBillSummary(
                bill.numberLabelFor(l10n),
                bill.lines.length,
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
        const SizedBox(height: 32),

        // Primary Next Bill Button
        FilledButton.icon(
          key: doneNextBillKey,
          onPressed: onDoneNextBill,
          icon: const Icon(Icons.arrow_forward),
          label: Text(l10n.billingSuccessDoneNext),
        ),
        const SizedBox(height: 10),

        // Secondary Close
        OutlinedButton(
          key: viewSaleKey,
          onPressed: onClose,
          child: Text(l10n.billingClose),
        ),
      ],
    );
  }
}
