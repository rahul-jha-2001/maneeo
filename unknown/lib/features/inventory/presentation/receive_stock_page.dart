import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/receipt_preview.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:unknown/features/inventory/presentation/stock_correction_sheet.dart';
import 'package:uuid/uuid.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';

const receiveStockSubmitKey = ValueKey('receive-stock-submit');
const receiveStockCorrectInsteadKey = ValueKey('receive-stock-correct-instead');
const receiveStockCustomCardKey = ValueKey('receive-stock-custom-card');
const receiveStockQuantityKey = ValueKey('receive-stock-quantity');
const receiveStockUnitKey = ValueKey('receive-stock-unit');
const receiveStockPackIncKey = ValueKey('receive-pack-increment');
const receiveStockPackDecKey = ValueKey('receive-pack-decrement');
const receiveStockTotalCostKey = ValueKey('receive-stock-total-cost');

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

  String? _error;
  String? _costError;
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
  }

  @override
  void dispose() {
    _customQuantityController.dispose();
    _totalCostController.dispose();
    super.dispose();
  }

  String? _validateCostInput(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('.')) {
      final parts = trimmed.split('.');
      if (parts.length > 2 || parts[1].length > 2) {
        return 'Cost cannot have more than 2 decimal places';
      }
    }
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
      return 'Enter a valid non-negative amount';
    }
    final wholePart = trimmed.split('.').first;
    if (wholePart.length > 9) {
      return 'Amount is too large';
    }
    return null;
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

  String _formatStock(int baseQty, BaseUnit baseUnit) {
    switch (baseUnit) {
      case BaseUnit.piece:
        return baseQty == 1 ? '1 item' : '$baseQty items';
      case BaseUnit.gram:
        if (baseQty >= 1000 && baseQty % 1000 == 0) {
          return '${baseQty ~/ 1000} kg';
        } else if (baseQty >= 1000) {
          return '${formatQuantity(baseQuantity: baseQty, baseUnitsPerInputUnit: 1000)} kg';
        }
        return '$baseQty g';
      case BaseUnit.millilitre:
        if (baseQty >= 1000 && baseQty % 1000 == 0) {
          return '${baseQty ~/ 1000} litre';
        } else if (baseQty >= 1000) {
          return '${formatQuantity(baseQuantity: baseQty, baseUnitsPerInputUnit: 1000)} litre';
        }
        return '$baseQty ml';
    }
  }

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
        );
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> _submit() async {
    final costValidation = _validateCostInput(_totalCostController.text);
    if (costValidation != null) {
      setState(() {
        _isSubmitting = false;
        _costError = costValidation;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
      _costError = null;
    });

    final costPaise = _parseCostPaise(_totalCostController.text);
    final StockReceipt receipt;
    String currentSig;

    if (!_isCustom && _selectedPack != null) {
      receipt = PackStockReceipt(
        sellingOptionId: _selectedPack!.id,
        packCount: _packCount,
        totalCostPaise: costPaise,
      );
      currentSig =
          'pack:${_selectedPack!.id}:$_packCount:${_totalCostController.text.trim()}';
    } else {
      final qty = _customQuantityController.text.trim();
      if (qty.isEmpty) {
        setState(() {
          _isSubmitting = false;
          _error = 'Please enter a quantity';
        });
        return;
      }
      receipt = CustomStockReceipt(
        inputQuantity: qty,
        inputUnit: _customUnit,
        totalCostPaise: costPaise,
      );
      currentSig =
          'custom:$qty:${_customUnit.name}:${_totalCostController.text.trim()}';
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Stock received: ${preview?.quantityText ?? "updated"} (Total: ${_formatStock(updated.stockBaseQuantity, updated.baseUnit)})',
            ),
          ),
        );
        Navigator.of(context).pop(updated);
      }
    } on ValidationException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      if (mounted) setState(() => _error = e.message);
    } on InvalidStockReceiptException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      await _refreshProductOnPackError(e.message);
    } on SellingOptionInactiveException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      await _refreshProductOnPackError(e.message);
    } on NetworkUnavailableException catch (e) {
      // Retain idempotency key for uncertain network retry
      if (mounted) setState(() => _error = e.message);
    } on ServerUnavailableException catch (e) {
      // Retain idempotency key for uncertain server retry
      if (mounted) setState(() => _error = e.message);
    } on AppException catch (e) {
      _idempotencyKey = null;
      _lastSubmissionSignature = null;
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not receive stock: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _refreshProductOnPackError(String message) async {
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
      ReceiptInputUnit.piece => 'items',
      ReceiptInputUnit.kilogram => 'kg',
      ReceiptInputUnit.gram => 'g',
      ReceiptInputUnit.litre => 'litre',
      ReceiptInputUnit.millilitre => 'ml',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _computePreview();
    final writesBlocked = watchInventoryWritesBlocked(ref);
    final submitButtonText = preview != null
        ? 'Receive ${preview.quantityText}'
        : 'Receive stock';

    return Scaffold(
      appBar: AppBar(title: const Text('Receive stock')),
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
              'Current stock: ${_formatStock(widget.product.stockBaseQuantity, widget.product.baseUnit)}',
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
            const SectionLabel('Received as'),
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
                    label: const Text('Custom amount'),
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
                    Text('Number of packs', style: theme.textTheme.titleMedium),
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
                      decoration: const InputDecoration(
                        labelText: 'Quantity',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 120),
                    child: DropdownButtonFormField<ReceiptInputUnit>(
                      key: receiveStockUnitKey,
                      initialValue: _customUnit,
                      decoration: const InputDecoration(
                        labelText: 'Unit',
                        border: OutlineInputBorder(),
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
                labelText: 'Total purchase cost (optional) (₹)',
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
                    const SectionLabel('Receipt summary'),
                    const SizedBox(height: 8),
                    Text(
                      'Adds ${preview.quantityText} to stock',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (preview.totalCostText case final cost?) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Total cost: $cost',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (preview.costEstimateText case final estimate?) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Unit cost: $estimate',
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
              label: const Text('Correct stock instead'),
            ),
          ],
        ),
      ),
    );
  }
}
