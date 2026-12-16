import 'package:flutter/material.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/domain/bill_shortage.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';

const payShortageSheetKey = ValueKey('pay-shortage-sheet');
const payShortageContinueKey = ValueKey('pay-shortage-continue');
const payShortageFixKey = ValueKey('pay-shortage-fix');

enum PayShortageAction { continueAnyway, fixBill }

/// Bottom sheet shown before checkout when one or more bill items exceed the
/// phone's recorded stock under `warn` or `block`.
///
/// The customer is holding the goods, so the sale is real and the stock count
/// is what is behind. The sheet says so in a caution tone, not as an error,
/// and names what paying does under the shop's [policy].
class PayShortageSheet extends StatelessWidget {
  const PayShortageSheet({
    required this.shortages,
    this.policy = StockPolicy.warn,
    super.key,
  });

  final List<BillLineShortage> shortages;
  final StockPolicy policy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final blocks = policy == StockPolicy.block;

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
                  decoration: const BoxDecoration(
                    color: AppColors.warningContainer,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: AppColors.warning,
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
              if (i > 0) const SizedBox(height: 6),
              Text(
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
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              blocks
                  ? l10n.billingPayShortageNoteBlock
                  : l10n.billingPayShortageNoteWarn,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.mutedInk,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: payShortageContinueKey,
              onPressed: () =>
                  Navigator.of(context).pop(PayShortageAction.continueAnyway),
              child: Text(
                blocks
                    ? l10n.billingPayShortageContinueBlock
                    : l10n.billingPayShortageContinue,
              ),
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
