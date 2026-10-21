import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/presentation/barcode_capture_page.dart';
import 'package:unknown/features/inventory/presentation/product_form/change_barcode_dialog.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/inventory/presentation/section_label.dart';
import 'package:unknown/l10n/app_localizations.dart';

class ProductIdentityStep extends ConsumerStatefulWidget {
  const ProductIdentityStep({
    required this.state,
    required this.isExistingProduct,
    this.savedBarcode,
    this.onChangeBarcode,
    this.currentStockBaseQuantity,
    this.suggestion,
    this.barcodeErrorText,
    required this.onStateChanged,
    required this.onContinue,
    this.onPickPhoto,
    this.photosSection,
    super.key,
  });

  final ProductFormState state;
  final bool isExistingProduct;

  /// The barcode as saved on the server. When present it can only be changed
  /// through [onChangeBarcode], never by typing into the form.
  final String? savedBarcode;
  final VoidCallback? onChangeBarcode;
  final int? currentStockBaseQuantity;
  final CatalogSuggestion? suggestion;
  final String? barcodeErrorText;
  final ValueChanged<ProductFormState> onStateChanged;
  final VoidCallback onContinue;
  final VoidCallback? onPickPhoto;

  /// Shown between the identity fields and the stock basis.
  final Widget? photosSection;

  @override
  ConsumerState<ProductIdentityStep> createState() =>
      _ProductIdentityStepState();
}

class _ProductIdentityStepState extends ConsumerState<ProductIdentityStep> {
  late ProductFormState _currentState;
  late final TextEditingController _nameController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _categoryController;
  late final TextEditingController _hsnController;
  String? _nameError;

  bool get _barcodeLocked =>
      widget.isExistingProduct &&
      (widget.savedBarcode?.isNotEmpty ?? false) &&
      widget.onChangeBarcode != null;

  @override
  void initState() {
    super.initState();
    _currentState = widget.state;
    _nameController = TextEditingController(text: _currentState.name);
    _barcodeController = TextEditingController(text: _currentState.barcode);
    _categoryController = TextEditingController(text: _currentState.category);
    _hsnController = TextEditingController(text: _currentState.hsnCode);
  }

  @override
  void didUpdateWidget(ProductIdentityStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state) {
      _currentState = widget.state;
    }
    if (_currentState.name != _nameController.text) {
      _nameController.text = _currentState.name;
    }
    if (_currentState.barcode != _barcodeController.text) {
      _barcodeController.text = _currentState.barcode;
    }
    if (_currentState.category != _categoryController.text) {
      _categoryController.text = _currentState.category;
    }
    if (_currentState.hsnCode != _hsnController.text) {
      _hsnController.text = _currentState.hsnCode;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _barcodeController.dispose();
    _categoryController.dispose();
    _hsnController.dispose();
    super.dispose();
  }

  void _onNameChanged(String val) {
    if (_nameError != null && val.trim().isNotEmpty) {
      setState(() => _nameError = null);
    }
    _currentState = _currentState.copyWith(name: val);
    widget.onStateChanged(_currentState);
  }

  void _onBarcodeChanged(String val) {
    _currentState = _currentState.copyWith(barcode: val);
    widget.onStateChanged(_currentState);
  }

  void _onCategoryChanged(String val) {
    _currentState = _currentState.copyWith(category: val);
    widget.onStateChanged(_currentState);
  }

  void _onHsnChanged(String val) {
    _currentState = _currentState.copyWith(hsnCode: val);
    widget.onStateChanged(_currentState);
  }

