import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';

const payByCashKey = ValueKey('pay-by-cash');
const payByUpiKey = ValueKey('pay-by-upi');
const payByCreditKey = ValueKey('pay-by-credit');
const setupUpiKey = ValueKey('setup-upi');

class PaymentSelectionView extends StatelessWidget {
  const PaymentSelectionView({
    required this.state,
    required this.isOwner,
    required this.onSelectCash,
    required this.onSelectUpi,
    required this.onSelectCredit,
    required this.onSetupUpi,
    super.key,
  });

  final CheckoutState state;
  final bool isOwner;
  final VoidCallback onSelectCash;
  final VoidCallback onSelectUpi;
  final VoidCallback onSelectCredit;
  final VoidCallback onSetupUpi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final upiConfigured = state.paymentProfile?.isConfigured ?? false;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cash Card
        _PaymentOptionCard(
          key: payByCashKey,
          icon: Icons.payments_outlined,
          title: context.l10n.billingPayCash,
          subtitle: context.l10n.billingPayCashHint,
          isEnabled: true,
          onTap: onSelectCash,
        ),
        const SizedBox(height: 12),

        // UPI Card
        _PaymentOptionCard(
          key: payByUpiKey,
          icon: Icons.qr_code_2,
          title: context.l10n.billingPayUpi,
          subtitle: upiConfigured
              ? context.l10n.billingPayUpiHint
              : context.l10n.billingPayUpiSetupRequired,
          isEnabled: upiConfigured,
          trailing: !upiConfigured
              ? (isOwner
                    ? FilledButton.tonal(
                        key: setupUpiKey,
                        onPressed: onSetupUpi,
                        child: Text(context.l10n.billingPayUpiSetUp),
                      )
                    : Text(
                        context.l10n.billingPayUpiAskOwner,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ))
              : null,
          onTap: upiConfigured ? onSelectUpi : null,
        ),
        const SizedBox(height: 12),

        // Credit Card
        _PaymentOptionCard(
          key: payByCreditKey,
          icon: Icons.menu_book,
          title: context.l10n.billingPayCredit,
          subtitle: context.l10n.billingPayCreditHint,
          isEnabled: true,
          onTap: onSelectCredit,
        ),
      ],
    );
  }
}

class _PaymentOptionCard extends StatelessWidget {
  const _PaymentOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isEnabled,
    this.trailing,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isEnabled;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: isEnabled ? onTap : null,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(
            color: isEnabled
                ? theme.colorScheme.outlineVariant
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          borderRadius: BorderRadius.circular(16),
          color: isEnabled
              ? theme.colorScheme.surface
              : theme.colorScheme.surfaceContainerLow,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isEnabled
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: isEnabled
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isEnabled
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isEnabled
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (isEnabled)
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
