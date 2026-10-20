import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';

const confirmUpiPaymentKey = ValueKey('confirm-upi-payment');
const upiQrImageKey = ValueKey('upi-qr-image');

class UpiCheckoutView extends StatelessWidget {
  const UpiCheckoutView({
    required this.state,
    required this.onSubmit,
    super.key,
  });

  final CheckoutState state;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bill = state.bill;
    if (bill == null) return const SizedBox.shrink();

    final totalStr = Money.fromPaise(bill.totalPaise).format();
    final profile = state.paymentProfile;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Total Amount Header
          Center(
            child: Column(
              children: [
                Text(
                  context.l10n.billingUpiAmountDue,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  totalStr,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // QR Code Card
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: state.upiPayload.isNotEmpty
                  ? Semantics(
                      label: context.l10n.billingUpiQrSemantic,
                      child: QrImageView(
                        key: upiQrImageKey,
                        data: state.upiPayload,
                        version: QrVersions.auto,
                        size: 190.0,
                        gapless: false,
                      ),
                    )
                  : const SizedBox(
                      width: 190,
                      height: 190,
                      child: Center(child: CircularProgressIndicator()),
                    ),
            ),
          ),
          const SizedBox(height: 16),

          // Merchant & Reference Details
          Center(
            child: Column(
              children: [
                if (profile != null) ...[
                  Text(
                    profile.upiPayeeName ?? '',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    profile.upiVpa ?? '',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  context.l10n.billingUpiReference(state.upiReference),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Waiting Indicator Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.hourglass_top_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.l10n.billingUpiWaiting,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Verification Warning
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.billingUpiVerify,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (state.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              state.errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
              textAlign: TextAlign.center,
            ),
          ],

          const SizedBox(height: 20),

          // Primary Received Button
          FilledButton.icon(
            key: confirmUpiPaymentKey,
            onPressed: !state.isSubmitting ? onSubmit : null,
            icon: state.isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle),
            label: Text(
              state.isSubmitting
                  ? context.l10n.billingUpiConfirming
                  : context.l10n.billingUpiReceived(totalStr),
            ),
          ),
        ],
      ),
    );
  }
}
