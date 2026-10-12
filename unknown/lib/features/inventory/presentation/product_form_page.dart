import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/application/product_form_mapper.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/barcode_capture_page.dart';
import 'package:unknown/features/inventory/presentation/product_form/fixed_pack_sheet.dart';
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

  Future<String?> _scanPackBarcode() async {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const BarcodeCapturePage(title: 'Scan pack barcode'),
      ),
    );
  }

  Future<void> _openSellingOptionSheet({int? index}) async {
    final existing = (index != null && index < _formState.activePacks.length)
        ? _formState.activePacks[index]
        : null;

    final result = await showFixedPackSheet(
      context: context,
      baseUnit: _formState.baseUnit,
      activePacks: _formState.activePacks,
      existing: existing,
      scanBarcode: _scanPackBarcode,
    );

    if (result != null && mounted) {
      final activePacks = List<PackEntry>.from(_formState.activePacks);
      if (index != null && index < activePacks.length) {
        activePacks[index] = result;
      } else {
        activePacks.add(result);
      }
      setState(() {
        _formState = _formState.copyWith(activePacks: activePacks);
      });
    }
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
                  });
                },
              ),
      ),
    );
  }
}

String _formatPaise(int paise) {
  if (paise % 100 == 0) {
    return (paise ~/ 100).toString();
  }
  return (paise / 100).toStringAsFixed(2);
}
