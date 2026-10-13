import 'dart:convert';

import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/storage/product_image_store.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

final class SellingOptionInput {
  const SellingOptionInput({
    this.id,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.price,
    required this.pricedBaseQuantity,
    this.kind = SellingOptionKind.fixed,
    this.barcode,
    this.isActive = true,
  });

  final String? id;
  final String label;
  final int baseUnitsPerInputUnit;
  final String price;
  final int pricedBaseQuantity;
  final SellingOptionKind kind;
  final String? barcode;

  /// False for a way to sell the shopkeeper switched off. It stays on the
  /// product with its id and barcode, and is sent so the server never has to
  /// guess from an omission.
  final bool isActive;
}

final class ProductFormInput {
  const ProductFormInput({
    required this.name,
    required this.barcode,
    required this.category,
    required this.costPrice,
    this.costBasisBaseQuantity,
    required this.defaultSellingPrice,
    required this.baseUnit,
    this.lowStockThresholdBaseQuantity,
    required this.sellingOptions,
    this.retiredSellingOptions = const [],
    this.selectedImagePath,
    this.catalogEntryId,
  });

  final String name;
  final String barcode;
  final String category;
  final String costPrice;
  final int? costBasisBaseQuantity;
  final String defaultSellingPrice;
  final BaseUnit baseUnit;
  final int? lowStockThresholdBaseQuantity;
  final List<SellingOptionInput> sellingOptions;
  final List<SellingOptionInput> retiredSellingOptions;
  final String? selectedImagePath;
  final String? catalogEntryId;
}

final class InventoryController {
  InventoryController({
    required this.repository,
    required this.imageStore,
    required this.invalidateProducts,
  });

  final ProductRepository repository;
  final ProductImageStore imageStore;
  final void Function() invalidateProducts;

  String productMutationIdentity({
    required ProductFormInput input,
    Product? existing,
  }) {
    return jsonEncode(<String, Object?>{
      'operation': existing == null ? 'create' : 'update',
      'product_id': existing?.id,
      'name': input.name.trim(),
      'barcode': _optional(input.barcode),
      'category': _optional(input.category),
      'cost_price_paise': _parseCostPaise(input.costPrice),
      'cost_basis_base_quantity': input.costBasisBaseQuantity,
      'default_selling_price_paise': _parsePaise(
        input.defaultSellingPrice,
        'Selling price',
      ),
      'base_unit': input.baseUnit.name,
      'low_stock_threshold_base_quantity': input.lowStockThresholdBaseQuantity,
      'catalog_entry_id': input.catalogEntryId,
      'selling_options': <Object?>[
        for (var index = 0; index < input.sellingOptions.length; index++)
          <String, Object?>{
            'id': input.sellingOptions[index].id,
            'label': input.sellingOptions[index].label.trim(),
            'base_units_per_input_unit':
                input.sellingOptions[index].baseUnitsPerInputUnit,
            'price_paise': _parsePaise(
              index == 0
                  ? input.defaultSellingPrice
                  : input.sellingOptions[index].price,
              'Selling price',
            ),
            'priced_base_quantity':
                input.sellingOptions[index].pricedBaseQuantity,
            'kind': input.sellingOptions[index].kind.name,
            'barcode': _optional(input.sellingOptions[index].barcode ?? ''),
            'sort_order': index,
          },
      ],
      'inactive_selling_options': <Object?>[
        for (final option in input.retiredSellingOptions)
          <String, Object?>{
            'id': option.id,
            'label': option.label.trim(),
            'base_units_per_input_unit': option.baseUnitsPerInputUnit,
            'price_paise': _parsePaise(option.price, 'Selling price'),
            'priced_base_quantity': option.pricedBaseQuantity,
            'kind': option.kind.name,
            'barcode': _optional(option.barcode ?? ''),
          },
      ],
    });
  }

