import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/stock_ledger_sheet.dart';
import 'package:uuid/uuid.dart';

const productNameKey = ValueKey('product-name');
const productBarcodeKey = ValueKey('product-barcode');
const productCostPriceKey = ValueKey('product-cost-price');
const productSellingPriceKey = ValueKey('product-selling-price');
const productOpeningStockKey = ValueKey('product-opening-stock');
const productBaseUnitKey = ValueKey('product-base-unit');
const pickProductPhotoKey = ValueKey('pick-product-photo');
const saveProductKey = ValueKey('save-product');

final class _AdditionalOptionItem {
  const _AdditionalOptionItem({
    this.id,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricedBaseQuantity,
    required this.price,
    required this.containsDisplay,
  });

  final String? id;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricedBaseQuantity;
  final String price;
  final String containsDisplay;
}

class ProductFormPage extends ConsumerStatefulWidget {
  const ProductFormPage({this.initialBarcode, this.product, super.key});

  final String? initialBarcode;
  final Product? product;

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  late final TextEditingController _barcode;
  final _category = TextEditingController();
  final _costPrice = TextEditingController();
  final _sellingPrice = TextEditingController();
  final _openingStock = TextEditingController(text: '0');
  final _lowStock = TextEditingController();

  BaseUnit _baseUnit = BaseUnit.piece;
  String? _primaryOptionId;

  String _selectedWeightPreset = '1 kg';
  final _customWeightAmount = TextEditingController(text: '1');
  String _customWeightUnit = 'kg';

  String _selectedVolumePreset = '1 litre';
  final _customVolumeAmount = TextEditingController(text: '1');
  String _customVolumeUnit = 'litre';

  final List<_AdditionalOptionItem> _additionalOptions = [];

  String? _selectedImagePath;
  String? _error;
  var _saving = false;
  String? _idempotencyKey;
  String? _deleteIdempotencyKey;
  String? _submittedPayloadSignature;
  Product? _currentProduct;

  @override
  void initState() {
    super.initState();
    _currentProduct = widget.product;
    if (_currentProduct != null) {
      _populateFromProduct(_currentProduct!);
    } else {
      _barcode = TextEditingController(text: widget.initialBarcode);
    }
  }

