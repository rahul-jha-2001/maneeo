import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/line_presentation.dart';
import 'package:maneeo/features/billing/domain/reserved_stock.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';

const emptyCartViewKey = ValueKey('empty-cart-view');

const stockShortageBannerKey = ValueKey('stock-shortage-banner');

class BillCart extends StatefulWidget {
  const BillCart({
    required this.bill,
    required this.onIncrementLine,
    required this.onDecrementLine,
    required this.onEditQuantity,
    required this.onDeleteLine,
    this.highlightedLineId,
    this.stockShortage,
    this.stockShortages = const [],
    this.stockLevels = const {},
    this.isBusy = false,
    this.canEdit = true,
    this.scrollController,
    super.key,
  });

  final Bill? bill;
  final ValueChanged<BillLine> onIncrementLine;
  final ValueChanged<BillLine> onDecrementLine;
  final ValueChanged<BillLine> onEditQuantity;
  final ValueChanged<BillLine> onDeleteLine;
  final String? highlightedLineId;

  /// Checkout refused this product for lack of stock. Every line of the
  /// product is marked: the backend aggregates the requirement per product.
  final StockShortage? stockShortage;

  /// Multiple short products for the bill (e.g. from the pre-pay check).
  final List<StockShortage> stockShortages;

  /// Stock and committed stock by product id, to warn about billing into
  /// stock reserved for orders. Absent products never warn.
  final Map<String, ProductStockLevel> stockLevels;
  final bool isBusy;
  final bool canEdit;
  final ScrollController? scrollController;

  @override
  State<BillCart> createState() => _BillCartState();
}

class _BillCartState extends State<BillCart> {
  final FocusNode _shortageFocus = FocusNode(debugLabel: 'shortage-quantity');

  bool get _hasShortages =>
      widget.stockShortage != null || widget.stockShortages.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasShortages) _focusAfterFrame();
  }

  @override
  void didUpdateWidget(BillCart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_hasShortages &&
        (widget.stockShortage != oldWidget.stockShortage ||
            !listEquals(widget.stockShortages, oldWidget.stockShortages))) {
      _focusAfterFrame();
    }
  }

  void _focusAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shortageFocus.context != null) {
        _shortageFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _shortageFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bill = widget.bill;
    final onIncrementLine = widget.onIncrementLine;
    final onDecrementLine = widget.onDecrementLine;
    final onEditQuantity = widget.onEditQuantity;
    final onDeleteLine = widget.onDeleteLine;
    final highlightedLineId = widget.highlightedLineId;
    final isBusy = widget.isBusy;
    final canEdit = widget.canEdit;
    final shortagesByProduct = <String, StockShortage>{
      if (widget.stockShortage != null)
        widget.stockShortage!.productId: widget.stockShortage!,
      for (final shortage in widget.stockShortages)
        shortage.productId: shortage,
    };
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final lines = bill?.lines ?? const [];
    final billed = <String, int>{};
    for (final line in lines) {
      billed[line.productId] =
          (billed[line.productId] ?? 0) + line.baseQuantity;
    }

    if (lines.isEmpty) {
      return Center(
        key: emptyCartViewKey,
        child: SingleChildScrollView(
          controller: widget.scrollController,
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
                context.l10n.billingCartEmpty,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.billingCartEmptyHint,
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

    final firstShortByProduct = <String, int>{};
    if (shortagesByProduct.isNotEmpty) {
      for (var i = 0; i < lines.length; i++) {
        final productId = lines[i].productId;
        if (shortagesByProduct.containsKey(productId)) {
          firstShortByProduct.putIfAbsent(productId, () => i);
        }
      }
    }
    final firstShortOverall = firstShortByProduct.isEmpty
        ? -1
        : firstShortByProduct.values.reduce((a, b) => a < b ? a : b);
    final firstEditableShort = (firstShortOverall < 0 || isBusy || !canEdit)
        ? -1
        : firstShortOverall;

    return ListView.separated(
      controller: widget.scrollController,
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

        final presentation = presentLine(line, context.l10n);
        final editable = !isBusy && canEdit;
        final level = widget.stockLevels[line.productId];
        final isReserved =
            level != null &&
            reservedForOrders(
              level.stock,
              level.committed,
              billed[line.productId] ?? 0,
            );
        final lineShortage = shortagesByProduct[line.productId];
        final isShort = lineShortage != null;

        final row = AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          key: ValueKey('cart-line-${line.id}'),
          color: isShort
              ? colorScheme.errorContainer.withAlpha(110)
              : isHighlighted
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
                    Text(
                      presentation.detail,
                      key: ValueKey('line-detail-${line.id}'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (isReserved)
                      Padding(
                        key: ValueKey('reserved-line-${line.id}'),
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: colorScheme.tertiary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                context.l10n.ordersReservedWarning,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.tertiary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (isShort)
                      Padding(
                        key: ValueKey('shortage-line-${line.id}'),
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 16,
                              color: colorScheme.error,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                context.l10n.billingShortOnStock,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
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
                    if (presentation.usesStepper)
                      IconButton(
                        key: ValueKey('decrement-line-${line.id}'),
                        icon: const Icon(Icons.remove, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: editable
                            ? () => onDecrementLine(line)
                            : null,
                      ),
                    InkWell(
                      key: ValueKey('edit-quantity-line-${line.id}'),
                      focusNode: index == firstEditableShort
                          ? _shortageFocus
                          : null,
                      onTap: editable ? () => onEditQuantity(line) : null,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          presentation.quantityLabel,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (presentation.usesStepper)
                      IconButton(
                        key: ValueKey('increment-line-${line.id}'),
                        icon: const Icon(Icons.add, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: editable
                            ? () => onIncrementLine(line)
                            : null,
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

        if (lineShortage == null ||
            firstShortByProduct[line.productId] != index) {
          return row;
        }
        final unit = line.productBaseUnit;
        final message = context.l10n.billingStockShortage(
          formatBaseQuantity(
            unit,
            lineShortage.requiredBaseQuantity,
            l10n: context.l10n,
          ),
          formatBaseQuantity(
            unit,
            lineShortage.availableBaseQuantity,
            l10n: context.l10n,
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              container: true,
              label: message,
              child: ExcludeSemantics(
                child: Container(
                  key: index == firstShortOverall
                      ? stockShortageBannerKey
                      : ValueKey(
                          'stock-shortage-banner-${lineShortage.productId}',
                        ),
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 20,
                        color: colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            row,
          ],
        );
      },
    );
  }
}
