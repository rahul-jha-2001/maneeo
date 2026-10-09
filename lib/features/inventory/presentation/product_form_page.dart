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
  final List<_OptionControllers> _options = [_OptionControllers.piece()];
  BaseUnit _baseUnit = BaseUnit.piece;
  String? _selectedImagePath;
  String? _error;
  var _saving = false;
  String? _idempotencyKey;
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
    _attachInputListeners();
  }

  void _attachInputListeners() {
    _name.addListener(_onInputChanged);
    _barcode.addListener(_onInputChanged);
    _category.addListener(_onInputChanged);
    _costPrice.addListener(_onInputChanged);
    _sellingPrice.addListener(_onInputChanged);
    _openingStock.addListener(_onInputChanged);
    _lowStock.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (_idempotencyKey != null) {
      _idempotencyKey = null;
      _submittedPayloadSignature = null;
    }
  }

  String _computePayloadSignature() {
    final optionsSig = _options
        .map(
          (o) =>
              '${o.label.text}:${o.conversion.text}:${o.price.text}:${o.pricedQuantity.text}',
        )
        .join(';');
    return '${_name.text.trim()}|${_barcode.text.trim()}|${_category.text.trim()}|'
        '${_costPrice.text.trim()}|${_sellingPrice.text.trim()}|${_openingStock.text.trim()}|'
        '${_lowStock.text.trim()}|${_baseUnit.name}|${_selectedImagePath ?? ''}|$optionsSig';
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
    _openingStock.text = product.stockBaseQuantity.toString();
    _lowStock.text = product.lowStockThresholdBaseQuantity?.toString() ?? '';
    _baseUnit = product.baseUnit;
    _selectedImagePath = product.imagePath;
    if (product.sellingOptions.isNotEmpty) {
      for (final option in _options) {
        option.dispose();
      }
      _options
        ..clear()
        ..addAll(
          product.sellingOptions.map(
            (option) => _OptionControllers(
              label: option.label,
              conversion: option.baseUnitsPerInputUnit.toString(),
              pricedQuantity: option.pricedBaseQuantity.toString(),
              price: _formatPaise(option.pricePaise),
            ),
          ),
        );
    }
  }

  @override
  void dispose() {
    _name.removeListener(_onInputChanged);
    _barcode.removeListener(_onInputChanged);
    _category.removeListener(_onInputChanged);
    _costPrice.removeListener(_onInputChanged);
    _sellingPrice.removeListener(_onInputChanged);
    _openingStock.removeListener(_onInputChanged);
    _lowStock.removeListener(_onInputChanged);
    _name.dispose();
    _barcode.dispose();
    _category.dispose();
    _costPrice.dispose();
    _sellingPrice.dispose();
    _openingStock.dispose();
    _lowStock.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ref.read(productPhotoPickerProvider);
    if (picker == null) return;
    try {
      final selected = await picker();
      if (selected != null && mounted) {
        setState(() {
          _selectedImagePath = selected;
          _idempotencyKey = null; // Input changed, reset key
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
    final currentSig = _computePayloadSignature();
    if (_submittedPayloadSignature != currentSig) {
      _idempotencyKey = const Uuid().v4();
      _submittedPayloadSignature = currentSig;
    }
    final key = _idempotencyKey!;
    try {
      final input = ProductFormInput(
        name: _name.text,
        barcode: _barcode.text,
        category: _category.text,
        costPrice: _costPrice.text,
        defaultSellingPrice: _sellingPrice.text,
        baseUnit: _baseUnit,
        openingStock: _openingStock.text,
        lowStockThreshold: _lowStock.text,
        selectedImagePath: _selectedImagePath,
        sellingOptions: [
          for (var index = 0; index < _options.length; index++)
            SellingOptionInput(
              label: _options[index].label.text,
              baseUnitsPerInputUnit: _options[index].conversion.text,
              price: index == 0
                  ? _sellingPrice.text
                  : _options[index].price.text,
              pricedBaseQuantity: _options[index].pricedQuantity.text,
            ),
        ],
      );
      if (_currentProduct case final existing?) {
        await ref
            .read(inventoryControllerProvider)
            .updateProduct(
              existing: existing,
              input: input,
              idempotencyKey: key,
            );
      } else {
        await ref
            .read(inventoryControllerProvider)
            .createProduct(input, idempotencyKey: key);
      }
      _idempotencyKey = null;
      _submittedPayloadSignature = null;
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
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
      // Retain _idempotencyKey for uncertain failure retry
      if (mounted) setState(() => _error = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _error = 'Could not save product: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'Add product' : 'Edit product'),
        actions: [
          if (_currentProduct != null)
            IconButton(
              key: const ValueKey('product-stock-history'),
              icon: const Icon(Icons.history),
              tooltip: 'Stock history',
              onPressed: () => showStockLedgerSheet(
                context: context,
                product: _currentProduct!,
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: productCostPriceKey,
                      controller: _costPrice,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Cost price (₹)',
                        border: OutlineInputBorder(),
                      ),
                      validator: _amountValidator,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: productSellingPriceKey,
                      controller: _sellingPrice,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Selling price (₹)',
                        border: OutlineInputBorder(),
                      ),
                      validator: _amountValidator,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<BaseUnit>(
                key: productBaseUnitKey,
                initialValue: _baseUnit,
                decoration: const InputDecoration(
                  labelText: 'Stock base unit',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final unit in BaseUnit.values)
                    DropdownMenuItem(
                      value: unit,
                      child: Text(_unitLabel(unit)),
                    ),
                ],
                onChanged: (unit) {
                  if (unit == null) return;
                  setState(() {
                    final oldDefault = _unitLabel(_baseUnit).toLowerCase();
                    _baseUnit = unit;
                    if (_options.first.label.text == oldDefault) {
                      _options.first.label.text = _unitLabel(unit)
                          .toLowerCase();
                    }
                  });
                },
              ),
              if (widget.product == null) ...[
                TextFormField(
                  key: productOpeningStockKey,
                  controller: _openingStock,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Opening stock in base units',
                    border: OutlineInputBorder(),
                  ),
                  validator: _wholeNumberValidator,
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _lowStock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Low-stock threshold (optional)',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? null
                    : _wholeNumberValidator(value),
              ),
              const SizedBox(height: 20),
              Text(
                'Selling options',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (var index = 0; index < _options.length; index++)
                _SellingOptionFields(
                  index: index,
                  controllers: _options[index],
                  useDefaultPrice: index == 0,
                  onRemove: index == 0
                      ? null
                      : () => setState(() {
                          _options.removeAt(index).dispose();
                        }),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(
                    () => _options.add(_OptionControllers.additional()),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Add selling option'),
                ),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 8),
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: saveProductKey,
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save product'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SellingOptionFields extends StatelessWidget {
  const _SellingOptionFields({
    required this.index,
    required this.controllers,
    required this.useDefaultPrice,
    required this.onRemove,
  });

  final int index;
  final _OptionControllers controllers;
  final bool useDefaultPrice;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('option-label-$index'),
                    controller: controllers.label,
                    decoration: const InputDecoration(labelText: 'Label'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Label is required'
                        : null,
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    onPressed: onRemove,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            TextFormField(
              key: ValueKey('option-conversion-$index'),
              controller: controllers.conversion,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Base units per entered unit',
              ),
              validator: _positiveWholeNumberValidator,
            ),
            TextFormField(
              key: ValueKey('option-priced-quantity-$index'),
              controller: controllers.pricedQuantity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Base quantity covered by price',
              ),
              validator: _positiveWholeNumberValidator,
            ),
            if (!useDefaultPrice)
              TextFormField(
                controller: controllers.price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Option price (₹)',
                ),
                validator: _amountValidator,
              ),
          ],
        ),
      ),
    );
  }
}

