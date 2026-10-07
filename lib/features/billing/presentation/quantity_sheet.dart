import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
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
}) {
  return showModalBottomSheet<QuantitySelection>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _QuantitySheet(product: product, validate: validate),
  );
}

class _QuantitySheet extends StatefulWidget {
  const _QuantitySheet({required this.product, required this.validate});

  final Product product;
  final int Function(SellingOption option, String input) validate;

  @override
  State<_QuantitySheet> createState() => _QuantitySheetState();
}

class _QuantitySheetState extends State<_QuantitySheet> {
  final _quantity = TextEditingController();
  late SellingOption _selected = widget.product.sellingOptions.first;
  String? _error;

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

  @override
  Widget build(BuildContext context) {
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
            Text(
              'Add ${widget.product.name}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<SellingOption>(
              initialValue: _selected,
              decoration: const InputDecoration(
                labelText: 'Selling option',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final option in widget.product.sellingOptions)
                  DropdownMenuItem(value: option, child: Text(option.label)),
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
            const SizedBox(height: 16),
            FilledButton(
              key: addQuantityKey,
              onPressed: _submit,
              child: const Text('Add to bill'),
            ),
          ],
        ),
      ),
    );
  }
}
