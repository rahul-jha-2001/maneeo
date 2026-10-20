import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:unknown/features/inventory/presentation/product_form/quantity_unit_field.dart';
import 'package:uuid/uuid.dart';

const correctionDirectionKey = ValueKey('correction-direction');
const correctionQuantityKey = ValueKey('correction-quantity');
const correctionReasonKey = ValueKey('correction-reason');
const correctionSubmitKey = ValueKey('correction-submit');

enum CorrectionDirection { increase, decrease }

Future<Product?> showStockCorrectionSheet({
  required BuildContext context,
  required Product product,
}) {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StockCorrectionSheet(product: product),
  );
}

class StockCorrectionSheet extends ConsumerStatefulWidget {
  const StockCorrectionSheet({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<StockCorrectionSheet> createState() =>
      _StockCorrectionSheetState();
}

class _StockCorrectionSheetState extends ConsumerState<StockCorrectionSheet> {
  var _direction = CorrectionDirection.increase;
  late QuantityEntry _quantityEntry;
  final _reasonController = TextEditingController();

  String? _error;
  var _submitting = false;
  String? _idempotencyKey;
  String? _lastInputSignature;

  @override
  void initState() {
    super.initState();
    final defaultUnit = compatibleUnitsForBase(widget.product.baseUnit).last;
    _quantityEntry = QuantityEntry(amount: '', unit: defaultUnit);
    _reasonController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    final sig =
        '$_direction:${_quantityEntry.amount}:${_quantityEntry.unit}:${_reasonController.text}';
    if (_lastInputSignature != sig) {
      _lastInputSignature = sig;
      _idempotencyKey = null;
    }
  }

  @override
  void dispose() {
    _reasonController.removeListener(_onInputChanged);
    _reasonController.dispose();
    super.dispose();
  }

  String? _computeSummary() {
    final trimmedAmount = _quantityEntry.amount.trim();
    if (trimmedAmount.isEmpty) return null;
    final l10n = context.l10n;
    final unit = _quantityEntry.unit.localizedSymbol(l10n);
    return _direction == CorrectionDirection.increase
        ? l10n.inventoryCorrectionSummaryIncrease(trimmedAmount, unit)
        : l10n.inventoryCorrectionSummaryDecrease(trimmedAmount, unit);
  }

  Future<void> _submit() async {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = context.l10n.inventoryReasonRequired);
      return;
    }

    int? baseQty;
    try {
      baseQty = quantityEntryToBaseQuantity(
        _quantityEntry,
        expectedBaseUnit: widget.product.baseUnit,
        emptyIsNull: true,
      );
    } on ValidationException catch (e) {
      setState(() => _error = userMessageFor(context.l10n, e));
      return;
    }
    if (baseQty == null || baseQty <= 0) {
      setState(() => _error = context.l10n.inventoryEnterValidQuantity);
      return;
    }

    final signedBase = _direction == CorrectionDirection.increase
        ? baseQty
        : -baseQty;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final key = _idempotencyKey ??= const Uuid().v4();
    try {
      final updated = await ref
          .read(inventoryControllerProvider)
          .correctStock(
            productId: widget.product.id,
            signedBaseQuantity: signedBase,
            reason: reason,
            idempotencyKey: key,
          );
      _idempotencyKey = null;
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } on ValidationException catch (e) {
      _idempotencyKey = null;
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } on NetworkUnavailableException catch (e) {
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } on ServerUnavailableException catch (e) {
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } on AppException catch (e) {
      _idempotencyKey = null;
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } catch (e) {
      if (mounted) {
        setState(() => _error = context.l10n.inventoryCorrectFailed('$e'));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _computeSummary();
    final writesBlocked = watchInventoryWritesBlocked(ref);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.inventoryCorrectStock,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: context.l10n.inventoryCloseTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SegmentedButton<CorrectionDirection>(
                key: correctionDirectionKey,
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: CorrectionDirection.increase,
                    label: Text(context.l10n.inventoryIncrease),
                  ),
                  ButtonSegment(
                    value: CorrectionDirection.decrease,
                    label: Text(context.l10n.inventoryDecrease),
                  ),
                ],
                selected: {_direction},
                onSelectionChanged: (set) {
                  setState(() {
                    _direction = set.first;
                    _onInputChanged();
                  });
                },
              ),
              const SizedBox(height: 16),
              QuantityUnitField(
                key: correctionQuantityKey,
                baseUnit: widget.product.baseUnit,
                entry: _quantityEntry,
                labelText: context.l10n.inventoryCorrectionAmountLabel,
                onChanged: (entry) {
                  setState(() {
                    _quantityEntry = entry;
                    _onInputChanged();
                  });
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: correctionReasonKey,
                controller: _reasonController,
                decoration: InputDecoration(
                  labelText: context.l10n.inventoryCorrectionReasonLabel,
                  hintText: context.l10n.inventoryCorrectionReasonHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (summary != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Text(
                    summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Text(error, style: TextStyle(color: theme.colorScheme.error)),
              ],
              if (writesBlocked) ...[
                const SizedBox(height: 12),
                const InventoryOfflineNotice(),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: FilledButton(
                  key: correctionSubmitKey,
                  onPressed: (_submitting || writesBlocked) ? null : _submit,
                  child: _submitting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.onPrimary,
                          ),
                        )
                      : Text(context.l10n.inventorySaveCorrection),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
