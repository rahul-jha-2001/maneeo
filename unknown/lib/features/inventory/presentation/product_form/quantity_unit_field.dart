import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';

List<QuantityUnit> compatibleUnitsForBase(BaseUnit baseUnit) {
  return switch (baseUnit) {
    BaseUnit.piece => const [QuantityUnit.item],
    BaseUnit.gram => const [QuantityUnit.gram, QuantityUnit.kilogram],
    BaseUnit.millilitre => const [QuantityUnit.millilitre, QuantityUnit.litre],
  };
}

class QuantityUnitField extends StatefulWidget {
  const QuantityUnitField({
    super.key,
    required this.baseUnit,
    required this.entry,
    required this.onChanged,
    this.labelText,
    this.semanticLabel,
    this.errorText,
    this.enabled = true,
    this.textFieldKey,
    this.dropdownKey,
  });

  final BaseUnit baseUnit;
  final QuantityEntry entry;
  final ValueChanged<QuantityEntry> onChanged;
  final String? labelText;
  final String? semanticLabel;
  final String? errorText;
  final bool enabled;
  final Key? textFieldKey;
  final Key? dropdownKey;

  @override
  State<QuantityUnitField> createState() => _QuantityUnitFieldState();
}

class _QuantityUnitFieldState extends State<QuantityUnitField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.entry.amount);
  }

  @override
  void didUpdateWidget(covariant QuantityUnitField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry.amount != _controller.text &&
        widget.entry.amount != oldWidget.entry.amount) {
      _controller.text = widget.entry.amount;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compatible = compatibleUnitsForBase(widget.baseUnit);
    final currentUnit = compatible.contains(widget.entry.unit)
        ? widget.entry.unit
        : compatible.first;

    final unitDropdown = DropdownButtonHideUnderline(
      child: ButtonTheme(
        alignedDropdown: true,
        child: DropdownButton<QuantityUnit>(
          key: widget.dropdownKey,
          value: currentUnit,
          isDense: false,
          elevation: 2,
          iconSize: 24,
          style: Theme.of(context).textTheme.bodyLarge,
          items: [
            for (final unit in compatible)
              DropdownMenuItem(
                value: unit,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  child: Center(
                    child: Text(
                      unit.localizedSymbol(context.l10n),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
          ],
          onChanged: widget.enabled && compatible.length > 1
              ? (newUnit) {
                  if (newUnit != null) {
                    widget.onChanged(widget.entry.copyWith(unit: newUnit));
                  }
                }
              : null,
        ),
      ),
    );

    return Semantics(
      label: widget.semanticLabel ?? widget.labelText,
      child: TextField(
        key: widget.textFieldKey,
        controller: _controller,
        enabled: widget.enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: widget.labelText,
          errorText: widget.errorText,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 16,
          ),
          suffixIcon: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
            child: unitDropdown,
          ),
        ),
        onChanged: (val) {
          widget.onChanged(widget.entry.copyWith(amount: val));
        },
      ),
    );
  }
}
