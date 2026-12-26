import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:maneeo/features/inventory/presentation/receive_stock_page.dart';

/// Active products whose recorded stock is below zero so the shopkeeper can
/// receive missing deliveries.
class BelowZeroProductsPage extends ConsumerWidget {
  const BelowZeroProductsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(belowZeroProductsProvider);
    final session = ref.watch(sessionControllerProvider);
    final canAdjustStock =
        session is SessionReady &&
        session.selectedStore.can('inventory.adjust') &&
        !watchInventoryWritesBlocked(ref);

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.inventoryBelowZeroTitle)),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.belowZeroProductsLoadFailed,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => ref.invalidate(belowZeroProductsProvider),
                  child: Text(context.l10n.tryAgain),
                ),
              ],
            ),
          ),
        ),
        data: (items) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(belowZeroProductsProvider);
              await ref
                  .read(belowZeroProductsProvider.future)
                  .then((_) {}, onError: (_) {});
            },
            child: items.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              context.l10n.belowZeroProductsEmpty,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _BelowZeroTile(
                      product: items[index],
                      onReceiveStock: canAdjustStock
                          ? () => Navigator.of(context).push<Product>(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ReceiveStockPage(product: items[index]),
                              ),
                            )
                          : null,
                    ),
                  ),
          );
        },
      ),
    );
  }
}

class _BelowZeroTile extends StatelessWidget {
  const _BelowZeroTile({required this.product, this.onReceiveStock});

  final Product product;
  final VoidCallback? onReceiveStock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              formatBaseQuantity(
                product.baseUnit,
                product.stockBaseQuantity,
                l10n: context.l10n,
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            if (onReceiveStock != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  key: ValueKey('receive-stock-${product.id}'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onReceiveStock,
                  child: Text(context.l10n.inventoryReceiveStock),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
