import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/receipt_preview.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';
import 'package:unknown/features/inventory/presentation/stock_correction_sheet.dart';
import 'package:uuid/uuid.dart';

const receiveStockSubmitKey = ValueKey('receive-stock-submit');
const receiveStockCorrectInsteadKey = ValueKey('receive-stock-correct-instead');
const receiveStockCustomCardKey = ValueKey('receive-stock-custom-card');
const receiveStockQuantityKey = ValueKey('receive-stock-quantity');
const receiveStockUnitKey = ValueKey('receive-stock-unit');
const receiveStockPackIncKey = ValueKey('receive-pack-increment');
const receiveStockPackDecKey = ValueKey('receive-pack-decrement');
const receiveStockTotalCostKey = ValueKey('receive-stock-total-cost');
const receiveStockSellingPriceKey = ValueKey('receive-stock-selling-price');

class ReceiveStockPage extends ConsumerStatefulWidget {
  const ReceiveStockPage({
    super.key,
    required this.product,
    this.preselectedSellingOptionId,
  });

  final Product product;
  final String? preselectedSellingOptionId;

  @override
  ConsumerState<ReceiveStockPage> createState() => _ReceiveStockPageState();
}

class _ReceiveStockPageState extends ConsumerState<ReceiveStockPage> {
  late List<SellingOption> _availablePacks;
  late Product _product;
  bool _isCustom = false;
  SellingOption? _selectedPack;
  int _packCount = 1;

  final _customQuantityController = TextEditingController();
  late ReceiptInputUnit _customUnit;
  final _totalCostController = TextEditingController();
  final _sellingPriceController = TextEditingController();

  String? _error;
  String? _costError;
  String? _sellingPriceError;
  bool _isSubmitting = false;
  String? _idempotencyKey;
  String? _lastSubmissionSignature;

  @override
  void initState() {
    super.initState();
    _product = widget.product;
    _availablePacks =
        _product.sellingOptions
            .where((opt) => opt.isActive && opt.kind == SellingOptionKind.fixed)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    _customUnit = switch (_product.baseUnit) {
      BaseUnit.piece => ReceiptInputUnit.piece,
      BaseUnit.gram => ReceiptInputUnit.kilogram,
      BaseUnit.millilitre => ReceiptInputUnit.litre,
    };

    if (_availablePacks.isEmpty) {
      _isCustom = true;
    } else {
      if (widget.preselectedSellingOptionId != null &&
          _availablePacks.any(
            (p) => p.id == widget.preselectedSellingOptionId,
          )) {
        _selectedPack = _availablePacks.firstWhere(
          (p) => p.id == widget.preselectedSellingOptionId,
        );
      } else {
        _selectedPack = _availablePacks.first;
      }
    }

    final primaryOption = _primarySellingOption;
    if (primaryOption != null && primaryOption.pricePaise > 0) {
      _sellingPriceController.text = _formatPaise(primaryOption.pricePaise);
    }
  }

  @override
  void dispose() {
    _customQuantityController.dispose();
    _totalCostController.dispose();
    _sellingPriceController.dispose();
    super.dispose();
  }