  Future<Product> createProduct(
    ProductFormInput input, {
    String? idempotencyKey,
  }) async {
    if (input.name.trim().isEmpty) {
      throw const ValidationException('Name is required');
    }
    final options = <SellingOptionDraft>[];
    for (var i = 0; i < input.sellingOptions.length; i++) {
      final option = input.sellingOptions[i];
      options.add(
        SellingOptionDraft(
          id: option.id,
          label: option.label.trim(),
          baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
          pricePaise: _parsePaise(
            i == 0 ? input.defaultSellingPrice : option.price,
            'Selling price',
          ),
          pricedBaseQuantity: option.pricedBaseQuantity,
          kind: option.kind,
          barcode: _optional(option.barcode ?? ''),
        ),
      );
    }
    if (options.isEmpty) {
      throw const ValidationException('Add at least one selling option');
    }

    String? imagePath;
    if (input.selectedImagePath case final selected?) {
      imagePath = await imageStore.persistSelected(selected);
    }
    final created = await repository.createProduct(
      ProductDraft(
        barcode: _optional(input.barcode),
        name: input.name.trim(),
        imagePath: imagePath,
        category: _optional(input.category),
        costPricePaise: _parseCostPaise(input.costPrice),
        costBasisBaseQuantity: input.costBasisBaseQuantity,
        defaultSellingPricePaise: _parsePaise(
          input.defaultSellingPrice,
          'Selling price',
        ),
        baseUnit: input.baseUnit,
        openingStockBaseQuantity: 0,
        lowStockThresholdBaseQuantity: input.lowStockThresholdBaseQuantity,
        sellingOptions: options,
        catalogEntryId: input.catalogEntryId,
      ),
      idempotencyKey: idempotencyKey,
    );
    invalidateProducts();
    return created;
  }

