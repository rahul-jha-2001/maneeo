import 'package:flutter/material.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/receive_stock_page.dart';

const postSaveAddStockKey = ValueKey('post-save-add-stock');
const postSaveDoneKey = ValueKey('post-save-done');

Future<Product> showPostSaveStockSheet({
  required BuildContext context,
  required Product product,
}) async {
  final addStock = await showModalBottomSheet<bool>(
    context: context,
    isDismissible: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Product saved', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '${product.name} has zero stock until you record what arrived.',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: postSaveAddStockKey,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Add stock now'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: postSaveDoneKey,
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    ),
  );

  if (addStock == true && context.mounted) {
    final updated = await Navigator.of(context).push<Product>(
      MaterialPageRoute(builder: (_) => ReceiveStockPage(product: product)),
    );
    return updated ?? product;
  }
  return product;
}
