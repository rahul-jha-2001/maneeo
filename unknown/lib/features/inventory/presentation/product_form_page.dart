import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/application/product_form_mapper.dart';
import 'package:unknown/features/inventory/application/product_photos_controller.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/barcode_capture_page.dart';
import 'package:unknown/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:unknown/features/inventory/presentation/product_form/change_barcode_dialog.dart';
import 'package:unknown/features/inventory/presentation/product_form/fixed_pack_sheet.dart';
import 'package:unknown/features/inventory/presentation/product_form/post_save_stock_sheet.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_delete_dialog.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_identity_step.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_lifecycle_dialogs.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_photos_section.dart';
import 'package:unknown/features/inventory/presentation/product_form/ways_to_sell_step.dart';
import 'package:unknown/features/inventory/presentation/stock_ledger_sheet.dart';
import 'package:uuid/uuid.dart';

const productNameKey = ValueKey('product-name'),
    productBarcodeKey = ValueKey('product-barcode'),
    productCategoryKey = ValueKey('product-category'),
    productCostPriceKey = ValueKey('product-cost-price'),
    productHsnCodeKey = ValueKey('product-hsn-code'),
    productSellingPriceKey = ValueKey('product-selling-price'),
    productBaseUnitKey = ValueKey('product-base-unit'),
    pickProductPhotoKey = ValueKey('pick-product-photo'),
    saveProductKey = ValueKey('save-product');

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

  /// The values the form opened with (or last matched the server). Leaving
  /// with anything different asks before discarding.
  late ProductFormState _baselineState;
  String? _error,
      _idempotencyKey,
      _deleteIdempotencyKey,
      _submittedPayloadSignature;
  var _saving = false;

  /// Idempotency keys for in-flight barcode changes, so an uncertain network
  /// result is retried with the same key.
  final Map<String, String> _barcodeChangeKeys = {};
  Product? _currentProduct;
  Product? _latestConflictProduct;
  late final ProductPhotosController _photos;
  String? _productBarcodeError;

  /// A product this form just created whose photos did not all upload. The
  /// form stays open on it so they can be retried; the usual post-save step
  /// runs once they are all up or the user leaves.
  Product? _createdAwaitingPhotos;
  var _finishingCreate = false;

  @override
  void initState() {
    super.initState();
    _currentProduct = widget.product;
    _formState = _currentProduct != null
        ? ProductFormState.fromProduct(_currentProduct!)
        : ProductFormState.blank(
            suggestion: widget.suggestion,
            initialBarcode: widget.initialBarcode,
          );
    _baselineState = _formState;
    _photos = ref.read(productPhotosControllerFactoryProvider)(
      _currentProduct?.id,
    )..addListener(_onPhotosChanged);
    if (_currentProduct != null) unawaited(_photos.load());
  }

  @override
  void dispose() {
    _photos
      ..removeListener(_onPhotosChanged)
      ..dispose();
    super.dispose();
  }

  /// Pending photos decide whether leaving asks first, so rebuild on change.
  void _onPhotosChanged() {
    if (!mounted) return;
    setState(() {});
    final created = _createdAwaitingPhotos;
    final settled = _photos.slots.every(
      (s) => s.status == PhotoSlotStatus.uploaded,
    );
    if (created != null && settled) {
      // Not from inside the controller's notify: finish on the next frame.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_finishCreatedProduct()),
      );
    }
  }

  bool get _hasUnsavedChanges =>
      !_formState.hasSameValuesAs(_baselineState) ||
      _photos.slots.any(
        (s) =>
            s.status == PhotoSlotStatus.pending ||
            s.status == PhotoSlotStatus.failed,
      );

  Future<void> _confirmDiscard() async {
    final discard = await showDiscardProductChangesDialog(context: context);
    if (discard != true || !mounted) return;
    if (_createdAwaitingPhotos != null) {
      await _finishCreatedProduct();
    } else {
      Navigator.of(context).pop();
    }
  }

  /// The usual end of creating a product: offer to add stock, then close.
  Future<void> _finishCreatedProduct() async {
    final created = _createdAwaitingPhotos;
    if (created == null || _finishingCreate || !mounted) return;
    _finishingCreate = true;
    _createdAwaitingPhotos = null;
    if (!Navigator.of(context).canPop()) return;
    final res = await showPostSaveStockSheet(
      context: context,
      product: created,
    );
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(res);
    }
  }

  void _clearIdempotency() {
    _idempotencyKey = null;
    _submittedPayloadSignature = null;
  }

  Future<void> _pickPhoto() async {
    final picker = ref.read(productPhotoPickerProvider);
    if (picker == null) return;
    try {
      final selected = await picker();
      if (selected != null && mounted) {
        setState(
          () => _formState = _formState.copyWith(selectedImagePath: selected),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.inventoryPhotoSelectFailed(error.toString()),
              ),
            ),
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
        // Photos never block the save: failures stay as retryable slots.
        await _photos.uploadPending(savedProduct.id);
      }
      _clearIdempotency();
      if (!mounted) return;
      setState(() => _saving = false);
      if (_currentProduct == null && _photos.hasFailures) {
        // Keep the failed photos retryable: stay open on the saved product,
        // exactly as when editing it.
        setState(() {
          _currentProduct = savedProduct;
          _formState = ProductFormState.fromProduct(savedProduct);
          _baselineState = _formState;
          _createdAwaitingPhotos = savedProduct;
          _currentStep = 0;
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(context.l10n.inventoryProductSavedPhotosFailed),
            ),
          );
        return;
      }
      if (!Navigator.of(context).canPop()) return;
      if (_currentProduct != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(context.l10n.inventoryProductSavedSnack)),
          );
        Navigator.of(context).pop(savedProduct);
      } else {
        final res = await showPostSaveStockSheet(
          context: context,
          product: savedProduct,
        );
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop(res);
        }
      }
    } on DuplicateBarcodeException catch (error) {
      _clearIdempotency();
      if (mounted) {
        final b = (error.details?['barcode'] as String?)?.trim();
        final isPack = b != null && b.isNotEmpty
            ? (_formState.activePacks.any((p) => p.barcode?.trim() == b) ||
                  _formState.defaultPack?.barcode?.trim() == b)
            : error.details?['selling_option_id'] != null ||
                  error.details?['option_id'] != null ||
                  error.details?['field'] == 'pack_barcode';
        setState(() {
          _currentStep = isPack ? 1 : 0;
          _error = isPack ? userMessageFor(context.l10n, error) : null;
          _productBarcodeError = isPack
              ? null
              : userMessageFor(context.l10n, error);
        });
      }
    } on BaseUnitLockedException catch (error) {
      _clearIdempotency();
      final latest = await _refreshCurrentProduct();
      if (latest != null) {
        _formState = _formState.copyWith(baseUnit: latest.baseUnit);
      }
      if (mounted) {
        setState(() {
          _currentStep = 0;
          _error = userMessageFor(context.l10n, error);
        });
      }
    } on VersionConflictException {
      _clearIdempotency();
      final latest = await _refreshCurrentProduct();
      if (mounted) {
        setState(() {
          _latestConflictProduct = latest;
          _error = context.l10n.inventoryFormVersionConflict;
        });
      }
    } on ValidationException catch (error) {
      _clearIdempotency();
      if (mounted) {
        setState(() => _error = userMessageFor(context.l10n, error));
      }
    } on PermissionDeniedException catch (error) {
      _clearIdempotency();
      if (mounted) {
        setState(() => _error = userMessageFor(context.l10n, error));
      }
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _error = userMessageFor(context.l10n, error));
      }
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = context.l10n.inventorySaveFailed(error.toString()),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<Product?> _refreshCurrentProduct() async {
    final prod = _currentProduct;
    if (prod == null) return null;
    try {
      final latest = await ref.read(productRepositoryProvider).getById(prod.id);
      if (latest != null) _currentProduct = latest;
      return latest;
    } catch (_) {
      return null;
    }
  }

  Future<void> _performDeactivate(Product product) async {
    final key = _deleteIdempotencyKey ??= const Uuid().v4();
    setState(() => _saving = true);
    final error = await executeProductDeactivation(
      controller: ref.read(inventoryControllerProvider),
      product: product,
      idempotencyKey: key,
      l10n: context.l10n,
    );
    if (!mounted) return;
    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.inventoryNowInactive(product.name)),
        ),
      );
      Navigator.of(context).pop();
    } else {
      setState(() {
        _error = error;
        _saving = false;
      });
    }
  }

  Future<void> _confirmDeactivate() async {
    final product = _currentProduct;
    if (product == null) return;

    final choice = await showProductRemovalDialog(
      context: context,
      productName: product.name,
    );
    if (choice == null || choice == ProductRemovalChoice.cancel || !mounted) {
      return;
    }

    if (choice == ProductRemovalChoice.deactivate) {
      await _performDeactivate(product);
      return;
    }

    if (choice == ProductRemovalChoice.deletePermanently) {
      final confirmed = await showPermanentDeleteConfirmDialog(
        context: context,
        productName: product.name,
      );
      if (confirmed != true || !mounted) return;

      final key = _deleteIdempotencyKey ??= const Uuid().v4();
      setState(() => _saving = true);
      try {
        await ref
            .read(inventoryControllerProvider)
            .permanentlyDeleteUnusedProduct(product, idempotencyKey: key);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.inventoryDeletedPermanently(product.name),
            ),
          ),
        );
        Navigator.of(context).pop();
      } on ProductNotDeletableException catch (e) {
        if (!mounted) return;
        setState(() {
          _error = userMessageFor(context.l10n, e);
          _saving = false;
        });
        final wantDeactivate = await showCannotDeleteProductDialog(
          context: context,
          productName: product.name,
          reasons: e.reasons,
        );
        if (wantDeactivate == true && mounted) {
          await _performDeactivate(product);
        }
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _error = context.l10n.inventoryDeleteFailed(error.toString());
          _saving = false;
        });
      }
    }
  }

  Future<String?> _scanPackBarcode() => Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) =>
          BarcodeCapturePage(title: context.l10n.inventoryScanPackBarcodeTitle),
    ),
  );

  Future<void> _openSellingOptionSheet({int? index}) async {
    final existing = (index != null && index < _formState.activePacks.length)
        ? _formState.activePacks[index]
        : null;

    final result = await showFixedPackSheet(
      context: context,
      baseUnit: _formState.baseUnit,
      activePacks: _formState.activePacks,
      reservedBarcodes: {
        if (_formState.barcode.trim().isNotEmpty) _formState.barcode.trim(),
        if (_formState.defaultPack?.barcode?.trim() case final barcode?
            when barcode.isNotEmpty)
          barcode,
      },
      existing: existing,
      scanBarcode: _scanPackBarcode,
      changeBarcode: _changePackBarcode,
    );

    if (result != null && mounted) {
      final active = List<PackEntry>.from(_formState.activePacks);
      if (index != null && index < active.length) {
        active[index] = result;
      } else {
        active.add(result);
      }
      setState(() => _formState = _formState.copyWith(activePacks: active));
    }
  }

  Future<void> _changeProductBarcode() async {
    final product = _currentProduct;
    final current = product?.barcode;
    if (product == null || current == null || current.isEmpty) return;
    final updated = await _runBarcodeChange(
      product: product,
      subject: product.name,
      current: current,
    );
    if (updated != null && mounted) {
      setState(() {
        final barcode = updated.barcode ?? '';
        _formState = _formState.copyWith(barcode: barcode);
        // Already saved on the server, so it is not an unsaved edit.
        _baselineState = _baselineState.copyWith(barcode: barcode);
      });
    }
  }

  /// Returns the pack's new code ('' when removed), or null when unchanged.
  Future<String?> _changePackBarcode(PackEntry pack) async {
    final product = _currentProduct;
    final id = pack.id;
    final current = pack.barcode;
    if (product == null || id == null || current == null || current.isEmpty) {
      return null;
    }
    final updated = await _runBarcodeChange(
      product: product,
      subject: pack.name,
      current: current,
      sellingOptionId: id,
    );
    if (updated == null) return null;
    final saved = updated.allSellingOptions
        .where((option) => option.id == id)
        .firstOrNull
        ?.barcode;
    if (mounted) {
      // Keep the unsaved form in step with what the server now holds, so a
      // later save resends the saved code rather than the old one.
      setState(() {
        List<PackEntry> withSaved(List<PackEntry> packs) => [
          for (final p in packs) p.id == id ? p.copyWith(barcode: saved) : p,
        ];
        _formState = _formState.copyWith(
          activePacks: withSaved(_formState.activePacks),
        );
        // Already saved on the server, so it is not an unsaved edit.
        _baselineState = _baselineState.copyWith(
          activePacks: withSaved(_baselineState.activePacks),
        );
      });
    }
    return saved ?? '';
  }

  Future<Product?> _runBarcodeChange({
    required Product product,
    required String subject,
    required String current,
    String? sellingOptionId,
  }) async {
    final choice = await showChangeBarcodeDialog(
      context: context,
      subjectName: subject,
      currentCode: current,
      scanBarcode: _scanPackBarcode,
    );
    if (choice == null || !mounted) return null;

    final identity =
        '${product.id}:${product.version}:${sellingOptionId ?? ''}:'
        '${choice.code ?? ''}';
    final key = _barcodeChangeKeys.putIfAbsent(
      identity,
      () => const Uuid().v4(),
    );
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    void say(String message) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

    try {
      final updated = await ref
          .read(inventoryControllerProvider)
          .changeBarcode(
            product,
            sellingOptionId: sellingOptionId,
            code: choice.code,
            idempotencyKey: key,
          );
      _barcodeChangeKeys.remove(identity);
      if (mounted) setState(() => _currentProduct = updated);
      say(
        choice.code == null
            ? l10n.inventoryBarcodeRemoved
            : l10n.inventoryBarcodeChanged,
      );
      return updated;
    } on NetworkUnavailableException catch (error) {
      // Uncertain: keep the key so retrying cannot apply the change twice.
      say(userMessageFor(l10n, error));
    } on VersionConflictException {
      _barcodeChangeKeys.remove(identity);
      say(l10n.inventoryChangedSinceOpened);
    } on AppException catch (error) {
      _barcodeChangeKeys.remove(identity);
      say(userMessageFor(l10n, error));
    } catch (error) {
      _barcodeChangeKeys.remove(identity);
      say(l10n.inventoryBarcodeChangeFailed(error.toString()));
    }
    return null;
  }

  /// Turns an inactive pack back on. It keeps its id and barcode.
  /// Stops selling the default way to sell. The next active one takes over,
  /// and the stopped one stays on the product with its type and pricing intact.
  void _handleSwitchOffDefault() {
    final before = _formState;
    final next = before.switchDefaultOff();
    if (next == null) return;
    final name =
        before.defaultOptionSummary(context.l10n)?.label ??
        context.l10n.inventoryThisOption;
    setState(() => _formState = next);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.inventoryStoppedSelling(name)),
          duration: const Duration(seconds: 1),
        ),
      );
  }

  void _handleRestorePack(int index) {
    if (index < 0 || index >= _formState.retiredPacks.length) return;
    final pack = _formState.retiredPacks[index];
    final retired = List<PackEntry>.from(_formState.retiredPacks)
      ..removeAt(index);
    final active = [..._formState.activePacks, pack.copyWith(isActive: true)];
    setState(
      () => _formState = _formState.copyWith(
        activePacks: active,
        retiredPacks: retired,
      ),
    );
  }

  void _handleRemovePack(int index) {
    final pack = _formState.activePacks[index];
    final active = List<PackEntry>.from(_formState.activePacks)
      ..removeAt(index);
    if (pack.id != null) {
      final retired = [
        ..._formState.retiredPacks,
        pack.copyWith(isActive: false),
      ];
      setState(
        () => _formState = _formState.copyWith(
          activePacks: active,
          retiredPacks: retired,
        ),
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(context.l10n.inventoryStoppedSelling(pack.name)),
            duration: const Duration(seconds: 1),
          ),
        );
    } else {
      setState(() => _formState = _formState.copyWith(activePacks: active));
    }
  }

  Widget _buildVersionConflictCard(Product latest) {
    final wholeRupees = latest.defaultSellingPricePaise ~/ 100;
    final paise = latest.defaultSellingPricePaise % 100;
    final formattedPrice = '$wholeRupees.${paise.toString().padLeft(2, '0')}';
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.inventoryLatestSaved,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.inventoryLatestLine(latest.name, '₹$formattedPrice'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _latestConflictProduct = null;
                    _error = null;
                  }),
                  child: Text(context.l10n.inventoryKeepMyEdits),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _formState = ProductFormState.fromProduct(latest);
                    _baselineState = _formState;
                    _latestConflictProduct = null;
                    _error = null;
                    _currentStep = 0;
                  }),
                  child: Text(context.l10n.inventoryLoadLatest),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(sessionControllerProvider);
    final currentStore = sessionState is SessionReady
        ? sessionState.selectedStore
        : null;
    final writesBlocked = watchInventoryWritesBlocked(ref);
    final canWriteCatalog =
        (currentStore?.can('catalog.write') ?? false) && !writesBlocked;
    return PopScope(
      canPop: _currentStep == 0 && !_saving && !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _saving) return;
        if (_currentStep == 1) {
          setState(() => _currentStep = 0);
        } else {
          _confirmDiscard();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _currentStep == 1
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: context.l10n.inventoryBackToDetailsTooltip,
                  onPressed: () => setState(() => _currentStep = 0),
                )
              : null,
          title: Text(
            widget.product == null
                ? context.l10n.inventoryAddProduct
                : context.l10n.inventoryEditProduct,
          ),
          actions: [
            if (_currentProduct != null) ...[
              IconButton(
                key: const ValueKey('product-stock-history'),
                icon: const Icon(Icons.history),
                tooltip: context.l10n.inventoryStockHistoryTooltip,
                onPressed: () => showStockLedgerSheet(
                  context: context,
                  product: _currentProduct!,
                ),
              ),
              IconButton(
                key: const ValueKey('deactivate-product-button'),
                icon: const Icon(Icons.archive_outlined),
                tooltip: context.l10n.inventoryStopCarryingTooltip,
                onPressed: (_saving || writesBlocked)
                    ? null
                    : _confirmDeactivate,
              ),
            ],
          ],
        ),
        body: Column(
          children: [
            _StepHeader(step: _currentStep),
            if (writesBlocked)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: InventoryOfflineNotice(),
              ),
            Expanded(
              child: _currentStep == 0
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_error case final error?) ...[
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                error,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_latestConflictProduct case final latest?) ...[
                            _buildVersionConflictCard(latest),
                            const SizedBox(height: 16),
                          ],
                          ProductIdentityStep(
                            state: _formState,
                            isExistingProduct: _currentProduct != null,
                            savedBarcode: _currentProduct?.barcode,
                            onChangeBarcode: writesBlocked
                                ? null
                                : _changeProductBarcode,
                            currentStockBaseQuantity:
                                _currentProduct?.stockBaseQuantity,
                            suggestion: widget.suggestion,
                            barcodeErrorText: _productBarcodeError,
                            onStateChanged: (s) => setState(() {
                              if (s.barcode != _formState.barcode) {
                                _productBarcodeError = null;
                              }
                              _formState = s;
                            }),
                            onContinue: () => setState(() => _currentStep = 1),
                            onPickPhoto: _pickPhoto,
                            photosSection: ProductPhotosSection(
                              controller: _photos,
                              canWrite: canWriteCatalog,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        if (_latestConflictProduct case final latest?)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: _buildVersionConflictCard(latest),
                          ),
                        Expanded(
                          child: WaysToSellStep(
                            state: _formState,
                            errorMessage: _error,
                            onChanged: (next) =>
                                setState(() => _formState = next),
                            onSave: _save,
                            isSaving: _saving,
                            writesBlocked: writesBlocked,
                            existingProduct: _currentProduct,
                            onAddPack: _openSellingOptionSheet,
                            onEditPack: (index) =>
                                _openSellingOptionSheet(index: index),
                            onRemovePack: _handleRemovePack,
                            onRestorePack: _handleRestorePack,
                            onSwitchOffDefault: _handleSwitchOffDefault,
                            onChangePackBarcode: writesBlocked
                                ? null
                                : _changePackBarcode,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Says where the user is in the two-step form and what the other step is.
class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final caption = step == 0
        ? context.l10n.inventoryStepDetails
        : context.l10n.inventoryStepSelling;

    Widget segment(bool reached) => Expanded(
      child: Container(
        height: 4,
        decoration: BoxDecoration(
          color: reached ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              caption,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Row(
              children: [
                segment(true),
                const SizedBox(width: 6),
                segment(step == 1),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
