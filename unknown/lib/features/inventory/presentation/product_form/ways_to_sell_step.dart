import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/fixed_pack_sheet.dart'
    show packSheetChangeBarcodeKey;
import 'package:unknown/features/inventory/presentation/product_form/other_ways_section.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/quantity_unit_field.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';

class WaysToSellStep extends StatefulWidget {
  const WaysToSellStep({
    super.key,
    required this.state,
    required this.onChanged,
    required this.onSave,
    this.errorMessage,
    this.isSaving = false,
    this.writesBlocked = false,
    this.existingProduct,
    this.isExistingProduct = false,
    this.hasExistingMeasuredOption,
    this.onAddPack,
    this.onEditPack,
    this.onRemovePack,
    this.onRestorePack,
    this.onSwitchOffDefault,
    this.onChangePackBarcode,
  });

  final ProductFormState state;
  final ValueChanged<ProductFormState> onChanged;
  final VoidCallback onSave;
  final String? errorMessage;
  final bool isSaving;

  /// True while offline: saving would need the server, so it stays read-only.
  final bool writesBlocked;
  final Product? existingProduct;
  final bool isExistingProduct;
  final bool? hasExistingMeasuredOption;

  bool get effectiveHasExistingMeasuredOption =>
      hasExistingMeasuredOption ??
      (existingProduct?.activeSellingOptions.any(
            (opt) => opt.kind == SellingOptionKind.measured,
          ) ??
          false);

  final VoidCallback? onAddPack;
  final ValueChanged<int>? onEditPack;
  final ValueChanged<int>? onRemovePack;
  final ValueChanged<int>? onRestorePack;
  final VoidCallback? onSwitchOffDefault;

  /// Replaces or removes the saved barcode of a pack that already exists.
  /// Returns the new code ('' when removed) or null when nothing changed.
  final Future<String?> Function(PackEntry pack)? onChangePackBarcode;

  @override
  State<WaysToSellStep> createState() => _WaysToSellStepState();
}

