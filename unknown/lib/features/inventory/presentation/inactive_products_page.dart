import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:unknown/features/inventory/presentation/product_restore_flow.dart';

/// Products the shopkeeper stopped carrying. They keep their stock, history
/// and barcodes, and can be restored from here even without a barcode.
class InactiveProductsPage extends ConsumerWidget {
  const InactiveProductsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(inactiveProductsProvider);
    final session = ref.watch(sessionControllerProvider);
    final canRestore =
        session is SessionReady &&
        session.selectedStore.can('catalog.write') &&
        !watchInventoryWritesBlocked(ref);

    return Scaffold(
      appBar: AppBar(title: const Text('Inactive products')),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load inactive products: $error'),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No inactive products'),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, index) => _InactiveTile(
              product: items[index],
              onRestore: canRestore
                  ? () => confirmAndRestoreProduct(
                      context: context,
                      ref: ref,
                      product: items[index],
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}

class _InactiveTile extends StatelessWidget {
  const _InactiveTile({required this.product, this.onRestore});

  final Product product;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Inactive · ${product.stockBaseQuantity} '
              '${product.baseUnit.name} kept in stock',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (onRestore != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  key: ValueKey('restore-product-${product.id}'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onRestore,
                  child: const Text('Restore'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