  Future<void> _onSelectBaseUnit(BaseUnit unit) async {
    if (unit == _currentState.baseUnit) return;

    if (_currentState.activePacks.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.l10n.inventoryRecountTitle),
          content: Text(ctx.l10n.inventoryRecountBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.l10n.inventoryCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.l10n.inventoryChange),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final saleMode = switch (unit) {
      BaseUnit.piece => DefaultSaleMode.item,
      BaseUnit.gram => DefaultSaleMode.looseQuantity,
      BaseUnit.millilitre => DefaultSaleMode.fixedPackOnly,
    };
    final priceBasis = switch (unit) {
      BaseUnit.piece => const QuantityEntry(
        amount: '1',
        unit: QuantityUnit.item,
      ),
      BaseUnit.gram => const QuantityEntry(
        amount: '1',
        unit: QuantityUnit.kilogram,
      ),
      BaseUnit.millilitre => const QuantityEntry(
        amount: '1',
        unit: QuantityUnit.litre,
      ),
    };
    final defaultPack = switch (unit) {
      BaseUnit.millilitre => const PackEntry(
        id: null,
        name: '1 litre pack',
        contains: QuantityEntry(amount: '1', unit: QuantityUnit.litre),
        price: '',
        barcode: null,
        isActive: true,
      ),
      _ => null,
    };

    setState(() {
      _currentState = _currentState.copyWith(
        baseUnit: unit,
        saleMode: saleMode,
        priceBasis: priceBasis,
        defaultPack: defaultPack,
        activePacks: const [],
        retiredPacks: const [],
      );
    });
    widget.onStateChanged(_currentState);
  }

