import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/l10n/app_localizations.dart';

Future<void> showStockLedgerSheet({
  required BuildContext context,
  required Product product,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StockLedgerSheet(product: product),
  );
}

class StockLedgerSheet extends ConsumerWidget {
  const StockLedgerSheet({super.key, required this.product});

  final Product product;

  String _formatReceiptUnit(AppLocalizations l10n, ReceiptInputUnit? unit) =>
      switch (unit) {
        ReceiptInputUnit.piece => l10n.inventoryUnitItems,
        ReceiptInputUnit.gram => 'g',
        ReceiptInputUnit.kilogram => 'kg',
        ReceiptInputUnit.millilitre => 'ml',
        ReceiptInputUnit.litre => l10n.inventoryUnitLitre,
        null => '',
      };

  String _transactionTypeName(AppLocalizations l10n, StockTransactionType t) =>
      switch (t) {
        StockTransactionType.opening => l10n.inventoryTxOpening,
        StockTransactionType.addition => l10n.inventoryTxAddition,
        StockTransactionType.correction => l10n.inventoryTxCorrection,
        StockTransactionType.sale => l10n.inventoryTxSale,
      };

  String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final year = local.year.toString();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$year-$month-$day $hour:$minute';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledgerAsync = ref.watch(productLedgerProvider(product.id));

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            style: Theme.of(context).textTheme.titleLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            context.l10n.inventoryLedgerCurrentStock(
                              '${product.stockBaseQuantity}',
                              product.baseUnit.singularName(context.l10n),
                            ),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: context.l10n.inventoryRefreshLedgerTooltip,
                      onPressed: () =>
                          ref.refresh(productLedgerProvider(product.id)),
                    ),
                  ],
                ),
                const Divider(height: 16),
                Expanded(
                  child: ledgerAsync.when(
                    data: (transactions) {
                      if (transactions.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.history,
                                size: 48,
                                color: Theme.of(context).colorScheme.outline,
                              ),
                              const SizedBox(height: 8),
                              Text(context.l10n.inventoryNoMovements),
                            ],
                          ),
                        );
                      }

                      final sorted = [...transactions]
                        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

                      return ListView.separated(
                        controller: scrollController,
                        itemCount: sorted.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final tx = sorted[index];
                          final theme = Theme.of(context);
                          final bool isPositive;
                          final String deltaText;
                          final Color deltaColor;
                          String? secondaryText;
                          String? sellingPriceText;

                          if (tx.type == StockTransactionType.addition &&
                              tx.receiptKind != null) {
                            isPositive = true;
                            deltaColor = AppColors.success;
                            if (tx.receiptKind == StockReceiptKind.pack) {
                              deltaText =
                                  '${tx.receiptInputQuantity ?? ''} × ${tx.receiptUnitLabel ?? ''}'
                                      .trim();
                            } else {
                              final unitStr = _formatReceiptUnit(
                                context.l10n,
                                tx.receiptInputUnit,
                              );
                              deltaText =
                                  '${tx.receiptInputQuantity ?? ''} $unitStr'
                                      .trim();
                            }
                            if (tx.receiptTotalCostPaise
                                case final costPaise?) {
                              secondaryText = context.l10n.inventoryTotalCost(
                                Money.fromPaise(costPaise).format(),
                              );
                            } else if (tx.reason != null &&
                                tx.reason!.trim().isNotEmpty) {
                              secondaryText = tx.reason;
                            }
                            final sellingPricePaise =
                                tx.receiptSellingPricePaise;
                            final sellingPriceBasis =
                                tx.receiptSellingPriceBasisBaseQuantity;
                            if (sellingPricePaise != null &&
                                sellingPriceBasis != null) {
                              sellingPriceText = context.l10n
                                  .inventoryReceiptSellingPriceHistory(
                                    Money.fromPaise(sellingPricePaise).format(),
                                    formatBaseQuantity(
                                      product.baseUnit,
                                      sellingPriceBasis,
                                      l10n: context.l10n,
                                    ),
                                  );
                            }
                          } else {
                            // Non-receipt movements (stock corrections, adjustments, legacy additions)
                            final correctionDelta = tx.deltaBaseQuantity;
                            isPositive = correctionDelta > 0;
                            deltaColor = isPositive
                                ? AppColors.success
                                : theme.colorScheme.error;
                            final formatted = formatBaseQuantity(
                              product.baseUnit,
                              correctionDelta,
                              l10n: context.l10n,
                            );
                            deltaText = isPositive ? '+$formatted' : formatted;
                            if (tx.reason != null &&
                                tx.reason!.trim().isNotEmpty) {
                              secondaryText = tx.reason;
                            }
                          }

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: isPositive
                                  ? AppColors.successContainer
                                  : theme.colorScheme.errorContainer,
                              child: Icon(
                                isPositive
                                    ? Icons.arrow_upward
                                    : Icons.arrow_downward,
                                color: deltaColor,
                                size: 20,
                              ),
                            ),
                            title: Row(
                              children: [
                                Text(
                                  deltaText,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: deltaColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    _transactionTypeName(context.l10n, tx.type),
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (secondaryText != null)
                                  Text(
                                    secondaryText,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                if (sellingPriceText != null)
                                  Text(
                                    sellingPriceText,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                Text(
                                  _formatDateTime(tx.createdAt),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 40,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            error is AppException
                                ? userMessageFor(context.l10n, error)
                                : context.l10n.inventoryLedgerLoadFailed,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: () =>
                                ref.refresh(productLedgerProvider(product.id)),
                            child: Text(context.l10n.inventoryRetry),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
