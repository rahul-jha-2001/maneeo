import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/draft_sync_status.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';

const allBillsButtonKey = ValueKey('all-bills-button');
const createDraftButtonKey = ValueKey('create-draft');

class RecentBillBar extends StatelessWidget {
  const RecentBillBar({
    required this.drafts,
    required this.activeBillId,
    required this.onSelectBill,
    required this.onOpenAllBills,
    this.onNewBill,
    super.key,
  });

  final List<Bill> drafts;
  final String? activeBillId;
  final ValueChanged<String> onSelectBill;
  final VoidCallback onOpenAllBills;
  final VoidCallback? onNewBill;

  @override
  Widget build(BuildContext context) {
    final recentDrafts = drafts.take(3).toList();

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final bill in recentDrafts) ...[
                    ChoiceChip(
                      key: ValueKey('bill-chip-${bill.id}'),
                      selected: bill.id == activeBillId,
                      avatar: bill.id == activeBillId
                          ? const Icon(Icons.check, size: 16)
                          : null,
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            bill.id == activeBillId
                                ? (bill.displayName != null &&
                                          bill.displayName!.isNotEmpty
                                      ? '${context.l10n.billingBillTitleNamed(bill.displayName!, bill.numberLabelFor(context.l10n))} · ${Money.fromPaise(bill.totalPaise).format()}'
                                      : '${bill.numberLabelFor(context.l10n)} · ${Money.fromPaise(bill.totalPaise).format()}')
                                : (bill.displayName != null &&
                                          bill.displayName!.isNotEmpty
                                      ? bill.displayName!
                                      : bill.numberLabelFor(context.l10n)),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (bill.syncState != DraftSyncState.synced) ...[
                            const SizedBox(width: 6),
                            DraftSyncStatusMarker(bill: bill),
                          ],
                        ],
                      ),
                      onSelected: (selected) {
                        if (selected) onSelectBill(bill.id);
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  ActionChip(
                    key: allBillsButtonKey,
                    avatar: const Icon(Icons.list, size: 18),
                    label: Text(
                      context.l10n.billingAllBillsCount(drafts.length),
                    ),
                    onPressed: onOpenAllBills,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            key: createDraftButtonKey,
            icon: const Icon(Icons.add),
            tooltip: context.l10n.billingNewBill,
            onPressed: onNewBill,
          ),
        ],
      ),
    );
  }
}
