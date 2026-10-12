import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/domain/product.dart';

Future<bool?> showDeleteProductDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete product'),
      content: Text(
        'Are you sure you want to delete "$productName"? This will remove it from the catalog.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
}

Future<String?> executeProductDeletion({
  required InventoryController controller,
  required Product product,
  required String idempotencyKey,
}) async {
  try {
    await controller.deleteProduct(product, idempotencyKey: idempotencyKey);
    return null;
  } on ProductInUseException catch (error) {
    final reason = error.reason == ProductHistoryReason.stockHistory
        ? 'Cannot delete product with existing stock movements.'
        : 'Cannot delete product that has been billed.';
    return '$reason ${error.message}'.trim();
  } on AppException catch (error) {
    return error.message;
  } catch (error) {
    return 'Failed to delete product: $error';
  }
}
