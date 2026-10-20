import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';
import 'package:unknown/l10n/app_localizations.dart';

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
  String _detailText(AppLocalizations l10n, PackEntry pack, BaseUnit baseUnit) {
    final source = pack.source;
    if (source != null && source.kind == SellingOptionKind.measured) {
      return l10n.inventoryPerQuantity(
        formatBaseQuantity(baseUnit, source.pricedBaseQuantity, l10n: l10n),
      );
    }
    return _formatContains(l10n, pack.contains);
  }

  String _formatContains(AppLocalizations l10n, QuantityEntry entry) {
    if (entry.unit == QuantityUnit.item) {
      final count = num.tryParse(entry.amount.trim()) ?? 0;
      return l10n.inventoryContainsItems(count, entry.amount);
    }
    return l10n.inventoryContainsUnit(
      entry.amount,
      entry.unit.localizedName(l10n),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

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
          containsText: _detailText(l10n, activePacks[i], baseUnit),
          onEdit: () => onEditPack(i),
          onRemove: () => onRemovePack(i),
          onSwitchOff: _canSwitchOff ? () => onRemovePack(i) : null,
        ),
      for (var i = 0; i < retiredPacks.length; i++)
        _RetiredPackRow(
          index: i,
          pack: retiredPacks[i],
          containsText: _detailText(l10n, retiredPacks[i], baseUnit),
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
                  title: SectionLabel(l10n.inventoryWaysToSell),
                  subtitle: Text(
                    offCount == 0
                        ? l10n.inventoryWaysOn(onCount)
                        : l10n.inventoryWaysOnOff(onCount, offCount),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      Divider(
                        height: 1,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      rows[i],
                    ],
                    if (mustStayOn) ...[
                      Divider(
                        height: 1,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Text(
                          l10n.inventoryMustStayOn,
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
                ? l10n.inventoryAddPackOption
                : l10n.inventoryAddAnotherOption,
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
            child: _WayDetails(
              name: pack.name,
              detail: context.l10n.inventoryPackDetail(
                '₹${pack.price}',
                containsText,
              ),
              barcode: pack.barcode,
            ),
          ),
          // A measured option is edited in the default section, not as a
          // pack; here it can only be switched on or off.
          if (!pack.isMeasured)
            IconButton(
              key: ValueKey('edit-option-$index'),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.edit_outlined),
              tooltip: context.l10n.inventoryEditNamedTooltip(pack.name),
              onPressed: onEdit,
            ),
          if (pack.id == null)
            // Never saved: nothing to keep, so it is simply dropped.
            IconButton(
              key: ValueKey('remove-option-$index'),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              tooltip: context.l10n.inventoryRemoveNamedTooltip(pack.name),
              onPressed: onRemove,
            )
          else
            Semantics(
              label: context.l10n.inventorySellNamed(pack.name),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _WayDetails(
              name: pack.name,
              detail: context.l10n.inventoryPackDetailNotSold(
                '₹${pack.price}',
                containsText,
              ),
              barcode: pack.barcode,
              dimmed: true,
            ),
          ),
          Semantics(
            label: context.l10n.inventorySellNamed(pack.name),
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
    return Padding(
      key: const ValueKey('default-option-row'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _WayDetails(name: label, detail: detail),
          ),
          if (onSwitchOff != null)
            Semantics(
              label: context.l10n.inventorySellNamed(label),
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

/// Name, price line and optional barcode of one way to sell. Switched-off
/// rows use the same type as live ones, only quieter, so a row does not change
/// size when it is turned on or off.
class _WayDetails extends StatelessWidget {
  const _WayDetails({
    required this.name,
    required this.detail,
    this.barcode,
    this.dimmed = false,
  });

  final String name;
  final String detail;
  final String? barcode;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: dimmed ? muted : null,
          ),
        ),
        const SizedBox(height: 2),
        Text(detail, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        if (barcode case final code?) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.qr_code, size: 14, color: muted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  code,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: muted,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
