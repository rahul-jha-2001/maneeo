import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/application/product_form_mapper.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_identity_step.dart';
import 'package:unknown/features/inventory/presentation/product_form/ways_to_sell_step.dart';
import 'package:unknown/features/inventory/presentation/stock_ledger_sheet.dart';
import 'package:uuid/uuid.dart';

const productNameKey = ValueKey('product-name');
const productBarcodeKey = ValueKey('product-barcode');
const productCategoryKey = ValueKey('product-category');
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
  const ProductFormPage({
    this.initialBarcode,
    this.product,
    this.suggestion,
    super.key,
  });

  final String? initialBarcode;
  final Product? product;
  final CatalogSuggestion? suggestion;

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  int _currentStep = 0;
  late ProductFormState _formState;
  final _name = TextEditingController();
  late final TextEditingController _barcode;
  final _category = TextEditingController();
  final _costPrice = TextEditingController();
  final _sellingPrice = TextEditingController();
  final _openingStock = TextEditingController(text: '0');
  final _lowStock = TextEditingController();

  BaseUnit _baseUnit = BaseUnit.piece;

  final List<_AdditionalOptionItem> _additionalOptions = [];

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
      _formState = ProductFormState.fromProduct(_currentProduct!);
      _populateFromProduct(_currentProduct!);
    } else {
      _formState = ProductFormState.blank(
        suggestion: widget.suggestion,
        initialBarcode: widget.initialBarcode,
      );
      _name.text = _formState.name;
      _barcode = TextEditingController(text: _formState.barcode);
      _category.text = _formState.category;
      _baseUnit = _formState.baseUnit;
    }
  }

  void _populateFromProduct(Product product) {
    _currentProduct = product;
    _formState = ProductFormState.fromProduct(product);
    _name.text = product.name;
    _barcode = TextEditingController(
      text: product.barcode ?? widget.initialBarcode,
    );
    _category.text = product.category ?? '';
    _costPrice.text = _formatPaise(product.costPricePaise);
    _sellingPrice.text = _formatPaise(product.defaultSellingPricePaise);
    _baseUnit = product.baseUnit;
    if (product.sellingOptions.isNotEmpty) {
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
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ref.read(productPhotoPickerProvider);
    if (picker == null) return;
    try {
      final selected = await picker();
      if (selected != null && mounted) {
        setState(() {
          _formState = _formState.copyWith(selectedImagePath: selected);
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
    setState(() {
      _saving = true;
      _error = null;
    });

    final ProductFormInput input;
    try {
      input = productFormStateToInput(_formState);
    } on ValidationException catch (e) {
      setState(() {
        _saving = false;
        _error = e.message;
      });
      return;
    }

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
                          final QuantityUnit packUnit = switch (selectedUnit) {
                            'kg' => QuantityUnit.kilogram,
                            'g' => QuantityUnit.gram,
                            'litre' => QuantityUnit.litre,
                            'ml' => QuantityUnit.millilitre,
                            _ => QuantityUnit.item,
                          };
                          final packEntry = PackEntry(
                            id: existing?.id,
                            name: nameController.text.trim(),
                            contains: QuantityEntry(
                              amount: amountController.text.trim(),
                              unit: packUnit,
                            ),
                            price: priceController.text.trim(),
                            barcode: null,
                            isActive: true,
                          );
                          setState(() {
                            if (index != null &&
                                index < _additionalOptions.length) {
                              _additionalOptions[index] = item;
                            } else {
                              _additionalOptions.add(item);
                            }
                            final activePacks =
                                List<PackEntry>.from(_formState.activePacks);
                            if (index != null && index < activePacks.length) {
                              activePacks[index] = packEntry;
                            } else {
                              activePacks.add(packEntry);
                            }
                            _formState =
                                _formState.copyWith(activePacks: activePacks);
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
    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentStep == 1) {
          setState(() => _currentStep = 0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _currentStep == 1
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Back to product details',
                  onPressed: () => setState(() => _currentStep = 0),
                )
              : null,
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
        body: _currentStep == 0
            ? SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error case final error?) ...[
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    ProductIdentityStep(
                      state: _formState,
                      isExistingProduct: widget.product != null,
                      suggestion: widget.suggestion,
                      onStateChanged: (s) {
                        setState(() {
                          _formState = s;
                          _name.text = s.name;
                          _barcode.text = s.barcode;
                          _category.text = s.category;
                          if (_baseUnit != s.baseUnit) {
                            _baseUnit = s.baseUnit;
                            _additionalOptions.clear();
                          }
                        });
                      },
                      onContinue: () {
                        setState(() => _currentStep = 1);
                      },
                      onPickPhoto: _pickPhoto,
                    ),
                  ],
                ),
              )
            : WaysToSellStep(
                state: _formState,
                errorMessage: _error,
                onChanged: (next) {
                  setState(() => _formState = next);
                },
                onSave: _save,
                isSaving: _saving,
                isExistingProduct: _currentProduct != null,
                onAddPack: () => _openSellingOptionSheet(),
                onEditPack: (index) =>
                    _openSellingOptionSheet(index: index),
                onRemovePack: (index) {
                  setState(() {
                    final packs =
                        List<PackEntry>.from(_formState.activePacks)
                          ..removeAt(index);
                    _formState = _formState.copyWith(activePacks: packs);
                    if (index < _additionalOptions.length) {
                      _additionalOptions.removeAt(index);
                    }
                  });
                },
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
