import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/quantity_preview.dart';
import 'package:unknown/features/billing/presentation/quantity_sheet.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';

class MeasuredQuantityInput extends StatefulWidget {
  const MeasuredQuantityInput({
    required this.baseUnit,
    required this.option,
    this.initialBaseQuantity,
    required this.onChanged,
    super.key,
  });

  final BaseUnit baseUnit;
  final SellingOption option;
  final int? initialBaseQuantity;
  final void Function(int? baseQuantity, String? error) onChanged;

  @override
  State<MeasuredQuantityInput> createState() => _MeasuredQuantityInputState();
}

class _MeasuredQuantityInputState extends State<MeasuredQuantityInput> {
  late final List<int> _quicks;
  int? _selectedQuickQuantity;
  bool _isCustomSelected = false;
  late final TextEditingController _controller;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _quicks = quickBaseQuantities(widget.baseUnit);
    _controller = TextEditingController();

    final initial = widget.initialBaseQuantity;
    if (initial != null && initial > 0) {
      if (_quicks.contains(initial)) {
        _selectedQuickQuantity = initial;
        _isCustomSelected = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onChanged(initial, null);
        });
      } else {
        _isCustomSelected = true;
        _selectedQuickQuantity = null;
        _controller.text = formatQuantity(
          baseQuantity: initial,
          baseUnitsPerInputUnit: widget.option.baseUnitsPerInputUnit,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onChanged(initial, null);
        });
      }
    } else if (_quicks.isEmpty) {
      _isCustomSelected = true;
    }

    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(MeasuredQuantityInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.option.id != widget.option.id) {
      _controller.removeListener(_onTextChanged);
      _controller.clear();
      _selectedQuickQuantity = null;
      _isCustomSelected = _quicks.isEmpty;
      _validationError = null;
      _controller.addListener(_onTextChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(null, null);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (!_isCustomSelected) return;
    _validateAndNotify();
  }

  void _validateAndNotify() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _validationError = null);
      widget.onChanged(null, null);
      return;
    }

    try {
      final baseQty = parseBaseQuantity(
        input: text,
        baseUnitsPerInputUnit: widget.option.baseUnitsPerInputUnit,
      );
      if (baseQty <= 0) {
        setState(() => _validationError = context.l10n.billingQtyErrorPositive);
        widget.onChanged(null, _validationError);
      } else {
        setState(() => _validationError = null);
        widget.onChanged(baseQty, null);
      }
    } on ArgumentError catch (e) {
      final error = e.message.toString().contains('cannot be represented')
          ? context.l10n.billingQtyErrorTooSmall
          : context.l10n.billingQtyErrorPositive;
      setState(() => _validationError = error);
      widget.onChanged(null, error);
    }
  }

  void _selectQuick(int qty) {
    setState(() {
      _selectedQuickQuantity = qty;
      _isCustomSelected = false;
      _validationError = null;
    });
    widget.onChanged(qty, null);
  }

  void _selectCustom() {
    setState(() {
      _isCustomSelected = true;
      _selectedQuickQuantity = null;
    });
    _validateAndNotify();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_quicks.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final qty in _quicks)
                ChoiceChip(
                  label: Text(formatBaseQuantity(widget.baseUnit, qty)),
                  selected: !_isCustomSelected && _selectedQuickQuantity == qty,
                  onSelected: (_) => _selectQuick(qty),
                ),
              ChoiceChip(
                label: Text(context.l10n.billingQtyCustom),
                selected: _isCustomSelected,
                onSelected: (_) => _selectCustom(),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_isCustomSelected)
          TextField(
            key: quantityInputKey,
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: context.l10n.billingQtyInputLabel(widget.option.label),
              border: const OutlineInputBorder(),
              errorText: _validationError,
              suffixText: widget.option.label,
            ),
          ),
      ],
    );
  }
}
