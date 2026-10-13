import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/domain/product.dart';

/// Asks before leaving the product form with edits that were not saved.
Future<bool?> showDiscardProductChangesDialog({required BuildContext context}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Discard changes?'),
      content: const Text('Your edits to this product have not been saved.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Keep editing'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
}

/// Asks before a product is made inactive. Nothing is deleted: stock, history,
/// ways to sell and barcode ownership are kept and the product can be restored.
Future<bool?> showDeactivateProductDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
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
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Make inactive'),
        ),
      ],
    ),
  );
}

/// Shows the product identity and asks whether to restore it. Cancel performs
/// no mutation.
Future<bool?> showRestoreProductDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Restore product'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            productName,
            style: Theme.of(ctx).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text('This product is inactive. Restore it?'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Restore product'),
        ),
      ],
    ),
  );
}

/// Runs a deactivation and returns a user-facing error, or null on success.
Future<String?> executeProductDeactivation({
  required InventoryController controller,
  required Product product,
  required String idempotencyKey,
}) async {
  try {
    await controller.deactivateProduct(product, idempotencyKey: idempotencyKey);
    return null;
  } on VersionConflictException {
    return 'This product changed since you opened it. Close it, review the '
        'latest version and try again.';
  } on AppException catch (error) {
    return error.message;
  } catch (error) {
    return 'Could not make the product inactive: $error';
  }
}
