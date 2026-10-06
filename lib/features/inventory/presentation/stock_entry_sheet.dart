import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';

const stockDeltaKey = ValueKey('stock-delta');
const stockReasonKey = ValueKey('stock-reason');
const submitStockAdjustmentKey = ValueKey('submit-stock-adjustment');

class StockEntrySheet extends ConsumerStatefulWidget {
  const StockEntrySheet({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<StockEntrySheet> createState() => _StockEntrySheetState();
}

class _StockEntrySheetState extends ConsumerState<StockEntrySheet> {
  final _deltaController = TextEditingController();
  final _reasonController = TextEditingController();
  String? _error;
  var _saving = false;

  @override
  void dispose() {
    _deltaController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(inventoryControllerProvider)
          .adjustStock(
            productId: widget.product.id,
            delta: _deltaController.text,
            reason: _reasonController.text,
          );
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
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
              'Adjust ${widget.product.name} stock',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              key: stockDeltaKey,
              controller: _deltaController,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(
                labelText: 'Quantity change',
                helperText: 'Use a negative number for a correction',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: stockReasonKey,
              controller: _reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: submitStockAdjustmentKey,
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? 'Saving…' : 'Save stock'),
            ),
          ],
        ),
      ),
    );
  }
}
