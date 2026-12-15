import 'package:flutter/material.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/features/billing/domain/bill_shortage.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';

const payShortageSheetKey = ValueKey('pay-shortage-sheet');
const payShortageContinueKey = ValueKey('pay-shortage-continue');
const payShortageFixKey = ValueKey('pay-shortage-fix');

enum PayShortageAction { continueAnyway, fixBill }

/// Bottom sheet shown before checkout when one or more bill items exceed the
/// phone's recorded stock under `warn` or `block`.
class PayShortageSheet extends StatelessWidget {
  const PayShortageSheet({required this.shortages, super.key});

  final List<BillLineShortage> shortages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = context.l10n;

    return SafeArea(
      key: payShortageSheetKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.inventory_2_outlined,
                    color: colorScheme.onErrorContainer,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    l10n.billingPayShortageTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < shortages.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withAlpha(110),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  l10n.billingPayShortageLine(
                    shortages[i].productName,
                    formatBaseQuantity(
                      shortages[i].baseUnit,
                      shortages[i].requiredBaseQuantity,
                      l10n: l10n,
                    ),
                    formatBaseQuantity(
                      shortages[i].baseUnit,
                      shortages[i].availableBaseQuantity,
                      l10n: l10n,
                    ),
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: payShortageContinueKey,
              onPressed: () =>
                  Navigator.of(context).pop(PayShortageAction.continueAnyway),
              child: Text(l10n.billingPayShortageContinue),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: payShortageFixKey,
              onPressed: () =>
                  Navigator.of(context).pop(PayShortageAction.fixBill),
              child: Text(l10n.billingPayShortageFix),
            ),
          ],
        ),
      ),
    );
  }
}
