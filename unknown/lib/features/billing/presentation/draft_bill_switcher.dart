import 'package:flutter/material.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/recent_bill_bar.dart';

const draftBillSwitcherKey = ValueKey('draft-bill-switcher');

class DraftBillSwitcher extends StatelessWidget {
  const DraftBillSwitcher({
    required this.drafts,
    required this.selectedBillId,
    required this.onSelected,
    this.onOpenAllBills,
    this.onNewBill,
    super.key,
  });

  final List<Bill> drafts;
  final String selectedBillId;
  final ValueChanged<String> onSelected;
  final VoidCallback? onOpenAllBills;
  final VoidCallback? onNewBill;

  @override
  Widget build(BuildContext context) {
    return RecentBillBar(
      key: draftBillSwitcherKey,
      drafts: drafts,
      activeBillId: selectedBillId,
      onSelectBill: onSelected,
      onOpenAllBills: onOpenAllBills ?? () {},
      onNewBill: onNewBill ?? () {},
    );
  }
}