  Future<Product> updateProduct({
    required Product existing,
    required ProductFormInput input,
    String? idempotencyKey,
  }) async {
    if (input.name.trim().isEmpty) {
      throw const ValidationException('Name is required');
    }
    final options = <SellingOption>[];
    for (var index = 0; index < input.sellingOptions.length; index++) {
      final option = input.sellingOptions[index];
      options.add(
        SellingOption(
          id: option.id ?? '',
          productId: existing.id,
          label: option.label.trim(),
          baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
          pricePaise: _parsePaise(
            index == 0 ? input.defaultSellingPrice : option.price,
            'Selling price',
          ),
          pricedBaseQuantity: option.pricedBaseQuantity,
          sortOrder: index,
          kind: option.kind,
          barcode: _optional(option.barcode ?? ''),
          isActive: true,
        ),
      );
    }
    if (options.isEmpty) {
      throw const ValidationException('Add at least one selling option');
    }

    // The form represents every other way to sell as a fixed pack, so it cannot
    // faithfully round-trip an option that is not one (a measured option) or
    // one that is already switched off and not editable here. Those are echoed
    // back exactly as stored; only the switched-off pack the user just turned
    // off is rebuilt from the form.
    final storedById = <String, SellingOption>{
      for (final option in existing.allSellingOptions) option.id: option,
    };
    // Safety net: an option that is not a plain fixed pack keeps the kind and
    // pricing basis it was saved with, whatever the form handed back.
    for (var index = 0; index < options.length; index++) {
      final stored = storedById[options[index].id];
      if (stored != null && stored.kind != SellingOptionKind.fixed) {
        options[index] = options[index].copyWith(
          kind: stored.kind,
          baseUnitsPerInputUnit: stored.baseUnitsPerInputUnit,
          pricedBaseQuantity: stored.pricedBaseQuantity,
          barcode: stored.barcode,
        );
      }
    }
    final inactive = <SellingOption>[];
    for (var index = 0; index < input.retiredSellingOptions.length; index++) {
      final option = input.retiredSellingOptions[index];
      final stored = option.id == null ? null : storedById[option.id];
      if (stored != null &&
          (!stored.isActive || stored.kind != SellingOptionKind.fixed)) {
        inactive.add(
          stored.copyWith(isActive: false, sortOrder: options.length + index),
        );
        continue;
      }
      inactive.add(
        SellingOption(
          id: option.id ?? '',
          productId: existing.id,
          label: option.label.trim(),
          baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
          pricePaise: _parsePaise(option.price, 'Selling price'),
          pricedBaseQuantity: option.pricedBaseQuantity,
          sortOrder: options.length + index,
          kind: option.kind,
          barcode: _optional(option.barcode ?? ''),
          isActive: false,
        ),
      );
    }

    String? imagePath = existing.imagePath;
    if (input.selectedImagePath case final selected?) {
      if (selected != existing.imagePath) {
        imagePath = await imageStore.persistSelected(selected);
      }
    }

    try {
      final updated = await repository.updateProduct(
        existing.copyWith(
          name: input.name.trim(),
          barcode: _optional(input.barcode),
          category: _optional(input.category),
          costPricePaise: _parseCostPaise(input.costPrice),
          costBasisBaseQuantity: input.costBasisBaseQuantity,
          defaultSellingPricePaise: _parsePaise(
            input.defaultSellingPrice,
            'Selling price',
          ),
          baseUnit: input.baseUnit,
          imagePath: imagePath,
          lowStockThresholdBaseQuantity: input.lowStockThresholdBaseQuantity,
          sellingOptions: options,
          retiredSellingOptions: inactive,
        ),
        idempotencyKey: idempotencyKey,
      );
      invalidateProducts();
      return updated;
    } on VersionConflictException {
      invalidateProducts();
      rethrow;
    }
  }

  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) async {
    final updated = await repository.receiveStock(
      productId: productId,
      receipt: receipt,
      idempotencyKey: idempotencyKey,
    );
    invalidateProducts();
    return updated;
  }

  Future<Product> correctStock({
    required String productId,
    required int signedBaseQuantity,
    required String reason,
    required String idempotencyKey,
  }) async {
    if (signedBaseQuantity == 0) {
      throw const ValidationException('Correction quantity cannot be zero');
    }
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw const ValidationException(
        'Reason is required for stock correction',
      );
    }
    final updated = await repository.adjustStock(
      StockAdjustment(
        productId: productId,
        deltaBaseQuantity: signedBaseQuantity,
        type: StockTransactionType.correction,
        reason: trimmedReason,
      ),
      idempotencyKey: idempotencyKey,
    );
    invalidateProducts();
    return updated;
  }

  @Deprecated('Use receiveStock or correctStock instead')
  Future<Product> adjustStock({
    required String productId,
    required String delta,
    required String reason,
    String? idempotencyKey,
  }) async {
    final parsed = int.tryParse(delta.trim());
    if (parsed == null || parsed == 0) {
      throw const ValidationException('Enter a non-zero whole quantity');
    }
    if (parsed < 0 && reason.trim().isEmpty) {
      throw const ValidationException(
        'A reason is required when reducing stock',
      );
    }
    final updated = await repository.adjustStock(
      StockAdjustment(
        productId: productId,
        deltaBaseQuantity: parsed,
        type: parsed > 0
            ? StockTransactionType.addition
            : StockTransactionType.correction,
        reason: _optional(reason),
      ),
      idempotencyKey: idempotencyKey,
    );
    invalidateProducts();
    return updated;
  }

  /// Reversible "stop carrying". Stock, history and barcode ownership stay.
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    try {
      final updated = await repository.deactivateProduct(
        product,
        idempotencyKey: idempotencyKey,
      );
      invalidateProducts();
      return updated;
    } on VersionConflictException {
      invalidateProducts();
      rethrow;
    }
  }

  /// Deliberately replaces or clears a saved barcode (version-checked,
  /// idempotent, previous assignment kept as history by the server).
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) async {
    try {
      final updated = await repository.changeBarcode(
        product,
        sellingOptionId: sellingOptionId,
        code: code,
        idempotencyKey: idempotencyKey,
      );
      invalidateProducts();
      return updated;
    } on VersionConflictException {
      invalidateProducts();
      rethrow;
    }
  }

  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    try {
      final updated = await repository.restoreProduct(
        product,
        idempotencyKey: idempotencyKey,
      );
      invalidateProducts();
      return updated;
    } on VersionConflictException {
      invalidateProducts();
      rethrow;
    }
  }
}

int _parseCostPaise(String input) {
  final normalized = input.trim();
  if (normalized.isEmpty) return 0;
  return _parsePaise(normalized, 'Cost price');
}

int _parsePaise(String input, String label) {
  final normalized = input.trim();
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(normalized);
  if (match == null) {
    throw ValidationException('$label must be a non-negative amount');
  }
  final whole = int.parse(match.group(1)!);
  final fractional = (match.group(2) ?? '').padRight(2, '0');
  return whole * 100 + (fractional.isEmpty ? 0 : int.parse(fractional));
}

String? _optional(String input) {
  final normalized = input.trim();
  return normalized.isEmpty ? null : normalized;
}