  void _populateFromProduct(Product product) {
    _currentProduct = product;
    _name.text = product.name;
    _barcode = TextEditingController(
      text: product.barcode ?? widget.initialBarcode,
    );
    _category.text = product.category ?? '';
    _costPrice.text = _formatPaise(product.costPricePaise);
    _sellingPrice.text = _formatPaise(product.defaultSellingPricePaise);
    _baseUnit = product.baseUnit;
    _selectedImagePath = product.imagePath;

    if (product.sellingOptions.isNotEmpty) {
      final primary = product.sellingOptions.first;
      _primaryOptionId = primary.id;
      final factor = primary.baseUnitsPerInputUnit;

      if (product.baseUnit == BaseUnit.gram) {
        if (factor == 1000) {
          _selectedWeightPreset = '1 kg';
        } else if (factor == 500) {
          _selectedWeightPreset = '500 g';
        } else if (factor == 250) {
          _selectedWeightPreset = '250 g';
        } else if (factor == 100) {
          _selectedWeightPreset = '100 g';
        } else {
          _selectedWeightPreset = 'Custom';
          if (factor >= 1000 && factor % 1000 == 0) {
            _customWeightAmount.text = (factor ~/ 1000).toString();
            _customWeightUnit = 'kg';
          } else {
            _customWeightAmount.text = factor.toString();
            _customWeightUnit = 'g';
          }
        }
      } else if (product.baseUnit == BaseUnit.millilitre) {
        if (factor == 1000) {
          _selectedVolumePreset = '1 litre';
        } else if (factor == 500) {
          _selectedVolumePreset = '500 ml';
        } else if (factor == 250) {
          _selectedVolumePreset = '250 ml';
        } else if (factor == 100) {
          _selectedVolumePreset = '100 ml';
        } else {
          _selectedVolumePreset = 'Custom';
          if (factor >= 1000 && factor % 1000 == 0) {
            _customVolumeAmount.text = (factor ~/ 1000).toString();
            _customVolumeUnit = 'litre';
          } else {
            _customVolumeAmount.text = factor.toString();
            _customVolumeUnit = 'ml';
          }
        }
      }

      _additionalOptions.clear();
      for (final opt in product.sellingOptions.skip(1)) {
        _additionalOptions.add(
          _AdditionalOptionItem(
            id: opt.id,
            label: opt.label,
            baseUnitsPerInputUnit: opt.baseUnitsPerInputUnit,
            pricedBaseQuantity: opt.pricedBaseQuantity,
            price: _formatPaise(opt.pricePaise),
            containsDisplay: _formatContainsDisplay(
              opt.baseUnitsPerInputUnit,
              product.baseUnit,
            ),
          ),
        );
      }
    }

    final mult = _stockUnitMultiplier;
    final stockVal = product.stockBaseQuantity;
    if (mult > 1 && stockVal % mult == 0) {
      _openingStock.text = (stockVal ~/ mult).toString();
    } else if (mult > 1) {
      _openingStock.text = (stockVal / mult).toStringAsFixed(2);
    } else {
      _openingStock.text = stockVal.toString();
    }

    if (product.lowStockThresholdBaseQuantity case final thresh?) {
      if (mult > 1 && thresh % mult == 0) {
        _lowStock.text = (thresh ~/ mult).toString();
      } else if (mult > 1) {
        _lowStock.text = (thresh / mult).toStringAsFixed(2);
      } else {
        _lowStock.text = thresh.toString();
      }
    } else {
      _lowStock.text = '';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _barcode.dispose();
    _category.dispose();
    _costPrice.dispose();
    _sellingPrice.dispose();
    _openingStock.dispose();
    _lowStock.dispose();
    _customWeightAmount.dispose();
    _customVolumeAmount.dispose();
    super.dispose();
  }

  int get _primaryConversion {
    switch (_baseUnit) {
      case BaseUnit.piece:
        return 1;
      case BaseUnit.gram:
        switch (_selectedWeightPreset) {
          case '100 g':
            return 100;
          case '250 g':
            return 250;
          case '500 g':
            return 500;
          case '1 kg':
            return 1000;
          default:
            final amt = double.tryParse(_customWeightAmount.text.trim()) ?? 1.0;
            return (_customWeightUnit == 'kg' ? amt * 1000 : amt).round().clamp(
              1,
              1000000000,
            );
        }
      case BaseUnit.millilitre:
        switch (_selectedVolumePreset) {
          case '100 ml':
            return 100;
          case '250 ml':
            return 250;
          case '500 ml':
            return 500;
          case '1 litre':
            return 1000;
          default:
            final amt = double.tryParse(_customVolumeAmount.text.trim()) ?? 1.0;
            return (_customVolumeUnit == 'litre' ? amt * 1000 : amt)
                .round()
                .clamp(1, 1000000000);
        }
    }
  }

  int get _primaryPricedQuantity => _primaryConversion;

  String get _primaryLabel {
    switch (_baseUnit) {
      case BaseUnit.piece:
        return 'piece';
      case BaseUnit.gram:
        switch (_selectedWeightPreset) {
          case '100 g':
            return '100 g';
          case '250 g':
            return '250 g';
          case '500 g':
            return '500 g';
          case '1 kg':
            return 'kg';
          default:
            final amt = _customWeightAmount.text.trim();
            return amt.isEmpty || amt == '1'
                ? _customWeightUnit
                : '$amt $_customWeightUnit';
        }
      case BaseUnit.millilitre:
        switch (_selectedVolumePreset) {
          case '100 ml':
            return '100 ml';
          case '250 ml':
            return '250 ml';
          case '500 ml':
            return '500 ml';
          case '1 litre':
            return 'litre';
          default:
            final amt = _customVolumeAmount.text.trim();
            return amt.isEmpty || amt == '1'
                ? _customVolumeUnit
                : '$amt $_customVolumeUnit';
        }
    }
  }

  String get _primaryAmountDisplay {
    switch (_baseUnit) {
      case BaseUnit.piece:
        return 'piece';
      case BaseUnit.gram:
        return _selectedWeightPreset == 'Custom'
            ? '${_customWeightAmount.text.trim()} $_customWeightUnit'
            : _selectedWeightPreset;
      case BaseUnit.millilitre:
        return _selectedVolumePreset == 'Custom'
            ? '${_customVolumeAmount.text.trim()} $_customVolumeUnit'
            : _selectedVolumePreset;
    }
  }

  String get _stockFriendlyUnit {
    switch (_baseUnit) {
      case BaseUnit.piece:
        return 'piece';
      case BaseUnit.gram:
        return _selectedWeightPreset == '1 kg' ||
                (_selectedWeightPreset == 'Custom' && _customWeightUnit == 'kg')
            ? 'kg'
            : 'g';
      case BaseUnit.millilitre:
        return _selectedVolumePreset == '1 litre' ||
                (_selectedVolumePreset == 'Custom' &&
                    _customVolumeUnit == 'litre')
            ? 'litre'
            : 'ml';
    }
  }

  int get _stockUnitMultiplier {
    switch (_baseUnit) {
      case BaseUnit.piece:
        return 1;
      case BaseUnit.gram:
        return _stockFriendlyUnit == 'kg' ? 1000 : 1;
      case BaseUnit.millilitre:
        return _stockFriendlyUnit == 'litre' ? 1000 : 1;
    }
  }

  bool get _isRegularSaleValid {
    final text = _sellingPrice.text.trim();
    return text.isNotEmpty && _amountValidator(text) == null;
  }

  Future<void> _pickPhoto() async {
    final picker = ref.read(productPhotoPickerProvider);
    if (picker == null) return;
    try {
      final selected = await picker();
      if (selected != null && mounted) {
        setState(() {
          _selectedImagePath = selected;
          _idempotencyKey = null;
          _submittedPayloadSignature = null;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Could not select photo: $error')),
          );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final stockMultiplier = _stockUnitMultiplier;
    final parsedOpening = double.tryParse(_openingStock.text.trim()) ?? 0.0;
    final openingBase = (parsedOpening * stockMultiplier).round().toString();

    final lowStockText = _lowStock.text.trim();
    final String lowStockBase;
    if (lowStockText.isEmpty) {
      lowStockBase = '';
    } else {
      final parsedLow = double.tryParse(lowStockText) ?? 0.0;
      lowStockBase = (parsedLow * stockMultiplier).round().toString();
    }

    final primaryOption = SellingOptionInput(
      id: _primaryOptionId,
      label: _primaryLabel,
      baseUnitsPerInputUnit: _primaryConversion.toString(),
      price: _sellingPrice.text,
      pricedBaseQuantity: _primaryPricedQuantity.toString(),
    );

    final input = ProductFormInput(
      name: _name.text,
      barcode: _barcode.text,
      category: _category.text,
      costPrice: _costPrice.text.trim().isEmpty ? '0' : _costPrice.text,
      defaultSellingPrice: _sellingPrice.text,
      baseUnit: _baseUnit,
      openingStock: openingBase,
      lowStockThreshold: lowStockBase,
      selectedImagePath: _selectedImagePath,
      sellingOptions: [
        primaryOption,
        for (final opt in _additionalOptions)
          SellingOptionInput(
            id: opt.id,
            label: opt.label,
            baseUnitsPerInputUnit: opt.baseUnitsPerInputUnit.toString(),
            price: opt.price,
            pricedBaseQuantity: opt.pricedBaseQuantity.toString(),
          ),
      ],
    );

    final controller = ref.read(inventoryControllerProvider);
    String currentSig;
    try {
      currentSig = controller.productMutationIdentity(
        input: input,
        existing: _currentProduct,
      );
    } catch (_) {
      currentSig = const Uuid().v4();
    }
    if (_submittedPayloadSignature != currentSig) {
      _idempotencyKey = const Uuid().v4();
      _submittedPayloadSignature = currentSig;
    }
    final key = _idempotencyKey!;

    try {
      final Product savedProduct;
      if (_currentProduct case final existing?) {
        savedProduct = await controller.updateProduct(
          existing: existing,
          input: input,
          idempotencyKey: key,
        );
      } else {
        savedProduct = await controller.createProduct(
          input,
          idempotencyKey: key,
        );
      }
      _idempotencyKey = null;
      _submittedPayloadSignature = null;
      if (mounted && Navigator.of(context).canPop()) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Product saved')));
        Navigator.of(context).pop(savedProduct);
      }
    } on VersionConflictException {
      _idempotencyKey = null;
      _submittedPayloadSignature = null;
      if (_currentProduct != null) {
        try {
          final latest = await ref
              .read(productRepositoryProvider)
              .getById(_currentProduct!.id);
          if (latest != null && mounted) {
            setState(() {
              _populateFromProduct(latest);
              _error = 'This product was modified elsewhere. Form reloaded with latest version.';
            });
            return;
          }
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _error = 'This product was modified elsewhere. Please reload.';
        });
      }
    } on ValidationException catch (error) {
      _idempotencyKey = null;
      _submittedPayloadSignature = null;
      if (mounted) setState(() => _error = error.message);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _error = 'Could not save product: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final product = _currentProduct;
    if (product == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete product'),
        content: Text(
          'Are you sure you want to delete "${product.name}"? '
          'This will remove it from the catalog.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final key = _deleteIdempotencyKey ??= const Uuid().v4();
    setState(() => _saving = true);
    try {
      await ref
          .read(inventoryControllerProvider)
          .deleteProduct(product, idempotencyKey: key);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Deleted "${product.name}"')));
        Navigator.of(context).pop();
      }
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _saving = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Failed to delete product: $error';
          _saving = false;
        });
      }
    }
  }

  void _openSellingOptionSheet({_AdditionalOptionItem? existing, int? index}) {
    final nameController = TextEditingController(text: existing?.label ?? '');
    final priceController = TextEditingController(text: existing?.price ?? '');

    String initialUnit;
    String initialAmount;
    if (existing != null) {
      final base = existing.baseUnitsPerInputUnit;
      if (_baseUnit == BaseUnit.gram) {
        if (base >= 1000 && base % 1000 == 0) {
          initialUnit = 'kg';
          initialAmount = (base ~/ 1000).toString();
        } else {
          initialUnit = 'g';
          initialAmount = base.toString();
        }
      } else if (_baseUnit == BaseUnit.millilitre) {
        if (base >= 1000 && base % 1000 == 0) {
          initialUnit = 'litre';
          initialAmount = (base ~/ 1000).toString();
        } else {
          initialUnit = 'ml';
          initialAmount = base.toString();
        }
      } else {
        initialUnit = 'piece';
        initialAmount = base.toString();
      }
    } else {
      if (_baseUnit == BaseUnit.gram) {
        initialUnit = 'kg';
        initialAmount = '1';
      } else if (_baseUnit == BaseUnit.millilitre) {
        initialUnit = 'litre';
        initialAmount = '1';
      } else {
        initialUnit = 'piece';
        initialAmount = '1';
      }
    }

    final amountController = TextEditingController(text: initialAmount);
    var selectedUnit = initialUnit;
    final sheetFormKey = GlobalKey<FormState>();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: sheetFormKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        existing == null
                            ? 'Add pack size or selling option'
                            : 'Edit selling option',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('option-sheet-name'),
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText:
                              'Option name (e.g. 25 kg sack, Packet of 10)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Option name is required'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              key: const ValueKey('option-sheet-amount'),
                              controller: amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Contains amount',
                                border: OutlineInputBorder(),
                              ),
                              validator: _positiveNumberValidator,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('option-sheet-unit'),
                              initialValue: selectedUnit,
                              decoration: const InputDecoration(
                                labelText: 'Unit',
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                if (_baseUnit == BaseUnit.piece)
                                  const DropdownMenuItem(
                                    value: 'piece',
                                    child: Text('piece'),
                                  ),
                                if (_baseUnit == BaseUnit.gram) ...[
                                  const DropdownMenuItem(
                                    value: 'kg',
                                    child: Text('kg'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 'g',
                                    child: Text('g'),
                                  ),
                                ],
                                if (_baseUnit == BaseUnit.millilitre) ...[
                                  const DropdownMenuItem(
                                    value: 'litre',
                                    child: Text('litre'),
                                  ),
                                  const DropdownMenuItem(
                                    value: 'ml',
                                    child: Text('ml'),
                                  ),
                                ],
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setSheetState(() => selectedUnit = val);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('option-sheet-price'),
                        controller: priceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Selling price (₹)',
                          prefixText: '₹ ',
                          border: OutlineInputBorder(),
                        ),
                        validator: _amountValidator,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const ValueKey('option-sheet-save'),
                        onPressed: () {
                          if (!sheetFormKey.currentState!.validate()) return;
                          final amt = double.parse(
                            amountController.text.trim(),
                          );
                          final int baseUnits;
                          if (selectedUnit == 'kg' || selectedUnit == 'litre') {
                            baseUnits = (amt * 1000).round();
                          } else {
                            baseUnits = amt.round();
                          }
                          final item = _AdditionalOptionItem(
                            id: existing?.id,
                            label: nameController.text.trim(),
                            baseUnitsPerInputUnit: baseUnits,
                            pricedBaseQuantity: baseUnits,
                            price: priceController.text.trim(),
                            containsDisplay: _formatContainsDisplay(
                              baseUnits,
                              _baseUnit,
                            ),
                          );
                          setState(() {
                            if (index != null &&
                                index < _additionalOptions.length) {
                              _additionalOptions[index] = item;
                            } else {
                              _additionalOptions.add(item);
                            }
                          });
                          Navigator.pop(context);
                        },
                        child: const Text('Save option'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<StockTransaction>>? ledgerAsync =
        widget.product != null
        ? ref.watch(productLedgerProvider(widget.product!.id))
        : null;
    final hasHistory = ledgerAsync?.value?.isNotEmpty ?? false;
    final isLedgerLoading = ledgerAsync?.isLoading ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'Add product' : 'Edit product'),
        actions: [
          if (_currentProduct != null) ...[
            IconButton(
              key: const ValueKey('product-stock-history'),
              icon: const Icon(Icons.history),
              tooltip: 'Stock history',
              onPressed: () => showStockLedgerSheet(
                context: context,
                product: _currentProduct!,
              ),
            ),
            IconButton(
              key: const ValueKey('delete-product-button'),
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              tooltip: 'Delete product',
              onPressed: _saving ? null : _confirmDelete,
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'PRODUCT',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: productNameKey,
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Product name',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Name is required'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: productBarcodeKey,
                controller: _barcode,
                decoration: const InputDecoration(
                  labelText: 'Barcode (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _category,
                decoration: const InputDecoration(
                  labelText: 'Category (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (ref.watch(productPhotoPickerProvider) != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: pickProductPhotoKey,
                  onPressed: _pickPhoto,
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(
                    _selectedImagePath == null
                        ? 'Add product photo'
                        : 'Photo selected',
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'HOW IS STOCK COUNTED?',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
              const SizedBox(height: 8),
              if (hasHistory)
                Card(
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
                                'Counted by ${_methodName(_baseUnit)} · stored in ${_unitPlural(_baseUnit)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Why is this locked?'),
                                  content: const Text(
                                    'Previous stock and sales are recorded in this unit. '
                                    'Changing it would make those quantities incorrect. '
                                    'Create a new product if the original unit was wrong.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('OK'),
                                    ),
                                  ],
                                ),
                              ),
                              child: const Text('Why?'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Locked because this product already has stock history.',
                          style: TextStyle(fontSize: 13),
                        ),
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
                      label: const Text('Per piece'),
                      selected: _baseUnit == BaseUnit.piece,
                      onSelected: isLedgerLoading
                          ? null
                          : (selected) {
                              if (selected) {
                                setState(() => _baseUnit = BaseUnit.piece);
                              }
                            },
                    ),
                    ChoiceChip(
                      key: const ValueKey('unit-choice-weight'),
                      label: const Text('By weight'),
                      selected: _baseUnit == BaseUnit.gram,
                      onSelected: isLedgerLoading
                          ? null
                          : (selected) {
                              if (selected) {
                                setState(() => _baseUnit = BaseUnit.gram);
                              }
                            },
                    ),
                    ChoiceChip(
                      key: const ValueKey('unit-choice-volume'),
                      label: const Text('By volume'),
                      selected: _baseUnit == BaseUnit.millilitre,
                      onSelected: isLedgerLoading
                          ? null
                          : (selected) {
                              if (selected) {
                                setState(() => _baseUnit = BaseUnit.millilitre);
                              }
                            },
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _contextualExplanation(_baseUnit),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'REGULAR SALE',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
              const SizedBox(height: 12),
              if (_baseUnit == BaseUnit.piece) ...[
                TextFormField(
                  key: productSellingPriceKey,
                  controller: _sellingPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Selling price per piece (₹)',
                    prefixText: '₹ ',
                    border: OutlineInputBorder(),
                  ),
                  validator: _amountValidator,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: productCostPriceKey,
                  controller: _costPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Cost price per piece (optional) (₹)',
                    prefixText: '₹ ',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty
                      ? null
                      : _amountValidator(val),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Text(
                  'Stock is stored in pieces.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else if (_baseUnit == BaseUnit.gram) ...[
                Text(
                  'Usually sold in',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in const [
                      '100 g',
                      '250 g',
                      '500 g',
                      '1 kg',
                      'Custom',
                    ])
                      ChoiceChip(
                        key: ValueKey('weight-preset-$preset'),
                        label: Text(preset),
                        selected: _selectedWeightPreset == preset,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _selectedWeightPreset = preset);
                          }
                        },
                      ),
                  ],
                ),
                if (_selectedWeightPreset == 'Custom') ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const ValueKey('custom-weight-amount'),
                          controller: _customWeightAmount,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Quantity amount',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: _customWeightUnit,
                        items: const [
                          DropdownMenuItem(value: 'kg', child: Text('kg')),
                          DropdownMenuItem(value: 'g', child: Text('g')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _customWeightUnit = val);
                          }
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  key: productSellingPriceKey,
                  controller: _sellingPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Selling price for $_primaryAmountDisplay (₹)',
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                  ),
                  validator: _amountValidator,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: productCostPriceKey,
                  controller: _costPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText:
                        'Cost price for $_primaryAmountDisplay (optional) (₹)',
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty
                      ? null
                      : _amountValidator(val),
                  onChanged: (_) => setState(() {}),
                ),
                if (_isRegularSaleValid) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Customers enter quantity in $_stockFriendlyUnit · ₹${_sellingPrice.text.trim()} per $_primaryAmountDisplay · stock stored in grams',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ] else if (_baseUnit == BaseUnit.millilitre) ...[
                Text(
                  'Usually sold in',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in const [
                      '100 ml',
                      '250 ml',
                      '500 ml',
                      '1 litre',
                      'Custom',
                    ])
                      ChoiceChip(
                        key: ValueKey('volume-preset-$preset'),
                        label: Text(preset),
                        selected: _selectedVolumePreset == preset,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _selectedVolumePreset = preset);
                          }
                        },
                      ),
                  ],
                ),
                if (_selectedVolumePreset == 'Custom') ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const ValueKey('custom-volume-amount'),
                          controller: _customVolumeAmount,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Quantity amount',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: _customVolumeUnit,
                        items: const [
                          DropdownMenuItem(
                            value: 'litre',
                            child: Text('litre'),
                          ),
                          DropdownMenuItem(value: 'ml', child: Text('ml')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _customVolumeUnit = val);
                          }
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  key: productSellingPriceKey,
                  controller: _sellingPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Selling price for $_primaryAmountDisplay (₹)',
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                  ),
                  validator: _amountValidator,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: productCostPriceKey,
                  controller: _costPrice,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText:
                        'Cost price for $_primaryAmountDisplay (optional) (₹)',
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty
                      ? null
                      : _amountValidator(val),
                  onChanged: (_) => setState(() {}),
                ),
                if (_isRegularSaleValid) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Customers enter quantity in $_stockFriendlyUnit · ₹${_sellingPrice.text.trim()} per $_primaryAmountDisplay · stock stored in millilitres',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 24),
              Text(
                'STOCK',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
              const SizedBox(height: 12),
              if (widget.product == null) ...[
                TextFormField(
                  key: productOpeningStockKey,
                  controller: _openingStock,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Opening stock',
                    suffixText: ' $_stockFriendlyUnit',
                    border: const OutlineInputBorder(),
                  ),
                  validator: _nonNegativeNumberValidator,
                ),
                const SizedBox(height: 12),
              ] else ...[
                Text(
                  'Current stock: ${_currentProduct!.stockBaseQuantity} ${_unitPlural(_baseUnit)} (recorded in inventory ledger)',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                key: const ValueKey('product-low-stock'),
                controller: _lowStock,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Low-stock alert (optional)',
                  suffixText: ' $_stockFriendlyUnit',
                  border: const OutlineInputBorder(),
                ),
                validator: (val) => val == null || val.trim().isEmpty
                    ? null
                    : _nonNegativeNumberValidator(val),
              ),
              const SizedBox(height: 24),
              Text(
                'PACK SIZES & OTHER OPTIONS',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
              const SizedBox(height: 4),
              Text(
                'Optional. Add a packet, bag, sack, carton, or another quantity with its own price.',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (_additionalOptions.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('add-selling-option'),
                    onPressed: () => _openSellingOptionSheet(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add pack size or another option'),
                  ),
                )
              else ...[
                for (
                  var index = 0;
                  index < _additionalOptions.length;
                  index++
                ) ...[
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _additionalOptions[index].label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _additionalOptions[index].containsDisplay,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹${_additionalOptions[index].price}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            key: ValueKey('edit-option-$index'),
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _openSellingOptionSheet(
                              existing: _additionalOptions[index],
                              index: index,
                            ),
                          ),
                          IconButton(
                            key: ValueKey('remove-option-$index'),
                            tooltip: 'Remove',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(
                              () => _additionalOptions.removeAt(index),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('add-another-selling-option'),
                    onPressed: () => _openSellingOptionSheet(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add another option'),
                  ),
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                key: saveProductKey,
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 8),
                          Text('Saving…'),
                        ],
                      )
                    : const Text('Save product'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? _amountValidator(String? value) {
  if (value == null || !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value.trim())) {
    return 'Enter a non-negative amount';
  }
  return null;
}

String? _nonNegativeNumberValidator(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Enter a non-negative number';
  }
  final parsed = double.tryParse(value.trim());
  if (parsed == null || parsed < 0) {
    return 'Enter a non-negative number';
  }
  return null;
}

String? _positiveNumberValidator(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'Enter a positive number';
  }
  final parsed = double.tryParse(value.trim());
  if (parsed == null || parsed <= 0) {
    return 'Enter a positive number';
  }
  return null;
}