  String? _validateCostInput(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('.')) {
      final parts = trimmed.split('.');
      if (parts.length > 2 || parts[1].length > 2) {
        return context.l10n.inventoryCostDecimals;
      }
    }
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
      return context.l10n.inventoryCostInvalid;
    }
    final wholePart = trimmed.split('.').first;
    if (wholePart.length > 9) {
      return context.l10n.inventoryAmountTooLarge;
    }
    return null;
  }

  SellingOption? get _primarySellingOption {
    final options =
        _product.sellingOptions.where((option) => option.isActive).toList()
          ..sort((a, b) {
            final bySortOrder = a.sortOrder.compareTo(b.sortOrder);
            return bySortOrder != 0 ? bySortOrder : a.id.compareTo(b.id);
          });
    return options.isEmpty ? null : options.first;
  }

  String get _primarySellingPriceDescriptor {
    final option = _primarySellingOption;
    if (option == null) return _product.name;
    final basis = _formatStock(option.pricedBaseQuantity, _product.baseUnit);
    return '${option.label} ($basis)';
  }

  String _formatPaise(int paise) {
    final rupees = paise ~/ 100;
    final remainder = paise % 100;
    return remainder == 0
        ? '$rupees'
        : '$rupees.${remainder.toString().padLeft(2, '0')}';
  }

  int? _parseCostPaise(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
    if (match == null) return null;
    final wholeStr = match.group(1)!;
    if (wholeStr.length > 9) return null;
    final whole = int.parse(wholeStr);
    final fractional = (match.group(2) ?? '').padRight(2, '0');
    return whole * 100 + (fractional.isEmpty ? 0 : int.parse(fractional));
  }

  String _formatStock(int baseQty, BaseUnit baseUnit) =>
      formatReceiptQuantity(baseQty, baseUnit, l10n: context.l10n);

  ReceiptPreview? _computePreview() {
    final costValidation = _validateCostInput(_totalCostController.text);
    if (costValidation != null) return null;
    final costPaise = _parseCostPaise(_totalCostController.text);
    if (!_isCustom && _selectedPack != null) {
      try {
        return previewPackReceipt(
          product: _product,
          option: _selectedPack!,
          packCount: _packCount,
          totalCostPaise: costPaise,
          l10n: context.l10n,
        );
      } catch (_) {
        return null;
      }
    } else if (_isCustom) {
      final qty = _customQuantityController.text.trim();
      if (qty.isEmpty) return null;
      try {
        return previewCustomReceipt(
          product: _product,
          inputQuantity: qty,
          inputUnit: _customUnit,
          totalCostPaise: costPaise,
          l10n: context.l10n,
        );
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> _submit() async {
    final costValidation = _validateCostInput(_totalCostController.text);
    final sellingPriceValidation = _validateCostInput(
      _sellingPriceController.text,
    );
    final costError = _totalCostController.text.trim().isEmpty
        ? context.l10n.inventoryTotalCostRequired
        : costValidation;
    final sellingPriceError = _sellingPriceController.text.trim().isEmpty
        ? context.l10n.inventoryPriceRequired
        : sellingPriceValidation;
    if (costError != null || sellingPriceError != null) {
      setState(() {
        _isSubmitting = false;
        _costError = costError;
        _sellingPriceError = sellingPriceError;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
      _costError = null;
      _sellingPriceError = null;
    });

    final costPaise = _parseCostPaise(_totalCostController.text);
    final sellingPricePaise = _parseCostPaise(_sellingPriceController.text)!;
    final StockReceipt receipt;
    String currentSig;

    if (!_isCustom && _selectedPack != null) {
      receipt = PackStockReceipt(
        sellingOptionId: _selectedPack!.id,
        packCount: _packCount,
        totalCostPaise: costPaise!,
        sellingPricePaise: sellingPricePaise,
      );
      currentSig =
          'pack:${_selectedPack!.id}:$_packCount:${_totalCostController.text.trim()}:${_sellingPriceController.text.trim()}';
    } else {
      final qty = _customQuantityController.text.trim();
      if (qty.isEmpty) {
        setState(() {
          _isSubmitting = false;
          _error = context.l10n.inventoryEnterQuantity;
        });
        return;
      }
      receipt = CustomStockReceipt(
        inputQuantity: qty,
        inputUnit: _customUnit,
        totalCostPaise: costPaise!,
        sellingPricePaise: sellingPricePaise,
      );
      currentSig =
          'custom:$qty:${_customUnit.name}:${_totalCostController.text.trim()}:${_sellingPriceController.text.trim()}';
    }

    if (_lastSubmissionSignature != currentSig) {
      _idempotencyKey = const Uuid().v4();
      _lastSubmissionSignature = currentSig;
    }
    final key = _idempotencyKey!;

    try {
      final updated = await ref
          .read(inventoryControllerProvider)
          .receiveStock(
            productId: _product.id,
            receipt: receipt,
            idempotencyKey: key,
          );
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      if (mounted) {
        final preview = _computePreview();
        final total = _formatStock(updated.stockBaseQuantity, updated.baseUnit);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              preview == null
                  ? context.l10n.inventoryStockReceivedUpdated(total)
                  : context.l10n.inventoryStockReceived(
                      preview.quantityText,
                      total,
                    ),
            ),
          ),
        );
        Navigator.of(context).pop(updated);
      }
    } on ValidationException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } on InvalidStockReceiptException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      await _refreshProductOnPackError(e);
    } on SellingOptionInactiveException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      await _refreshProductOnPackError(e);
    } on NetworkUnavailableException catch (e) {
      // Retain idempotency key for uncertain network retry
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } on ServerUnavailableException catch (e) {
      // Retain idempotency key for uncertain server retry
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } on AppException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      if (mounted) setState(() => _error = userMessageFor(context.l10n, e));
    } catch (e) {
      if (mounted) {
        setState(() => _error = context.l10n.inventoryReceiveFailed('$e'));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _refreshProductOnPackError(AppException error) async {
    final message = userMessageFor(context.l10n, error);
    try {
      final latest = await ref
          .read(productRepositoryProvider)
          .getById(_product.id);
      if (!mounted) return;
      if (latest != null) {
        setState(() {
          _product = latest;
          _availablePacks =
              latest.sellingOptions
                  .where(
                    (opt) =>
                        opt.isActive && opt.kind == SellingOptionKind.fixed,
                  )
                  .toList()
                ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          if (_availablePacks.isEmpty) {
            _isCustom = true;
            _selectedPack = null;
          } else if (_selectedPack == null ||
              !_availablePacks.any((p) => p.id == _selectedPack!.id)) {
            _selectedPack = _availablePacks.first;
          }
          _error = message;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _error = message);
  }

  List<ReceiptInputUnit> _compatibleUnits(BaseUnit baseUnit) {
    return switch (baseUnit) {
      BaseUnit.piece => const [ReceiptInputUnit.piece],
      BaseUnit.gram => const [ReceiptInputUnit.kilogram, ReceiptInputUnit.gram],
      BaseUnit.millilitre => const [
        ReceiptInputUnit.litre,
        ReceiptInputUnit.millilitre,
      ],
    };
  }

  String _unitLabel(ReceiptInputUnit unit) {
    return switch (unit) {
      ReceiptInputUnit.piece => context.l10n.inventoryUnitItems,
      ReceiptInputUnit.kilogram => 'kg',
      ReceiptInputUnit.gram => 'g',
      ReceiptInputUnit.litre => context.l10n.inventoryUnitLitre,
      ReceiptInputUnit.millilitre => 'ml',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _computePreview();
    final primarySellingOption = _primarySellingOption;
    final sellingPricePaise = _parseCostPaise(_sellingPriceController.text);
    final writesBlocked = watchInventoryWritesBlocked(ref);
    final submitButtonText = preview != null
        ? context.l10n.inventoryReceiveQuantity(preview.quantityText)
        : context.l10n.inventoryReceiveStock;

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.inventoryReceiveStock)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Product header
            Text(
              widget.product.name,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.inventoryCurrentStock(
                _formatStock(
                  widget.product.stockBaseQuantity,
                  widget.product.baseUnit,
                ),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            if (writesBlocked) ...[
              const InventoryOfflineNotice(),
              const SizedBox(height: 16),
            ],

            // Error display
            if (_error case final error?) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // "Received as" section
            SectionLabel(context.l10n.inventoryReceivedAs),
            const SizedBox(height: 8),

            // Fixed packs cards
            if (_availablePacks.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final pack in _availablePacks)
                    ChoiceChip(
                      key: ValueKey('receive-pack-${pack.id}'),
                      label: Text(pack.label),
                      selected: !_isCustom && _selectedPack?.id == pack.id,
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _isCustom = false;
                            _selectedPack = pack;
                          });
                        }
                      },
                    ),
                  ChoiceChip(
                    key: receiveStockCustomCardKey,
                    label: Text(context.l10n.inventoryCustomAmount),
                    selected: _isCustom,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _isCustom = true);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // Mode inputs
            if (!_isCustom && _selectedPack != null) ...[
              // Stepper for pack count
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      context.l10n.inventoryNumberOfPacks,
                      style: theme.textTheme.titleMedium,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          key: receiveStockPackDecKey,
                          icon: const Icon(Icons.remove),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: _packCount > 1
                              ? () => setState(() => _packCount--)
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            '$_packCount',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton.filledTonal(
                          key: receiveStockPackIncKey,
                          icon: const Icon(Icons.add),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => setState(() => _packCount++),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Custom amount input
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 160),
                    child: TextFormField(
                      key: receiveStockQuantityKey,
                      controller: _customQuantityController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: context.l10n.inventoryQuantityLabel,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 120),
                    child: DropdownButtonFormField<ReceiptInputUnit>(
                      key: receiveStockUnitKey,
                      initialValue: _customUnit,
                      decoration: InputDecoration(
                        labelText: context.l10n.inventoryUnitLabel,
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final u in _compatibleUnits(
                          widget.product.baseUnit,
                        ))
                          DropdownMenuItem(
                            value: u,
                            child: Text(_unitLabel(u)),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _customUnit = val);
                      },
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 16),

            // Total purchase cost
            TextFormField(
              key: receiveStockTotalCostKey,
              controller: _totalCostController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: context.l10n.inventoryTotalCostLabel,
                prefixText: '₹ ',
                border: const OutlineInputBorder(),
                errorText: _costError,
              ),
              onChanged: (_) {
                if (_costError != null) {
                  setState(
                    () => _costError = _validateCostInput(
                      _totalCostController.text,
                    ),
                  );
                } else {
                  setState(() {});
                }
              },
            ),

            const SizedBox(height: 16),

            TextFormField(
              key: receiveStockSellingPriceKey,
              controller: _sellingPriceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: context.l10n.inventoryReceiptSellingPriceLabel(
                  _primarySellingPriceDescriptor,
                ),
                prefixText: '₹ ',
                border: const OutlineInputBorder(),
                errorText: _sellingPriceError,
              ),
              onChanged: (_) {
                if (_sellingPriceError != null) {
                  setState(
                    () => _sellingPriceError = _validateCostInput(
                      _sellingPriceController.text,
                    ),
                  );
                } else {
                  setState(() {});
                }
              },
            ),

            const SizedBox(height: 24),

            // Confirmation preview panel
            if (preview != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionLabel(context.l10n.inventoryReceiptSummary),
                    const SizedBox(height: 8),
                    Text(
                      context.l10n.inventoryAddsToStock(preview.quantityText),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (preview.totalCostText case final cost?) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.inventoryTotalCost(cost),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (preview.costEstimateText case final estimate?) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.inventoryUnitCost(estimate),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ],
                    if (primarySellingOption != null &&
                        sellingPricePaise != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.inventoryReceiptSellingPriceHistory(
                          Money.fromPaise(sellingPricePaise).format(),
                          _formatStock(
                            primarySellingOption.pricedBaseQuantity,
                            _product.baseUnit,
                          ),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Submit action
            FilledButton(
              key: receiveStockSubmitKey,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: (_isSubmitting || writesBlocked) ? null : _submit,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(submitButtonText),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              key: receiveStockCorrectInsteadKey,
              onPressed: (_isSubmitting || writesBlocked)
                  ? null
                  : () async {
                      final navigator = Navigator.of(context);
                      final updated = await showStockCorrectionSheet(
                        context: context,
                        product: widget.product,
                      );
                      if (updated != null && mounted) {
                        navigator.pop(updated);
                      }
                    },
              icon: const Icon(Icons.tune),
              label: Text(context.l10n.inventoryCorrectInstead),
            ),
          ],
        ),
      ),
    );
  }
}
