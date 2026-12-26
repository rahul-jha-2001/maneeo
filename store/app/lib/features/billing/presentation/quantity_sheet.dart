import 'package:flutter/material.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/features/billing/domain/quantity_preview.dart';
import 'package:maneeo/features/billing/presentation/quantity/fixed_pack_stepper.dart';
import 'package:maneeo/features/billing/presentation/quantity/measured_quantity_input.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

const quantityInputKey = ValueKey('quantity-input');
const addQuantityKey = ValueKey('add-quantity');
const quantityDecrementKey = ValueKey('quantity-decrement');
const quantityIncrementKey = ValueKey('quantity-increment');

final class QuantitySelection {
  const QuantitySelection({
    required this.sellingOption,
    required this.baseQuantity,
  });

  final SellingOption sellingOption;
  final int baseQuantity;
}

enum QuantitySheetIntent { add, edit }

String _cleanMoney(int paise) {
  final str = Money.fromPaise(paise).format();
  return str.endsWith('.00') ? str.substring(0, str.length - 3) : str;
}

Future<QuantitySelection?> showQuantitySheet({
  required BuildContext context,
  required Product product,
  int? billNumber,
  SellingOption? preselected,
  int? initialBaseQuantity,
  bool allowOptionChange = true,
  QuantitySheetIntent intent = QuantitySheetIntent.add,
  ValueChanged<BuildContext>? onRouteBuilt,
}) {
  final activeOptions = product.activeSellingOptions
      .where((o) => o.isActive)
      .toList();
  if (activeOptions.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.billingQtyNoActiveOption)),
    );
    return Future.value(null);
  }

  return showModalBottomSheet<QuantitySelection>(
    context: context,
    isScrollControlled: true,
    builder: (routeContext) {
      onRouteBuilt?.call(routeContext);
      return _QuantitySheet(
        product: product,
        billNumber: billNumber,
        preselected: preselected,
        initialBaseQuantity: initialBaseQuantity,
        allowOptionChange: allowOptionChange,
        intent: intent,
      );
    },
  );
}

class _QuantitySheet extends StatefulWidget {
  const _QuantitySheet({
    required this.product,
    this.billNumber,
    this.preselected,
    this.initialBaseQuantity,
    this.allowOptionChange = true,
    this.intent = QuantitySheetIntent.add,
  });

  final Product product;
  final int? billNumber;
  final SellingOption? preselected;
  final int? initialBaseQuantity;
  final bool allowOptionChange;
  final QuantitySheetIntent intent;

  @override
  State<_QuantitySheet> createState() => _QuantitySheetState();
}

class _QuantitySheetState extends State<_QuantitySheet> {
  late final List<SellingOption> _sortedActiveOptions;
  late SellingOption _selected;
  int? _baseQuantity;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _sortedActiveOptions =
        widget.product.activeSellingOptions.where((o) => o.isActive).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final pre = widget.preselected;
    if (pre != null &&
        pre.isActive &&
        _sortedActiveOptions.any((o) => o.id == pre.id)) {
      _selected = _sortedActiveOptions.firstWhere((o) => o.id == pre.id);
    } else {
      _selected = _sortedActiveOptions.first;
    }

