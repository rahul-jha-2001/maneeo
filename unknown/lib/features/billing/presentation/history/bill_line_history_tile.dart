import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/line_presentation.dart';

/// One historical bill line, rendered only from its own snapshot fields so a
/// later product rename, reprice or retirement never changes an old bill.
class BillLineHistoryTile extends StatelessWidget {
  const BillLineHistoryTile({required this.line, super.key});

  final BillLine line;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presentation = presentLine(line, context.l10n);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  presentation.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  presentation.detail,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            Money.fromPaise(line.lineTotalPaise).format(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
