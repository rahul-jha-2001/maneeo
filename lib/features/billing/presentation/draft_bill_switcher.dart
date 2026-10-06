import 'package:flutter/material.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const draftBillSwitcherKey = ValueKey('draft-bill-switcher');

class DraftBillSwitcher extends StatelessWidget {
  const DraftBillSwitcher({
    required this.drafts,
    required this.selectedBillId,
    required this.onSelected,
    super.key,
  });

  final List<Bill> drafts;
  final String selectedBillId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String>(
      key: draftBillSwitcherKey,
      value: selectedBillId,
      items: [
        for (final bill in drafts)
          DropdownMenuItem(value: bill.id, child: Text('Bill #${bill.number}')),
      ],
      onChanged: (value) {
        if (value != null) onSelected(value);
      },
    );
  }
}
