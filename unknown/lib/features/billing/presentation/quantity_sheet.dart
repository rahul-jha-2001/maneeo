import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/inventory/domain/product.dart';

const quantityInputKey = ValueKey('quantity-input');
const addQuantityKey = ValueKey('add-quantity');
const quantityDecrementKey = ValueKey('quantity-decrement');
const quantityIncrementKey = ValueKey('quantity-increment');

final class QuantitySelection {
  const QuantitySelection({
    required this.sellingOption,
    required this.quantityInput,
  });

  final SellingOption sellingOption;
  final String quantityInput;
}

Future<QuantitySelection?> showQuantitySheet({
  required BuildContext context,
  required Product product,
  required int Function(SellingOption option, String input) validate,
  SellingOption? initialOption,
  int? billNumber,
  ValueChanged<BuildContext>? onRouteBuilt,
}) {
  return showModalBottomSheet<QuantitySelection>(
    context: context,
    isScrollControlled: true,
    builder: (routeContext) {
      onRouteBuilt?.call(routeContext);
      return _QuantitySheet(
        product: product,
        initialOption: initialOption,
        validate: validate,
        billNumber: billNumber,
      );
    },
  );
}

class _QuantitySheet extends StatefulWidget {
  const _QuantitySheet({
    required this.product,
    required this.validate,
    this.initialOption,
    this.billNumber,
  });

  final Product product;
  final SellingOption? initialOption;
  final int Function(SellingOption option, String input) validate;
  final int? billNumber;

  @override
  State<_QuantitySheet> createState() => _QuantitySheetState();
}

class _QuantitySheetState extends State<_QuantitySheet> {
  final _quantity = TextEditingController();
  late SellingOption _selected =
      widget.initialOption ?? widget.product.activeSellingOptions.first;
  String? _error;

  @override
  void initState() {
    super.initState();
    _quantity.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  void _decrement() {
    final current = double.tryParse(_quantity.text.trim()) ?? 1.0;
    if (current > 1.0) {
      final newVal = current - 1.0;
      _quantity.text = newVal == newVal.roundToDouble()
          ? newVal.toInt().toString()
          : newVal.toString();
    } else {
      _quantity.text = '1';
    }
    setState(() => _error = null);
  }

  void _increment() {
    final current = double.tryParse(_quantity.text.trim()) ?? 0.0;
    final newVal = current + 1.0;
    _quantity.text = newVal == newVal.roundToDouble()
        ? newVal.toInt().toString()
        : newVal.toString();
    setState(() => _error = null);
  }

  void _submit() {
    try {
      widget.validate(_selected, _quantity.text);
      Navigator.of(context).pop(
        QuantitySelection(
          sellingOption: _selected,
          quantityInput: _quantity.text,
        ),
      );
    } on AppException catch (error) {
      setState(() => _error = error.message);
    }
  }

  int get _computedTotalPaise {
    final qty = double.tryParse(_quantity.text.trim());
    if (qty == null || qty <= 0) return 0;
    return (qty * _selected.pricePaise).round();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unitPriceStr = Money.fromPaise(_selected.pricePaise).format();
    final totalPaise = _computedTotalPaise;
    final totalStr = totalPaise > 0
        ? Money.fromPaise(totalPaise).format()
        : null;

    final targetLabel = widget.billNumber != null
        ? 'Bill #${widget.billNumber}'
        : 'Bill';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Add ${widget.product.name}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Target: $targetLabel • Stock: ${widget.product.stockBaseQuantity} ${widget.product.baseUnit.name}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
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
            const SizedBox(height: 16),
            DropdownButtonFormField<SellingOption>(
              initialValue: _selected,
              decoration: InputDecoration(
                labelText: 'Selling option',
                border: const OutlineInputBorder(),
                helperText: 'Unit price: $unitPriceStr per ${_selected.label}',
              ),
              items: [
                for (final option in widget.product.activeSellingOptions)
                  DropdownMenuItem(
                    value: option,
                    child: Text(
                      '${option.label} (${Money.fromPaise(option.pricePaise).format()})',
                    ),
                  ),
              ],
              onChanged: (option) {
                if (option != null) setState(() => _selected = option);
              },
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton.filledTonal(
                  key: quantityDecrementKey,
                  onPressed: _decrement,
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: quantityInputKey,
                    controller: _quantity,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Quantity (${_selected.label})',
                      border: const OutlineInputBorder(),
                      errorText: _error,
                      suffixText: _selected.label,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  key: quantityIncrementKey,
                  onPressed: _increment,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (totalStr != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Calculated Line Total:',
                      style: theme.textTheme.bodyMedium,
                    ),
                    Text(
                      totalStr,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: addQuantityKey,
              onPressed: _submit,
              child: Text(
                widget.billNumber != null
                    ? (totalStr != null
                          ? 'Add $totalStr to $targetLabel'
                          : 'Add to $targetLabel')
                    : 'Add to bill',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
