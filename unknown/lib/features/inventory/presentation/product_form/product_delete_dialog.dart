import 'package:flutter/material.dart';

enum ProductRemovalChoice { cancel, deactivate, deletePermanently }

/// The first-level removal dialog.
/// Offers:
/// - Cancel
/// - Delete permanently (visually secondary)
/// - Make inactive (emphasized primary action)
Future<ProductRemovalChoice?> showProductRemovalDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<ProductRemovalChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Stop carrying product?'),
      content: Text(
        '"$productName" will be hidden from Inventory and Billing. Its stock, '
        'history and barcode are kept, and you can restore it later.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(ProductRemovalChoice.cancel),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('delete-permanently-action'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () =>
              Navigator.of(ctx).pop(ProductRemovalChoice.deletePermanently),
          child: const Text('Delete permanently'),
        ),
        FilledButton(
          key: const ValueKey('make-inactive-action'),
          onPressed: () =>
              Navigator.of(ctx).pop(ProductRemovalChoice.deactivate),
          child: const Text('Make inactive'),
        ),
      ],
    ),
  );
}

/// Second-level confirmation dialog for permanent deletion.
/// Explains that only unused products (never stocked or billed) can be deleted.
Future<bool?> showPermanentDeleteConfirmDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Delete permanently?'),
      content: Text(
        'Only products that have never been stocked or billed can be permanently deleted.\n\n'
        'Are you sure you want to permanently delete "$productName"? This action cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('confirm-permanent-delete-button'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete permanently'),
        ),
      ],
    ),
  );
}

/// Dialog shown when a product cannot be permanently deleted because it has history.
/// Leaves the product form visible and offers deactivation as a safe alternative.
Future<bool?> showCannotDeleteProductDialog({
  required BuildContext context,
  required String productName,
  List<String> reasons = const [],
}) {
  final explanations = reasons.map(_deletionBlockerExplanation).toList();
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Cannot delete product'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('"$productName" cannot be permanently deleted.'),
          const SizedBox(height: 12),
          if (explanations.isEmpty)
            const Text('It has stock or recorded history.')
          else
            for (final explanation in explanations) ...[
              Text(explanation),
              const SizedBox(height: 6),
            ],
          const SizedBox(height: 6),
          const Text(
            'Make it inactive instead to hide it from Inventory and Billing while keeping its history.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('offer-make-inactive-button'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Make inactive'),
        ),
      ],
    ),
  );
}

String _deletionBlockerExplanation(String reason) => switch (reason) {
  'nonzero_stock' => 'This product still has stock.',
  'ledger_history' => 'Stock movements have already been recorded.',
  'bill_history' => 'This product appears on a bill.',
  _ => 'This product has recorded history.',
};