class _WaysToSellStepState extends State<WaysToSellStep> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sellingPriceController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _defaultPackNameController;
  late final TextEditingController _defaultPackPriceController;
  late final TextEditingController _defaultPackBarcodeController;

  /// A saved default pack's barcode is changed only through the deliberate
  /// Change action, never by typing over it.
  bool get _defaultPackBarcodeLocked {
    final pack = widget.state.defaultPack;
    return widget.onChangePackBarcode != null &&
        widget.existingProduct != null &&
        pack?.id != null &&
        (pack?.barcode?.trim().isNotEmpty ?? false);
  }

  Future<void> _changeDefaultPackBarcode() async {
    final pack = widget.state.defaultPack;
    if (pack == null) return;
    final newCode = await widget.onChangePackBarcode!(pack);
    if (newCode == null || !mounted) return;
    _defaultPackBarcodeController.text = newCode;
    widget.onChanged(
      widget.state.copyWith(
        defaultPack: pack.copyWith(barcode: newCode.isEmpty ? null : newCode),
      ),
    );
  }

  String? _costNotice;
  String? _defaultPackContainsError;
  bool _isCustomBasis = false;

  String? _amountValidator(String? value) {
    if (value == null ||
        !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value.trim())) {
      return context.l10n.inventoryAmountInvalid;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _sellingPriceController = TextEditingController(
      text: widget.state.sellingPrice,
    );
    _costPriceController = TextEditingController(text: widget.state.costPrice);
    _defaultPackNameController = TextEditingController(
      text: widget.state.defaultPack?.name ?? '',
    );
    _defaultPackPriceController = TextEditingController(
      text: widget.state.defaultPack?.price ?? widget.state.sellingPrice,
    );
    _defaultPackBarcodeController = TextEditingController(
      text: widget.state.defaultPack?.barcode ?? '',
    );

    _isCustomBasis = _computeIsCustomBasis(widget.state.priceBasis);

    final isVolume = widget.state.baseUnit == BaseUnit.millilitre;
    final isLooseVolumeDisabled =
        isVolume && !widget.effectiveHasExistingMeasuredOption;
    if (isLooseVolumeDisabled &&
        widget.state.saleMode == DefaultSaleMode.looseQuantity) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _onBasisOrModeChanged(
          widget.state.copyWith(
            saleMode: DefaultSaleMode.fixedPackOnly,
            defaultPack:
                widget.state.defaultPack ??
                const PackEntry(
                  id: null,
                  name: '1 litre pack',
                  contains: QuantityEntry(
                    amount: '1',
                    unit: QuantityUnit.litre,
                  ),
                  price: '',
                  barcode: null,
                  isActive: true,
                ),
          ),
        );
      });
    }
  }

  bool _computeIsCustomBasis(QuantityEntry basis) {
    if (widget.state.baseUnit == BaseUnit.gram) {
      if (basis.unit == QuantityUnit.kilogram && basis.amount == '1') {
        return false;
      }
      if (basis.unit == QuantityUnit.gram &&
          (basis.amount == '100' ||
              basis.amount == '250' ||
              basis.amount == '500')) {
        return false;
      }
      return true;
    } else if (widget.state.baseUnit == BaseUnit.millilitre) {
      if (basis.unit == QuantityUnit.litre && basis.amount == '1') {
        return false;
      }
      if (basis.unit == QuantityUnit.millilitre &&
          (basis.amount == '100' ||
              basis.amount == '250' ||
              basis.amount == '500')) {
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
    if (widget.state.defaultPack?.barcode !=
            _defaultPackBarcodeController.text &&
        widget.state.defaultPack?.barcode !=
            oldWidget.state.defaultPack?.barcode) {
      _defaultPackBarcodeController.text =
          widget.state.defaultPack?.barcode ?? '';
    }
  }

  @override
  void dispose() {
    _sellingPriceController.dispose();
    _costPriceController.dispose();
    _defaultPackNameController.dispose();
    _defaultPackPriceController.dispose();
    _defaultPackBarcodeController.dispose();
    super.dispose();
  }

  void _onBasisOrModeChanged(ProductFormState nextState) {
    var updated = nextState;
    if (widget.state.costPrice.trim().isNotEmpty) {
      updated = updated.copyWith(costPrice: '', costBasisBaseQuantity: null);
      _costPriceController.text = '';
      setState(() {
        _costNotice = context.l10n.inventoryCostCleared;
      });
    }
    widget.onChanged(updated);
  }

  String _formatBasisDisplay(QuantityEntry basis) {
    if (basis.amount == '1' && basis.unit == QuantityUnit.kilogram) {
      return '1 kg';
    }
    if (basis.amount == '1' && basis.unit == QuantityUnit.litre) {
      return '1 ${context.l10n.inventoryUnitLitre}';
    }
    return '${basis.amount} ${basis.unit.localizedSymbol(context.l10n)}';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final theme = Theme.of(context);
    final l10n = context.l10n;

    final stockByText = switch (state.baseUnit) {
      BaseUnit.piece => l10n.inventoryMethodItem,
      BaseUnit.gram => l10n.inventoryMethodWeight,
      BaseUnit.millilitre => l10n.inventoryMethodVolume,
    };

    final basisDisplay = _formatBasisDisplay(state.priceBasis);

    final costHelper = switch (state.saleMode) {
      DefaultSaleMode.item => l10n.inventoryCostHelperItem,
      DefaultSaleMode.looseQuantity => l10n.inventoryCostHelperBasis(
        basisDisplay,
      ),
      DefaultSaleMode.fixedPackOnly =>
        state.defaultPack?.name.isNotEmpty == true
            ? l10n.inventoryCostHelperPackNamed(state.defaultPack!.name)
            : l10n.inventoryCostHelperPack,
    };

    final isVolume = state.baseUnit == BaseUnit.millilitre;
    final isLooseVolumeDisabled =
        isVolume && !widget.effectiveHasExistingMeasuredOption;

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
              l10n.inventoryStockByHeader(state.name, stockByText),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            // Mode Selection for weight/volume
            if (state.baseUnit != BaseUnit.piece) ...[
              SectionLabel(l10n.inventoryHowSell),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _ModeChoiceCard(
                      title: l10n.inventoryModeLoose,
                      subtitle: l10n.inventoryModeLooseDesc,
                      isSelected:
                          state.saleMode == DefaultSaleMode.looseQuantity,
                      isDisabled: isLooseVolumeDisabled,
                      disabledReason: isLooseVolumeDisabled
                          ? l10n.inventoryModeLooseVolumeOff
                          : null,
                      onTap: isLooseVolumeDisabled
                          ? null
                          : () {
                              if (state.saleMode !=
                                  DefaultSaleMode.looseQuantity) {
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
                      title: l10n.inventoryModeFixed,
                      subtitle: l10n.inventoryModeFixedDesc,
                      isSelected:
                          state.saleMode == DefaultSaleMode.fixedPackOnly,
                      isDisabled: false,
                      onTap: () {
                        if (state.saleMode != DefaultSaleMode.fixedPackOnly) {
                          final defaultPack =
                              state.defaultPack ??
                              PackEntry(
                                id: null,
                                name:
                                    '1 ${state.baseUnit == BaseUnit.gram ? 'kg' : (state.baseUnit == BaseUnit.millilitre ? 'L' : 'item')} pack',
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
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l10n.inventoryPriceLabelItem,
                  prefixText: '₹ ',
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return widget.existingProduct == null
                        ? null
                        : l10n.inventoryPriceRequired;
                  }
                  return _amountValidator(val);
                },
                onChanged: (val) {
                  widget.onChanged(state.copyWith(sellingPrice: val));
                },
              ),
            ] else if (state.saleMode == DefaultSaleMode.looseQuantity) ...[
              SectionLabel(l10n.inventoryPriceBasisHeading),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (state.baseUnit == BaseUnit.gram) ...[
                    _PresetChip(
                      label: '100 g',
                      isSelected:
                          !_isCustomBasis &&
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
                      isSelected:
                          !_isCustomBasis &&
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
                      isSelected:
                          !_isCustomBasis &&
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
                      isSelected:
                          !_isCustomBasis &&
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
                      isSelected:
                          !_isCustomBasis &&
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
                      isSelected:
                          !_isCustomBasis &&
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
                      isSelected:
                          !_isCustomBasis &&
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
                      label: '1 ${l10n.inventoryUnitLitre}',
                      isSelected:
                          !_isCustomBasis &&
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
                    label: l10n.inventoryCustom,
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
                  labelText: l10n.inventoryCustomBasisLabel,
                  onChanged: (entry) {
                    _onBasisOrModeChanged(state.copyWith(priceBasis: entry));
                  },
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                key: productSellingPriceKey,
                controller: _sellingPriceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l10n.inventoryPriceLabelBasis(basisDisplay),
                  prefixText: '₹ ',
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return widget.existingProduct == null
                        ? null
                        : l10n.inventoryPriceRequired;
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
                decoration: InputDecoration(
                  labelText: l10n.inventoryPackNameLabel,
                  hintText: l10n.inventoryPackNameHint,
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (state.saleMode == DefaultSaleMode.fixedPackOnly) {
                    if (val == null || val.trim().isEmpty) {
                      return l10n.inventoryPackNameRequired;
                    }
                  }
                  return null;
                },
                onChanged: (name) {
                  final currentPack =
                      state.defaultPack ??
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
                labelText: l10n.inventoryPackContains,
                errorText: _defaultPackContainsError,
                onChanged: (contains) {
                  setState(() => _defaultPackContainsError = null);
                  final currentPack =
                      state.defaultPack ??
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
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l10n.inventoryPriceLabelPack,
                  prefixText: '₹ ',
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return widget.existingProduct == null
                        ? null
                        : l10n.inventoryPriceRequired;
                  }
                  return _amountValidator(val);
                },
                onChanged: (val) {
                  final currentPack =
                      state.defaultPack ??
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
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('default-pack-barcode'),
                controller: _defaultPackBarcodeController,
                readOnly: _defaultPackBarcodeLocked,
                decoration: InputDecoration(
                  labelText: l10n.inventoryPackBarcodeLabel,
                  border: const OutlineInputBorder(),
                  suffixIcon: _defaultPackBarcodeLocked
                      ? TextButton(
                          key: packSheetChangeBarcodeKey,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: _changeDefaultPackBarcode,
                          child: Text(l10n.inventoryChange),
                        )
                      : null,
                ),
                validator: (value) {
                  final barcode = value?.trim() ?? '';
                  if (barcode.isEmpty) return null;
                  final conflictsWithProduct =
                      state.barcode.trim().isNotEmpty &&
                      state.barcode.trim() == barcode;
                  final conflictsWithAnotherPack = state.activePacks.any(
                    (pack) => pack.barcode?.trim() == barcode,
                  );
                  if (conflictsWithProduct || conflictsWithAnotherPack) {
                    return l10n.inventoryBarcodeInUse;
                  }
                  return null;
                },
                onChanged: (value) {
                  final currentPack =
                      state.defaultPack ??
                      PackEntry(
                        id: null,
                        name: _defaultPackNameController.text,
                        contains: state.priceBasis,
                        price: state.sellingPrice,
                        barcode: null,
                        isActive: true,
                      );
                  widget.onChanged(
                    state.copyWith(
                      defaultPack: currentPack.copyWith(
                        barcode: value.trim().isEmpty ? null : value,
                      ),
                    ),
                  );
                },
              ),
            ],

            const SizedBox(height: 20),

            TextFormField(
              key: productCostPriceKey,
              controller: _costPriceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l10n.inventoryCostLabel,
                helperText: costHelper,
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
                    state.copyWith(costPrice: '', costBasisBaseQuantity: null),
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
              Semantics(
                liveRegion: true,
                child: Text(
                  _costNotice!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Low-stock alert
            QuantityUnitField(
              key: const ValueKey('product-low-stock'),
              baseUnit: state.baseUnit,
              entry:
                  state.lowStockAlert ??
                  QuantityEntry(
                    amount: '',
                    unit: compatibleUnitsForBase(state.baseUnit).last,
                  ),
              labelText: l10n.inventoryLowStockLabel,
              onChanged: (entry) {
                final trimmed = entry.amount.trim();
                widget.onChanged(
                  state.copyWith(lowStockAlert: trimmed.isEmpty ? null : entry),
                );
              },
            ),

            const SizedBox(height: 20),

            // Pack sizes & other options
            OtherWaysSection(
              baseUnit: state.baseUnit,
              activePacks: state.activePacks,
              retiredPacks: state.retiredPacks,
              onAddPack: widget.onAddPack ?? () {},
              onEditPack: (index) => widget.onEditPack?.call(index),
              onRemovePack: (index) => widget.onRemovePack?.call(index),
              onRestorePack: (index) => widget.onRestorePack?.call(index),
              defaultOption: state.defaultOptionId != null
                  ? state.defaultOptionSummary(l10n)
                  : null,
              onSwitchOffDefault: state.canSwitchOffDefault
                  ? widget.onSwitchOffDefault
                  : null,
              hasDefaultOption:
                  state.saleMode != DefaultSaleMode.fixedPackOnly ||
                  state.defaultPack != null,
            ),
            const SizedBox(height: 20),

            // Summary banner
            if (summary != null) ...[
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
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Save Action
            SizedBox(
              height: 52,
              child: FilledButton(
                key: saveProductKey,
                onPressed: (widget.isSaving || widget.writesBlocked)
                    ? null
                    : () {
                        final containsErr = _validateDefaultPackContains();
                        setState(() => _defaultPackContainsError = containsErr);
                        if (_formKey.currentState?.validate() != true ||
                            containsErr != null) {
                          return;
                        }
                        if (isLooseVolumeDisabled &&
                            state.saleMode == DefaultSaleMode.looseQuantity) {
                          return;
                        }
                        widget.onSave();
                      },
                child: widget.isSaving
                    ? Semantics(
                        label: l10n.inventorySavingProduct,
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      )
                    : Text(l10n.inventorySaveProduct),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  String? _validateDefaultPackContains() {
    if (widget.state.saleMode != DefaultSaleMode.fixedPackOnly) return null;
    final contains =
        widget.state.defaultPack?.contains ?? widget.state.priceBasis;
    final amountText = contains.amount.trim();
    if (amountText.isEmpty) {
      return context.l10n.inventoryQuantityRequired;
    }
    final int? parsedQty;
    try {
      parsedQty = quantityEntryToBaseQuantity(
        contains,
        expectedBaseUnit: widget.state.baseUnit,
        emptyIsNull: false,
      );
    } on ValidationException catch (e) {
      return userMessageFor(context.l10n, e);
    }
    if (parsedQty == null || parsedQty <= 0) {
      return context.l10n.inventoryQuantityInvalid;
    }
    return null;
  }

  String? _buildSummary() {
    final state = widget.state;
    final price = state.sellingPrice.trim();
    if (price.isEmpty) return null;

    final l10n = context.l10n;
    final unitPlural = switch (state.baseUnit) {
      BaseUnit.piece => l10n.inventoryUnitItems,
      BaseUnit.gram => l10n.inventoryStoredGrams,
      BaseUnit.millilitre => l10n.inventoryStoredMillilitres,
    };

    switch (state.saleMode) {
      case DefaultSaleMode.item:
        return l10n.inventorySummaryItem('₹$price');
      case DefaultSaleMode.looseQuantity:
        final basisDisplay = _formatBasisDisplay(state.priceBasis);
        final unitLabel = state.priceBasis.unit.localizedName(l10n);
        return l10n.inventorySummaryLoose(
          unitLabel,
          '₹$price',
          basisDisplay,
          unitPlural,
        );
      case DefaultSaleMode.fixedPackOnly:
        final packName = state.defaultPack?.name.trim() ?? '';
        if (packName.isEmpty) return null;
        return l10n.inventorySummaryPack(packName, '₹$price', unitPlural);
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
        : (isDisabled
              ? theme.colorScheme.surfaceContainerLow
              : theme.colorScheme.surface);

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: borderColor, width: isSelected ? 2 : 1),
    );

    // One radio-like control: say what it is, whether it is chosen and, when
    // it is off, why. The visual children are excluded so they are not read
    // a second time as loose text.
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: isSelected,
      enabled: !isDisabled,
      label: context.l10n.inventoryModeSemantics(
        title,
        disabledReason ?? subtitle,
      ),
      onTap: isDisabled ? null : onTap,
      excludeSemantics: true,
      child: Material(
        color: bgColor,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isDisabled ? null : onTap,
          customBorder: shape,
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.all(12),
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
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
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