String _formatPaise(int paise) {
  if (paise % 100 == 0) {
    return (paise ~/ 100).toString();
  }
  return (paise / 100).toStringAsFixed(2);
}

String _contextualExplanation(BaseUnit unit) {
  return switch (unit) {
    BaseUnit.piece =>
      'Stock will be stored in pieces. You can sell it by piece or in packs.',
    BaseUnit.gram => 'Stock will be stored in grams. You can sell it in grams, kilograms or packs.',
    BaseUnit.millilitre => 'Stock will be stored in millilitres. You can sell it in millilitres, litres or packs.',
  };
}

String _methodName(BaseUnit unit) {
  return switch (unit) {
    BaseUnit.piece => 'piece',
    BaseUnit.gram => 'weight',
    BaseUnit.millilitre => 'volume',
  };
}

String _unitPlural(BaseUnit unit) {
  return switch (unit) {
    BaseUnit.piece => 'pieces',
    BaseUnit.gram => 'grams',
    BaseUnit.millilitre => 'millilitres',
  };
}

String _formatContainsDisplay(int baseUnits, BaseUnit unit) {
  switch (unit) {
    case BaseUnit.piece:
      return 'Contains $baseUnits ${baseUnits == 1 ? 'piece' : 'pieces'}';
    case BaseUnit.gram:
      if (baseUnits >= 1000 && baseUnits % 1000 == 0) {
        return 'Contains ${baseUnits ~/ 1000} kg';
      }
      return 'Contains $baseUnits g';
    case BaseUnit.millilitre:
      if (baseUnits >= 1000 && baseUnits % 1000 == 0) {
        return 'Contains ${baseUnits ~/ 1000} litre';
      }
      return 'Contains $baseUnits ml';
  }
}
