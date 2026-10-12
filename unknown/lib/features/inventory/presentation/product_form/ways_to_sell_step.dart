import 'package:flutter/material.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/quantity_unit_field.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

class WaysToSellStep extends StatefulWidget {
  const WaysToSellStep({
    super.key,
    required this.state,
    required this.onChanged,
    required this.onSave,
    this.errorMessage,
    this.isSaving = false,
    this.isExistingProduct = false,
    this.onAddPack,
    this.onEditPack,
    this.onRemovePack,
  });

  final ProductFormState state;
  final ValueChanged<ProductFormState> onChanged;
  final VoidCallback onSave;
  final String? errorMessage;
  final bool isSaving;
  final bool isExistingProduct;
  final VoidCallback? onAddPack;
  final ValueChanged<int>? onEditPack;
  final ValueChanged<int>? onRemovePack;

  @override
  State<WaysToSellStep> createState() => _WaysToSellStepState();
}

class _WaysToSellStepState extends State<WaysToSellStep> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sellingPriceController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _defaultPackNameController;
  late final TextEditingController _defaultPackPriceController;

  String? _costNotice;
  bool _isCustomBasis = false;

  String? _amountValidator(String? value) {
    if (value == null || !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value.trim())) {
      return 'Enter a non-negative amount';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _sellingPriceController = TextEditingController(text: widget.state.sellingPrice);
    _costPriceController = TextEditingController(text: widget.state.costPrice);
    _defaultPackNameController = TextEditingController(
      text: widget.state.defaultPack?.name ?? '',
    );
    _defaultPackPriceController = TextEditingController(
      text: widget.state.defaultPack?.price ?? widget.state.sellingPrice,
    );

    _isCustomBasis = _computeIsCustomBasis(widget.state.priceBasis);
  }

  bool _computeIsCustomBasis(QuantityEntry basis) {
    if (widget.state.baseUnit == BaseUnit.gram) {
      if (basis.unit == QuantityUnit.kilogram && basis.amount == '1') return false;
      if (basis.unit == QuantityUnit.gram &&
          (basis.amount == '100' || basis.amount == '250' || basis.amount == '500')) {
        return false;
      }
      return true;
    } else if (widget.state.baseUnit == BaseUnit.millilitre) {
      if (basis.unit == QuantityUnit.litre && basis.amount == '1') return false;
      if (basis.unit == QuantityUnit.millilitre &&
          (basis.amount == '100' || basis.amount == '250' || basis.amount == '500')) {
        return false;
      }
      return true;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant WaysToSellStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.sellingPrice != _sellingPriceController.text &&
        widget.state.sellingPrice != oldWidget.state.sellingPrice) {
      _sellingPriceController.text = widget.state.sellingPrice;
    }
    if (widget.state.costPrice != _costPriceController.text &&
        widget.state.costPrice != oldWidget.state.costPrice) {
      _costPriceController.text = widget.state.costPrice;
    }
    if (widget.state.defaultPack?.name != _defaultPackNameController.text &&
        widget.state.defaultPack?.name != oldWidget.state.defaultPack?.name) {
      _defaultPackNameController.text = widget.state.defaultPack?.name ?? '';
    }
  }

  @override
  void dispose() {
    _sellingPriceController.dispose();
    _costPriceController.dispose();
    _defaultPackNameController.dispose();
    _defaultPackPriceController.dispose();
    super.dispose();
  }

  void _onBasisOrModeChanged(ProductFormState nextState) {
    var updated = nextState;
    if (widget.state.costPrice.trim().isNotEmpty) {
      updated = updated.copyWith(
        costPrice: '',
        costBasisBaseQuantity: null,
      );
      _costPriceController.text = '';
      setState(() {
        _costNotice = 'Cost estimate cleared because its quantity basis changed.';
      });
    }
    widget.onChanged(updated);
  }

  String _formatBasisDisplay(QuantityEntry basis) {
    if (basis.amount == '1' && basis.unit == QuantityUnit.kilogram) return '1 kg';
    if (basis.amount == '1' && basis.unit == QuantityUnit.litre) return '1 litre';
    return '${basis.amount} ${basis.unit.symbol}';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final theme = Theme.of(context);

    final stockByText = switch (state.baseUnit) {
      BaseUnit.piece => 'item',
      BaseUnit.gram => 'weight',
      BaseUnit.millilitre => 'volume',
    };

    final basisDisplay = _formatBasisDisplay(state.priceBasis);

    final costBasisLabel = switch (state.saleMode) {
      DefaultSaleMode.item => '1 item',
      DefaultSaleMode.looseQuantity => basisDisplay,
      DefaultSaleMode.fixedPackOnly =>
        state.defaultPack?.name.isNotEmpty == true
            ? 'this ${state.defaultPack!.name}'
            : 'this pack',
    };

    final isVolume = state.baseUnit == BaseUnit.millilitre;
    final isLooseVolumeDisabled = isVolume && !widget.isExistingProduct;

    final summary = _buildSummary();

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Text(
              '${state.name} · stock by $stockByText',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            // Mode Selection for weight/volume
            if (state.baseUnit != BaseUnit.piece) ...[
              Text(
                'HOW DO YOU SELL IT?',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _ModeChoiceCard(
                      title: 'Loose quantity',
                      subtitle: 'Any custom amount',
                      isSelected: state.saleMode == DefaultSaleMode.looseQuantity,
                      isDisabled: isLooseVolumeDisabled,
                      disabledReason: isLooseVolumeDisabled
                          ? 'Loose volume sales are not enabled yet'
                          : null,
                      onTap: isLooseVolumeDisabled
                          ? null
                          : () {
                              if (state.saleMode != DefaultSaleMode.looseQuantity) {
                                _onBasisOrModeChanged(
                                  state.copyWith(
                                    saleMode: DefaultSaleMode.looseQuantity,
                                  ),
                                );
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ModeChoiceCard(
                      title: 'Fixed pack only',
                      subtitle: 'Sealed pack only',
                      isSelected: state.saleMode == DefaultSaleMode.fixedPackOnly,
                      isDisabled: false,
                      onTap: () {
                        if (state.saleMode != DefaultSaleMode.fixedPackOnly) {
                          final defaultPack = state.defaultPack ??
                              PackEntry(
                                id: null,
                                name: '1 ${state.baseUnit == BaseUnit.gram ? 'kg' : (state.baseUnit == BaseUnit.millilitre ? 'L' : 'item')} pack',
                                contains: state.priceBasis,
                                price: state.sellingPrice,
                                barcode: null,
                                isActive: true,
                              );
                          _onBasisOrModeChanged(
                            state.copyWith(
                              saleMode: DefaultSaleMode.fixedPackOnly,
                              defaultPack: defaultPack,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],

            // Selling price & basis configuration
            if (state.saleMode == DefaultSaleMode.item) ...[
              TextFormField(
                key: productSellingPriceKey,
                controller: _sellingPriceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Selling price per item (₹)',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Selling price is required';
                  }
                  return _amountValidator(val);
                },
                onChanged: (val) {
                  widget.onChanged(state.copyWith(sellingPrice: val));
                },
              ),
            ] else if (state.saleMode == DefaultSaleMode.looseQuantity) ...[
            Text(
              'PRICE BASIS',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (state.baseUnit == BaseUnit.gram) ...[
                  _PresetChip(
                    label: '100 g',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '100' &&
                        state.priceBasis.unit == QuantityUnit.gram,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '100',
                            unit: QuantityUnit.gram,
                          ),
                        ),
                      );
                    },
                  ),
                  _PresetChip(
                    label: '250 g',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '250' &&
                        state.priceBasis.unit == QuantityUnit.gram,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '250',
                            unit: QuantityUnit.gram,
                          ),
                        ),
                      );
                    },
                  ),
                  _PresetChip(
                    label: '500 g',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '500' &&
                        state.priceBasis.unit == QuantityUnit.gram,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '500',
                            unit: QuantityUnit.gram,
                          ),
                        ),
                      );
                    },
                  ),
                  _PresetChip(
                    label: '1 kg',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '1' &&
                        state.priceBasis.unit == QuantityUnit.kilogram,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '1',
                            unit: QuantityUnit.kilogram,
                          ),
                        ),
                      );
                    },
                  ),
                ] else if (state.baseUnit == BaseUnit.millilitre) ...[
                  _PresetChip(
                    label: '100 ml',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '100' &&
                        state.priceBasis.unit == QuantityUnit.millilitre,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '100',
                            unit: QuantityUnit.millilitre,
                          ),
                        ),
                      );
                    },
                  ),
                  _PresetChip(
                    label: '250 ml',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '250' &&
                        state.priceBasis.unit == QuantityUnit.millilitre,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '250',
                            unit: QuantityUnit.millilitre,
                          ),
                        ),
                      );
                    },
                  ),
                  _PresetChip(
                    label: '500 ml',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '500' &&
                        state.priceBasis.unit == QuantityUnit.millilitre,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '500',
                            unit: QuantityUnit.millilitre,
                          ),
                        ),
                      );
                    },
                  ),
                  _PresetChip(
                    label: '1 litre',
                    isSelected: !_isCustomBasis &&
                        state.priceBasis.amount == '1' &&
                        state.priceBasis.unit == QuantityUnit.litre,
                    onTap: () {
                      setState(() => _isCustomBasis = false);
                      _onBasisOrModeChanged(
                        state.copyWith(
                          priceBasis: const QuantityEntry(
                            amount: '1',
                            unit: QuantityUnit.litre,
                          ),
                        ),
                      );
                    },
                  ),
                ],
                _PresetChip(
                  label: 'Custom',
                  isSelected: _isCustomBasis,
                  onTap: () {
                    setState(() => _isCustomBasis = true);
                  },
                ),
              ],
            ),
            if (_isCustomBasis) ...[
              const SizedBox(height: 12),
              QuantityUnitField(
                baseUnit: state.baseUnit,
                entry: state.priceBasis,
                labelText: 'Custom price basis quantity',
                onChanged: (entry) {
                  _onBasisOrModeChanged(state.copyWith(priceBasis: entry));
                },
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              key: productSellingPriceKey,
              controller: _sellingPriceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Selling price for $basisDisplay (₹)',
                prefixText: '₹ ',
                border: const OutlineInputBorder(),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Selling price is required';
                }
                return _amountValidator(val);
              },
              onChanged: (val) {
                widget.onChanged(state.copyWith(sellingPrice: val));
              },
            ),
          ] else if (state.saleMode == DefaultSaleMode.fixedPackOnly) ...[
            TextFormField(
              key: const ValueKey('default-pack-name'),
              controller: _defaultPackNameController,
              decoration: const InputDecoration(
                labelText: 'Pack name (e.g. 500 g pouch, 1 kg bag)',
                border: OutlineInputBorder(),
              ),
              onChanged: (name) {
                final currentPack = state.defaultPack ??
                    PackEntry(
                      id: null,
                      name: name,
                      contains: state.priceBasis,
                      price: state.sellingPrice,
                      barcode: null,
                      isActive: true,
                    );
                widget.onChanged(
                  state.copyWith(
                    defaultPack: currentPack.copyWith(name: name),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            QuantityUnitField(
              key: const ValueKey('default-pack-contains'),
              baseUnit: state.baseUnit,
              entry: state.defaultPack?.contains ?? state.priceBasis,
              labelText: 'Pack contains',
              onChanged: (contains) {
                final currentPack = state.defaultPack ??
                    PackEntry(
                      id: null,
                      name: _defaultPackNameController.text,
                      contains: contains,
                      price: state.sellingPrice,
                      barcode: null,
                      isActive: true,
                    );
                _onBasisOrModeChanged(
                  state.copyWith(
                    priceBasis: contains,
                    defaultPack: currentPack.copyWith(contains: contains),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: productSellingPriceKey,
              controller: _sellingPriceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Selling price per pack (₹)',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Selling price is required';
                }
                return _amountValidator(val);
              },
              onChanged: (val) {
                final currentPack = state.defaultPack ??
                    PackEntry(
                      id: null,
                      name: _defaultPackNameController.text,
                      contains: state.priceBasis,
                      price: val,
                      barcode: null,
                      isActive: true,
                    );
                widget.onChanged(
                  state.copyWith(
                    sellingPrice: val,
                    defaultPack: currentPack.copyWith(price: val),
                  ),
                );
              },
            ),
          ],

          const SizedBox(height: 20),

          // Estimated Purchase Cost
          TextFormField(
            key: productCostPriceKey,
            controller: _costPriceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Estimated purchase cost for $costBasisLabel (optional) (₹)',
              prefixText: '₹ ',
              border: const OutlineInputBorder(),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) return null;
              return _amountValidator(val);
            },
            onChanged: (val) {
              setState(() => _costNotice = null);
              final trimmed = val.trim();
              if (trimmed.isEmpty) {
                widget.onChanged(
                  state.copyWith(
                    costPrice: '',
                    costBasisBaseQuantity: null,
                  ),
                );
              } else {
                final basisQty = quantityEntryToBaseQuantity(
                  state.priceBasis,
                  expectedBaseUnit: state.baseUnit,
                );
                widget.onChanged(
                  state.copyWith(
                    costPrice: val,
                    costBasisBaseQuantity: basisQty,
                  ),
                );
              }
            },
          ),
          if (_costNotice != null) ...[
            const SizedBox(height: 6),
            Text(
              _costNotice!,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.error,
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Low-stock alert
          QuantityUnitField(
            key: const ValueKey('product-low-stock'),
            baseUnit: state.baseUnit,
            entry: state.lowStockAlert ??
                QuantityEntry(
                  amount: '',
                  unit: compatibleUnitsForBase(state.baseUnit).last,
                ),
            labelText: 'Low-stock alert threshold (optional)',
            onChanged: (entry) {
              final trimmed = entry.amount.trim();
              widget.onChanged(
                state.copyWith(
                  lowStockAlert: trimmed.isEmpty ? null : entry,
                ),
              );
            },
          ),

          const SizedBox(height: 20),

          // Pack sizes & other options
          if (state.saleMode != DefaultSaleMode.fixedPackOnly) ...[
            Text(
              'PACK SIZES & OTHER OPTIONS',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            for (var index = 0; index < state.activePacks.length; index++) ...[
              _PackRow(
                index: index,
                pack: state.activePacks[index],
                onEdit: () => widget.onEditPack?.call(index),
                onRemove: () => widget.onRemovePack?.call(index),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              key: state.activePacks.isEmpty
                  ? const ValueKey('add-selling-option')
                  : const ValueKey('add-another-selling-option'),
              onPressed: widget.onAddPack,
              icon: const Icon(Icons.add),
              label: Text(
                state.activePacks.isEmpty
                    ? 'Add pack size or another option'
                    : 'Add another pack size or selling option',
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Summary banner
          if (summary != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
              child: Text(
                summary,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 24),
          ] else ...[
            const SizedBox(height: 12),
          ],

          // Error display if any
          if (widget.errorMessage case final error?) ...[
            Text(
              error,
              style: TextStyle(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Save Action
          SizedBox(
            height: 52,
            child: FilledButton(
              key: saveProductKey,
              onPressed: widget.isSaving
                  ? null
                  : () {
                      if (_formKey.currentState?.validate() != true) return;
                      widget.onSave();
                    },
              child: widget.isSaving
                  ? Semantics(
                      label: 'Saving product',
                      child: const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      ),
                    )
                  : const Text(
                      'Save Product',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    ),
  );
  }

  String? _buildSummary() {
    final state = widget.state;
    final price = state.sellingPrice.trim();
    if (price.isEmpty) return null;

    final unitPlural = switch (state.baseUnit) {
      BaseUnit.piece => 'items',
      BaseUnit.gram => 'grams',
      BaseUnit.millilitre => 'millilitres',
    };

    switch (state.saleMode) {
      case DefaultSaleMode.item:
        return 'Customers buy 1 item · ₹$price per item · stock stored in items';
      case DefaultSaleMode.looseQuantity:
        final basisDisplay = _formatBasisDisplay(state.priceBasis);
        final unitLabel = state.priceBasis.unit == QuantityUnit.litre
            ? 'litre'
            : state.priceBasis.unit.symbol;
        return 'Customers enter quantity in $unitLabel · ₹$price per $basisDisplay · stock stored in $unitPlural';
      case DefaultSaleMode.fixedPackOnly:
        final packName = state.defaultPack?.name.trim() ?? '';
        if (packName.isEmpty) return null;
        return 'Customers buy $packName · ₹$price per $packName · stock stored in $unitPlural';
    }
  }
}

class _ModeChoiceCard extends StatelessWidget {
  const _ModeChoiceCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.isDisabled,
    this.disabledReason,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final bool isDisabled;
  final String? disabledReason;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = isSelected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;
    final bgColor = isSelected
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.3)
        : (isDisabled ? theme.colorScheme.surfaceContainerLow : theme.colorScheme.surface);

    return InkWell(
      onTap: isDisabled ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 80),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: isSelected ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDisabled
                          ? theme.disabledColor
                          : (isSelected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface),
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_circle,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              disabledReason ?? subtitle,
              style: TextStyle(
                fontSize: 12,
                color: isDisabled
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => onTap(),
        selectedColor: theme.colorScheme.primaryContainer,
        checkmarkColor: theme.colorScheme.primary,
      ),
    );
  }
}

class _PackRow extends StatelessWidget {
  const _PackRow({
    required this.index,
    required this.pack,
    required this.onEdit,
    required this.onRemove,
  });

  final int index;
  final PackEntry pack;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('edit-option-$index'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onEdit,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pack.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Contains ${pack.contains.amount} ${pack.contains.unit.symbol}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Text(
            '₹${pack.price}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          IconButton(
            key: ValueKey('remove-option-$index'),
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