    _baseQuantity = widget.initialBaseQuantity;
  }

  void _onOptionChanged(SellingOption? newOption) {
    if (newOption == null || newOption.id == _selected.id) return;
    setState(() {
      _selected = newOption;
      _baseQuantity = null;
      _inputError = null;
    });
  }

  void _onMeasuredChanged(int? baseQty, String? error) {
    setState(() {
      _baseQuantity = baseQty;
      _inputError = error;
    });
  }

  void _onFixedChanged(int baseQty) {
    setState(() {
      _baseQuantity = baseQty;
      _inputError = null;
    });
  }

  void _submit() {
    final qty = _baseQuantity;
    if (qty == null || qty <= 0) return;

    Navigator.of(context)
        .pop(QuantitySelection(sellingOption: _selected, baseQuantity: qty));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final l10n = context.l10n;
    final billNumber = widget.billNumber;
    final targetHeader = widget.intent == QuantitySheetIntent.edit
        ? (billNumber != null
              ? l10n.billingQtyHeaderEditBill(billNumber)
              : l10n.billingQtyHeaderEdit)
        : (billNumber != null
              ? l10n.billingQtyHeaderAddBill(billNumber)
              : l10n.billingQtyHeaderAdd);

    QuantityPreview? preview;
    if (_baseQuantity != null && _baseQuantity! > 0) {
      try {
        preview = previewLine(
          option: _selected,
          baseQuantity: _baseQuantity!,
          stockBaseQuantity: widget.product.stockBaseQuantity,
        );
      } catch (_) {
        preview = null;
      }
    }

    final totalStr = preview != null ? _cleanMoney(preview.totalPaise) : null;

    final canSubmit =
        preview != null &&
        _inputError == null &&
        _baseQuantity != null &&
        _baseQuantity! > 0;

    final submitLabel = widget.intent == QuantitySheetIntent.edit
        ? (totalStr != null
              ? l10n.billingQtyUpdateLineTotal(totalStr)
              : l10n.billingQtyUpdateLine)
        : (billNumber != null
              ? (totalStr != null
                    ? l10n.billingQtyAddTotalToBillNumber(totalStr, billNumber)
                    : l10n.billingQtyAddToBillNumber(billNumber))
              : (totalStr != null
                    ? l10n.billingQtyAddTotalToBill(totalStr)
                    : l10n.billingQtyAddToBill));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          targetHeader,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.product.name,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.billingQtyCurrentStock(
                            formatBaseQuantity(
                              widget.product.baseUnit,
                              widget.product.stockBaseQuantity,
                            ),
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (widget.allowOptionChange) ...[
                DropdownButtonFormField<SellingOption>(
                  isExpanded: true,
                  initialValue: _selected,
                  decoration: InputDecoration(
                    labelText: l10n.billingQtySellingOption,
                    border: const OutlineInputBorder(),
                    helperText: l10n.billingQtyUnitPrice(
                      formatOptionPrice(
                        _selected,
                        widget.product.baseUnit,
                        l10n,
                      ),
                    ),
                    helperMaxLines: 2,
                  ),
                  items: [
                    for (final option in _sortedActiveOptions)
                      DropdownMenuItem(
                        value: option,
                        child: Text(
                          '${option.label} (${_cleanMoney(option.pricePaise)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _onOptionChanged,
                ),
                const SizedBox(height: 16),
              ],
              if (_selected.kind == SellingOptionKind.measured)
                MeasuredQuantityInput(
                  key: ValueKey('measured-${_selected.id}'),
                  baseUnit: widget.product.baseUnit,
                  option: _selected,
                  initialBaseQuantity: _baseQuantity,
                  onChanged: _onMeasuredChanged,
                )
              else
                FixedPackStepper(
                  key: ValueKey('fixed-${_selected.id}'),
                  option: _selected,
                  initialBaseQuantity: _baseQuantity,
                  onChanged: _onFixedChanged,
                ),
              const SizedBox(height: 12),
              if (preview != null) ...[
                if (preview.exceedsStock)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.product.stockBaseQuantity <= 0)
                          Text(
                            l10n.billingQtyStockShowsCanAdd(
                              formatBaseQuantity(
                                widget.product.baseUnit,
                                widget.product.stockBaseQuantity,
                                l10n: l10n,
                              ),
                            ),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        else
                          Text(
                            l10n.billingQtyOnlyAvailable(
                              formatBaseQuantity(
                                widget.product.baseUnit,
                                widget.product.stockBaseQuantity,
                                l10n: l10n,
                              ),
                            ),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.billingQtyProjectedAfterLine(
                            formatBaseQuantity(
                              widget.product.baseUnit,
                              preview.projectedBaseQuantity,
                              l10n: l10n,
                            ),
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.billingQtyUses(
                        formatBaseQuantity(
                          widget.product.baseUnit,
                          preview.baseQuantity,
                          l10n: l10n,
                        ),
                        formatBaseQuantity(
                          widget.product.baseUnit,
                          preview.projectedBaseQuantity,
                          l10n: l10n,
                        ),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (totalStr != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.billingQtyCalculatedTotal,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          totalStr,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              FilledButton(
                key: addQuantityKey,
                onPressed: canSubmit ? _submit : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(submitLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
