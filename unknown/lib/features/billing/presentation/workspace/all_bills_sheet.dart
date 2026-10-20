import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/draft_sync_status.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';

const allBillsSheetKey = ValueKey('all-bills-sheet');

class AllBillsSheet extends StatelessWidget {
  const AllBillsSheet({
    required this.drafts,
    required this.activeBillId,
    required this.onSelectBill,
    this.onNewBill,
    this.nextCursor,
    this.onLoadMore,
    this.isLoadingMore = false,
    super.key,
  });

  final List<Bill> drafts;
  final String? activeBillId;
  final ValueChanged<String> onSelectBill;
  final VoidCallback? onNewBill;
  final String? nextCursor;
  final VoidCallback? onLoadMore;
  final bool isLoadingMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      key: allBillsSheetKey,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      padding: const EdgeInsets.only(top: 16, bottom: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.billingOpenBillsTitle(drafts.length),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.billingOpenBillsSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          Flexible(
            child: RadioGroup<String>(
              groupValue: activeBillId,
              onChanged: (val) {
                if (val != null) {
                  Navigator.of(context).pop();
                  onSelectBill(val);
                }
              },
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: drafts.length + (nextCursor != null ? 1 : 0),
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  if (index == drafts.length) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: isLoadingMore
                            ? const CircularProgressIndicator()
                            : TextButton.icon(
                                onPressed: onLoadMore,
                                icon: const Icon(Icons.arrow_downward),
                                label: Text(context.l10n.billingLoadMoreBills),
                              ),
                      ),
                    );
                  }

                  final bill = drafts[index];
                  final isActive = bill.id == activeBillId;
                  final total = Money.fromPaise(bill.totalPaise).format();

                  return ListTile(
                    key: ValueKey('all-bills-item-${bill.id}'),
                    selected: isActive,
                    leading: Radio<String>(value: bill.id),
                    title: Row(
                      children: [
                        Text(
                          bill.numberLabelFor(context.l10n),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (bill.displayName != null &&
                            bill.displayName!.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            bill.displayName!,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Row(
                      children: [
                        Text(context.l10n.billingItemCount(bill.lines.length)),
                        if (bill.syncState != DraftSyncState.synced) ...[
                          const SizedBox(width: 8),
                          DraftSyncStatusMarker(bill: bill, showLabel: true),
                        ],
                      ],
                    ),
                    trailing: Text(
                      total,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isActive ? colorScheme.primary : null,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      onSelectBill(bill.id);
                    },
                  );
                },
              ),
            ),
          ),
          if (onNewBill != null) ...[
            const Divider(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  onNewBill!();
                },
                icon: const Icon(Icons.add),
                label: Text(context.l10n.billingCreateNewBill),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
