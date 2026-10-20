import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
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
      appBar: AppBar(title: Text(context.l10n.inventoryInactiveTitle)),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.inactiveProductsLoadFailed,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => ref.invalidate(inactiveProductsProvider),
                  child: Text(context.l10n.tryAgain),
                ),
              ],
            ),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.l10n.inactiveProductsEmpty,
                  textAlign: TextAlign.center,
                ),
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
              context.l10n.inventoryInactiveStockKept(
                '${product.stockBaseQuantity}',
                product.baseUnit.singularName(context.l10n),
              ),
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
                  child: Text(context.l10n.inventoryRestore),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