class _OptionControllers {
  _OptionControllers({
    required String label,
    required String conversion,
    required String pricedQuantity,
    String price = '',
  }) : label = TextEditingController(text: label),
       conversion = TextEditingController(text: conversion),
       pricedQuantity = TextEditingController(text: pricedQuantity),
       price = TextEditingController(text: price);

  factory _OptionControllers.piece() =>
      _OptionControllers(label: 'piece', conversion: '1', pricedQuantity: '1');

  factory _OptionControllers.additional() =>
      _OptionControllers(label: '', conversion: '1', pricedQuantity: '1');

  final TextEditingController label;
  final TextEditingController conversion;
  final TextEditingController pricedQuantity;
  final TextEditingController price;

  void dispose() {
    label.dispose();
    conversion.dispose();
    pricedQuantity.dispose();
    price.dispose();
  }
}

String? _amountValidator(String? value) {
  if (value == null || !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value.trim())) {
    return 'Enter a non-negative amount';
  }
  return null;
}

String? _wholeNumberValidator(String? value) {
  final parsed = int.tryParse(value?.trim() ?? '');
  return parsed == null || parsed < 0
      ? 'Enter a non-negative whole number'
      : null;
}

String? _positiveWholeNumberValidator(String? value) {
  final parsed = int.tryParse(value?.trim() ?? '');
  return parsed == null || parsed <= 0 ? 'Enter a positive whole number' : null;
}

String _formatPaise(int paise) {
  if (paise % 100 == 0) {
    return (paise ~/ 100).toString();
  }
  return (paise / 100).toStringAsFixed(2);
}

String _unitLabel(BaseUnit unit) {
  return switch (unit) {
    BaseUnit.piece => 'Piece',
    BaseUnit.gram => 'Gram',
    BaseUnit.millilitre => 'Millilitre',
  };
}
