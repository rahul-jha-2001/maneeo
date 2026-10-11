import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import 'package:uuid/uuid.dart';
import 'package:unknown/features/inventory/presentation/stock_ledger_sheet.dart';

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
  String? _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _deltaController.addListener(_onInputChanged);
    _reasonController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (_idempotencyKey != null) {
      _idempotencyKey = null; // Input changed, reset key
    }
  }

  @override
  void dispose() {
    _deltaController.removeListener(_onInputChanged);
    _reasonController.removeListener(_onInputChanged);
    _deltaController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final key = _idempotencyKey ?? const Uuid().v4();
    _idempotencyKey = key;
    try {
      await ref
          .read(inventoryControllerProvider)
          .adjustStock(
            productId: widget.product.id,
            delta: _deltaController.text,
            reason: _reasonController.text,
            idempotencyKey: key,
          );
      _idempotencyKey = null;
      if (mounted) Navigator.of(context).pop();
    } on ValidationException catch (error) {
      _idempotencyKey = null;
      if (mounted) setState(() => _error = error.message);
    } on AppException catch (error) {
      // Retain _idempotencyKey for uncertain retry
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not adjust stock: $error');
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
            const SizedBox(height: 8),
            TextButton.icon(
              key: const ValueKey('view-stock-history'),
              icon: const Icon(Icons.history),
              label: const Text('View stock history'),
              onPressed: () {
                Navigator.of(context).pop();
                showStockLedgerSheet(context: context, product: widget.product);
              },
            ),
          ],
        ),
      ),
    );
  }
}
