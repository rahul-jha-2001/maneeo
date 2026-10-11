import 'package:flutter/material.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const emptyCartViewKey = ValueKey('empty-cart-view');

class BillCart extends StatelessWidget {
  const BillCart({
    required this.bill,
    required this.onIncrementLine,
    required this.onDecrementLine,
    required this.onEditQuantity,
    required this.onDeleteLine,
    this.highlightedLineId,
    this.isBusy = false,
    this.canEdit = true,
    super.key,
  });

  final Bill? bill;
  final ValueChanged<BillLine> onIncrementLine;
  final ValueChanged<BillLine> onDecrementLine;
  final ValueChanged<BillLine> onEditQuantity;
  final ValueChanged<BillLine> onDeleteLine;
  final String? highlightedLineId;
  final bool isBusy;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final lines = bill?.lines ?? const [];

    if (lines.isEmpty) {
      return Center(
        key: emptyCartViewKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                size: 40,
                color: colorScheme.outline.withAlpha(120),
              ),
              const SizedBox(height: 8),
              Text(
                'Cart is empty',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Scan barcodes or use "Search item" below to add products',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(top: 8, bottom: 80),
      itemCount: lines.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: 16,
        endIndent: 16,
        color: colorScheme.outlineVariant.withAlpha(80),
      ),
      itemBuilder: (context, index) {
        final line = lines[index];
        final isHighlighted = line.id == highlightedLineId;

        final qtyLabel = formatQuantity(
          baseQuantity: line.baseQuantity,
          baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
        );

        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          key: ValueKey('cart-line-${line.id}'),
          color: isHighlighted
              ? colorScheme.primaryContainer.withAlpha(90)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.productName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          Money.fromPaise(line.unitPricePaise).format(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          ' / ${line.sellingOptionLabel}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: ValueKey('decrement-line-${line.id}'),
                      icon: const Icon(Icons.remove, size: 18),
                      visualDensity: VisualDensity.compact,
                      onPressed: (isBusy || !canEdit)
                          ? null
                          : () => onDecrementLine(line),
                    ),
                    InkWell(
                      key: ValueKey('edit-quantity-line-${line.id}'),
                      onTap: (isBusy || !canEdit)
                          ? null
                          : () => onEditQuantity(line),
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          qtyLabel,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('increment-line-${line.id}'),
                      icon: const Icon(Icons.add, size: 18),
                      visualDensity: VisualDensity.compact,
                      onPressed: (isBusy || !canEdit)
                          ? null
                          : () => onIncrementLine(line),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 72,
                child: Text(
                  Money.fromPaise(line.lineTotalPaise).format(),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('remove-line-${line.id}'),
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: (isBusy || !canEdit)
                    ? null
                    : () => onDeleteLine(line),
              ),
            ],
          ),
        );
      },
    );
  }
}
