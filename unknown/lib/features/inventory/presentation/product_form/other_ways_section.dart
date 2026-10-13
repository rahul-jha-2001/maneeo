import 'package:flutter/material.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';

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
    this.defaultOption,
    this.onSwitchOffDefault,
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

  /// The default option's row, shown first in the list so it can be stopped
  /// like any other way to sell. Null when it must stay on.
  final ({String label, String detail})? defaultOption;
  final VoidCallback? onSwitchOffDefault;

  bool get _canSwitchOff => (hasDefaultOption ? 1 : 0) + activePacks.length > 1;

  /// A measured option is priced per an amount, not "contains" one; say so.
  String _detailText(PackEntry pack, BaseUnit baseUnit) {
    final source = pack.source;
    if (source != null && source.kind == SellingOptionKind.measured) {
      return 'per ${formatBaseQuantity(baseUnit, source.pricedBaseQuantity)}';
    }
    return _formatContains(pack.contains);
  }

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

    final rows = <Widget>[
      if (defaultOption != null)
        _DefaultOptionRow(
          label: defaultOption!.label,
          detail: defaultOption!.detail,
          onSwitchOff: onSwitchOffDefault,
        ),
      for (var i = 0; i < activePacks.length; i++)
        _ActivePackRow(
          index: i,
          pack: activePacks[i],
          containsText: _detailText(activePacks[i], baseUnit),
          onEdit: () => onEditPack(i),
          onRemove: () => onRemovePack(i),
          onSwitchOff: _canSwitchOff ? () => onRemovePack(i) : null,
        ),
      for (var i = 0; i < retiredPacks.length; i++)
        _RetiredPackRow(
          index: i,
          pack: retiredPacks[i],
          containsText: _detailText(retiredPacks[i], baseUnit),
          onRestore: onRestorePack == null ? null : () => onRestorePack!(i),
        ),
    ];
    final onCount = (defaultOption != null ? 1 : 0) + activePacks.length;
    final offCount = retiredPacks.length;
    final mustStayOn =
        !_canSwitchOff &&
        (defaultOption != null || activePacks.any((p) => p.id != null));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isNotEmpty)
          // Every way to sell, on or off, in one place. Turning one off keeps
          // it in the list so it can be turned back on from the same spot.
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: const ValueKey('ways-to-sell-dropdown'),
                  initiallyExpanded: true,
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: const SectionLabel('Ways to sell'),
                  subtitle: Text(
                    offCount == 0
                        ? '$onCount on'
                        : '$onCount on · $offCount off',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      const Divider(height: 1),
                      rows[i],
                    ],
                    if (mustStayOn) ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Text(
                          'At least one way to sell must stay on',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (rows.isNotEmpty) const SizedBox(height: 12),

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

    return Padding(
      key: ValueKey('pack-row-$index'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
          // A measured option is edited in the default section, not as a
          // pack; here it can only be switched on or off.
          if (!pack.isMeasured)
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  '₹${pack.price} · $containsText · Not sold',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (pack.barcode case final barcode?) ...[
                  const SizedBox(height: 2),
                  Text(
                    barcode,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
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

class _DefaultOptionRow extends StatelessWidget {
  const _DefaultOptionRow({
    required this.label,
    required this.detail,
    required this.onSwitchOff,
  });

  final String label;
  final String detail;
  final VoidCallback? onSwitchOff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: const ValueKey('default-option-row'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onSwitchOff != null)
            Semantics(
              label: 'Sell $label',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Switch(
                  key: const ValueKey('default-option-switch'),
                  value: true,
                  onChanged: (_) => onSwitchOff!(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
