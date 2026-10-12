import 'package:flutter/material.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

class OtherWaysSection extends StatelessWidget {
  const OtherWaysSection({
    super.key,
    required this.baseUnit,
    required this.activePacks,
    required this.retiredPacks,
    required this.onAddPack,
    required this.onEditPack,
    required this.onRemovePack,
  });

  final BaseUnit baseUnit;
  final List<PackEntry> activePacks;
  final List<PackEntry> retiredPacks;
  final VoidCallback onAddPack;
  final ValueChanged<int> onEditPack;
  final ValueChanged<int> onRemovePack;

  Future<void> _handleRemove(BuildContext context, int index) async {
    final pack = activePacks[index];
    if (pack.id == null) {
      onRemovePack(index);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stop selling ${pack.name}?'),
        content: const Text('Past bills keep it.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Stop selling'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      onRemovePack(index);
    }
  }

  String _formatContains(QuantityEntry entry) {
    final unitStr = switch (entry.unit) {
      QuantityUnit.item => int.tryParse(entry.amount.trim()) == 1 ? 'item' : 'items',
      QuantityUnit.kilogram => 'kg',
      QuantityUnit.gram => 'g',
      QuantityUnit.litre => 'litre',
      QuantityUnit.millilitre => 'ml',
    };
    return 'Contains ${entry.amount} $unitStr';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activePacks.isNotEmpty) ...[
          Text(
            'OTHER WAYS TO SELL',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < activePacks.length; i++) ...[
            _ActivePackRow(
              index: i,
              pack: activePacks[i],
              containsText: _formatContains(activePacks[i].contains),
              onEdit: () => onEditPack(i),
              onRemove: () => _handleRemove(context, i),
            ),
            const SizedBox(height: 8),
          ],
        ],

        // Add action
        OutlinedButton.icon(
          key: activePacks.isEmpty
              ? const ValueKey('add-selling-option')
              : const ValueKey('add-another-selling-option'),
          onPressed: onAddPack,
          icon: const Icon(Icons.add),
          label: Text(
            activePacks.isEmpty
                ? 'Add pack size or another option'
                : 'Add another pack size or selling option',
          ),
        ),

        // Retired packs section
        if (retiredPacks.isNotEmpty) ...[
          const SizedBox(height: 16),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const ValueKey('retired-packs-accordion'),
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Previously sold',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${retiredPacks.length} no longer sold',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              children: [
                for (final pack in retiredPacks) ...[
                  _RetiredPackRow(
                    pack: pack,
                    containsText: _formatContains(pack.contains),
                  ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ActivePackRow extends StatelessWidget {
  const _ActivePackRow({
    required this.index,
    required this.pack,
    required this.containsText,
    required this.onEdit,
    required this.onRemove,
  });

  final int index;
  final PackEntry pack;
  final String containsText;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      key: ValueKey('pack-row-$index'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pack.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '₹${pack.price} · $containsText',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (pack.barcode case final barcode?) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.qr_code,
                        size: 14,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        barcode,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            key: ValueKey('edit-option-$index'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit ${pack.name}',
            onPressed: onEdit,
          ),
          IconButton(
            key: ValueKey('remove-option-$index'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(
              Icons.delete_outline,
              color: theme.colorScheme.error,
            ),
            tooltip: 'Remove ${pack.name}',
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _RetiredPackRow extends StatelessWidget {
  const _RetiredPackRow({
    required this.pack,
    required this.containsText,
  });

  final PackEntry pack;
  final String containsText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pack.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                Text(
                  '₹${pack.price} · $containsText',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'No longer sold',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