  Future<void> _scanBarcode() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            BarcodeCapturePage(title: context.l10n.inventoryScanBarcodeTitle),
      ),
    );
    if (!mounted || scanned == null) return;
    _barcodeController.text = scanned;
    _onBarcodeChanged(scanned);
  }

  void _validateAndContinue() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = context.l10n.inventoryNameRequired);
      return;
    }
    widget.onStateChanged(
      widget.state.copyWith(
        name: _nameController.text,
        barcode: _barcodeController.text,
        category: _categoryController.text,
        hsnCode: _hsnController.text,
      ),
    );
    widget.onContinue();
  }

  void _showWhyLockedDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.inventoryWhyLockedTitle),
        content: Text(ctx.l10n.inventoryWhyLockedBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.l10n.inventoryOk),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photoPicker = ref.watch(productPhotoPickerProvider);
    final verifiedAt = widget.suggestion?.lastVerifiedAt;
    final l10n = context.l10n;
    final verifiedDate = verifiedAt == null
        ? null
        : '${verifiedAt.toUtc().year.toString().padLeft(4, '0')}-'
              '${verifiedAt.toUtc().month.toString().padLeft(2, '0')}-'
              '${verifiedAt.toUtc().day.toString().padLeft(2, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.suggestion != null) ...[
          Card(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    color: theme.colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      verifiedDate == null
                          ? l10n.inventorySuggestionUnverified(
                              widget.suggestion!.source,
                              _confidenceWord(
                                l10n,
                                widget.suggestion!.confidence,
                              ),
                            )
                          : l10n.inventorySuggestionVerified(
                              widget.suggestion!.source,
                              _confidenceWord(
                                l10n,
                                widget.suggestion!.confidence,
                              ),
                              verifiedDate,
                            ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 1. Product Name
        TextFormField(
          key: productNameKey,
          controller: _nameController,
          decoration: InputDecoration(
            labelText: l10n.inventoryProductNameLabel,
            border: const OutlineInputBorder(),
            errorText: _nameError,
          ),
          onChanged: _onNameChanged,
        ),
        const SizedBox(height: 16),

        // 2. Barcode with 48x48 Scan Action
        TextFormField(
          key: productBarcodeKey,
          controller: _barcodeController,
          readOnly: _barcodeLocked,
          decoration: InputDecoration(
            labelText: l10n.inventoryBarcodeOptionalLabel,
            border: const OutlineInputBorder(),
            errorText: widget.barcodeErrorText,
            suffixIcon: _barcodeLocked
                ? TextButton(
                    key: changeProductBarcodeKey,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: widget.onChangeBarcode,
                    child: Text(l10n.inventoryChange),
                  )
                : IconButton(
                    key: const ValueKey('scan-product-barcode-button'),
                    icon: const Icon(Icons.qr_code_scanner),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    padding: const EdgeInsets.all(12),
                    tooltip: l10n.inventoryScanBarcodeTooltip,
                    onPressed: _scanBarcode,
                  ),
          ),
          onChanged: _onBarcodeChanged,
        ),
        const SizedBox(height: 16),

        // 3. Category
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                key: productCategoryKey,
                controller: _categoryController,
                decoration: InputDecoration(
                  labelText: l10n.inventoryCategoryLabel,
                  border: const OutlineInputBorder(),
                ),
                onChanged: _onCategoryChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                key: productHsnCodeKey,
                controller: _hsnController,
                decoration: const InputDecoration(
                  labelText: 'HSN / SAC (optional)',
                  border: OutlineInputBorder(),
                ),
                onChanged: _onHsnChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 4. Photo Picker
        if (photoPicker != null) ...[
          OutlinedButton.icon(
            key: pickProductPhotoKey,
            onPressed: widget.onPickPhoto,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(
              _currentState.selectedImagePath == null
                  ? l10n.inventoryAddPhoto
                  : l10n.inventoryChangePhoto,
            ),
          ),
          const SizedBox(height: 24),
        ],

        if (widget.photosSection case final photos?) ...[
          photos,
          const SizedBox(height: 24),
        ],

        // 5. Stock Counting Basis
        SectionLabel(l10n.inventoryHowCounted),
        const SizedBox(height: 8),

        if (widget.isExistingProduct)
          Card(
            key: productBaseUnitKey,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.inventoryCountedBy(
                            _methodName(l10n, _currentState.baseUnit),
                            _unitPlural(l10n, _currentState.baseUnit),
                          ),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton(
                        onPressed: _showWhyLockedDialog,
                        child: Text(l10n.inventoryWhy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.inventoryLockedBecauseSaved,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (widget.currentStockBaseQuantity case final stock?) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.inventoryCurrentStock(
                        formatBaseQuantity(
                          _currentState.baseUnit,
                          stock,
                          l10n: l10n,
                        ),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          )
        else ...[
          Wrap(
            key: productBaseUnitKey,
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const ValueKey('unit-choice-piece'),
                label: Text(l10n.inventoryByItem),
                selected: _currentState.baseUnit == BaseUnit.piece,
                onSelected: (selected) {
                  if (selected) _onSelectBaseUnit(BaseUnit.piece);
                },
              ),
              ChoiceChip(
                key: const ValueKey('unit-choice-weight'),
                label: Text(l10n.inventoryByWeight),
                selected: _currentState.baseUnit == BaseUnit.gram,
                onSelected: (selected) {
                  if (selected) _onSelectBaseUnit(BaseUnit.gram);
                },
              ),
              ChoiceChip(
                key: const ValueKey('unit-choice-volume'),
                label: Text(l10n.inventoryByVolume),
                selected: _currentState.baseUnit == BaseUnit.millilitre,
                onSelected: (selected) {
                  if (selected) _onSelectBaseUnit(BaseUnit.millilitre);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(switch (_currentState.baseUnit) {
            BaseUnit.piece => l10n.inventoryHintPiece,
            BaseUnit.gram => l10n.inventoryHintGram,
            BaseUnit.millilitre => l10n.inventoryHintMillilitre,
          }, style: theme.textTheme.bodySmall),
        ],

        const SizedBox(height: 24),

        // 7. Continue
        FilledButton(
          onPressed: _validateAndContinue,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          // Names where it goes, so it reads as the next step of this form and
          // not as a generic confirm.
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  l10n.inventoryNextSelling,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward, size: 18),
            ],
          ),
        ),
      ],
    );
  }

  String _methodName(AppLocalizations l10n, BaseUnit unit) => switch (unit) {
    BaseUnit.piece => l10n.inventoryMethodItem,
    BaseUnit.gram => l10n.inventoryMethodWeight,
    BaseUnit.millilitre => l10n.inventoryMethodVolume,
  };

  String _unitPlural(AppLocalizations l10n, BaseUnit unit) => switch (unit) {
    BaseUnit.piece => l10n.inventoryStoredPieces,
    BaseUnit.gram => l10n.inventoryStoredGrams,
    BaseUnit.millilitre => l10n.inventoryStoredMillilitres,
  };

  String _confidenceWord(AppLocalizations l10n, CatalogConfidence confidence) =>
      switch (confidence) {
        CatalogConfidence.high => l10n.inventoryConfidenceHigh,
        CatalogConfidence.medium => l10n.inventoryConfidenceMedium,
        CatalogConfidence.low => l10n.inventoryConfidenceLow,
      };
}
