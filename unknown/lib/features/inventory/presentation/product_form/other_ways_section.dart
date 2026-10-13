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
    this.onRestorePack,
    this.hasDefaultOption = true,
  });

  final BaseUnit baseUnit;
  final List<PackEntry> activePacks;
  final List<PackEntry> retiredPacks;
  final VoidCallback onAddPack;
  final ValueChanged<int> onEditPack;

  /// A saved pack is switched off (never deleted); an unsaved one is dropped.
  final ValueChanged<int> onRemovePack;

  /// Switches an inactive pack, by its index in [retiredPacks], back on.
  final ValueChanged<int>? onRestorePack;

  /// Whether the product has an always-on default option besides these packs.
  /// Without one, the last active pack cannot be switched off.
  final bool hasDefaultOption;

  bool get _canSwitchOff => (hasDefaultOption ? 1 : 0) + activePacks.length > 1;

  String _formatContains(QuantityEntry entry) {
    final unitStr = switch (entry.unit) {
      QuantityUnit.item =>
        int.tryParse(entry.amount.trim()) == 1 ? 'item' : 'items',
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
              onRemove: () => onRemovePack(i),
              onSwitchOff: _canSwitchOff ? () => onRemovePack(i) : null,
            ),
            const SizedBox(height: 8),
          ],
          if (!_canSwitchOff && activePacks.any((p) => p.id != null)) ...[
            Text(
              'At least one way to sell must stay on',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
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
                'Not currently sold',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${retiredPacks.length} inactive',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              children: [
                for (var i = 0; i < retiredPacks.length; i++) ...[
                  _RetiredPackRow(
                    index: i,
                    pack: retiredPacks[i],
                    containsText: _formatContains(retiredPacks[i].contains),
                    onRestore: onRestorePack == null
                        ? null
                        : () => onRestorePack!(i),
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
    required this.onSwitchOff,
  });

  final int index;
  final PackEntry pack;
  final String containsText;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  /// Null when this is the last active option and cannot be switched off.
  final VoidCallback? onSwitchOff;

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
                      Flexible(
                        child: Text(
                          barcode,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                            fontFamily: 'monospace',
                          ),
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
          if (pack.id == null)
            // Never saved: nothing to keep, so it is simply dropped.
            IconButton(
              key: ValueKey('remove-option-$index'),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              tooltip: 'Remove ${pack.name}',
              onPressed: onRemove,
            )
          else
            Semantics(
              label: 'Sell ${pack.name}',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Switch(
                  key: ValueKey('pack-active-switch-$index'),
                  value: true,
                  onChanged: onSwitchOff == null ? null : (_) => onSwitchOff!(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RetiredPackRow extends StatelessWidget {
  const _RetiredPackRow({
    required this.index,
    required this.pack,
    required this.containsText,
    required this.onRestore,
  });

  final int index;
  final PackEntry pack;
  final String containsText;
  final VoidCallback? onRestore;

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
                  ),
                ),
                Text(
                  '₹${pack.price} · $containsText',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
                if (pack.barcode case final barcode?) ...[
                  const SizedBox(height: 2),
                  Text(
                    barcode,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Inactive',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            label: 'Sell ${pack.name}',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Switch(
                key: ValueKey('pack-restore-switch-$index'),
                value: false,
                onChanged: onRestore == null ? null : (_) => onRestore!(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
