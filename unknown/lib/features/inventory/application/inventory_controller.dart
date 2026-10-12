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
  });

  final String? id;
  final String label;
  final String baseUnitsPerInputUnit;
  final String price;
  final String pricedBaseQuantity;
}

final class ProductFormInput {
  const ProductFormInput({
    required this.name,
    required this.barcode,
    required this.category,
    required this.costPrice,
    required this.defaultSellingPrice,
    required this.baseUnit,
    required this.openingStock,
    required this.lowStockThreshold,
    required this.sellingOptions,
    this.selectedImagePath,
  });

  final String name;
  final String barcode;
  final String category;
  final String costPrice;
  final String defaultSellingPrice;
  final BaseUnit baseUnit;
  final String openingStock;
  final String lowStockThreshold;
  final List<SellingOptionInput> sellingOptions;
  final String? selectedImagePath;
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
      'cost_price_paise': _parsePaise(input.costPrice, 'Cost price'),
      'default_selling_price_paise': _parsePaise(
        input.defaultSellingPrice,
        'Selling price',
      ),
      'base_unit': input.baseUnit.name,
      'opening_stock_base_quantity': existing == null
          ? _parseNonNegativeInteger(input.openingStock, 'Opening stock')
          : null,
      'low_stock_threshold_base_quantity':
          input.lowStockThreshold.trim().isEmpty
          ? null
          : _parseNonNegativeInteger(
              input.lowStockThreshold,
              'Low-stock threshold',
            ),
      'selling_options': <Object?>[
        for (var index = 0; index < input.sellingOptions.length; index++)
          <String, Object?>{
            'id': input.sellingOptions[index].id,
            'label': input.sellingOptions[index].label.trim(),
            'base_units_per_input_unit': _parsePositiveInteger(
              input.sellingOptions[index].baseUnitsPerInputUnit,
              'Selling-unit conversion',
            ),
            'price_paise': _parsePaise(
              index == 0
                  ? input.defaultSellingPrice
                  : input.sellingOptions[index].price,
              'Selling price',
            ),
            'priced_base_quantity': _parsePositiveInteger(
              input.sellingOptions[index].pricedBaseQuantity,
              'Priced quantity',
            ),
            'sort_order': index,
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
    final isLoose =
        input.baseUnit == BaseUnit.gram ||
        input.baseUnit == BaseUnit.millilitre;
    final options = <SellingOptionDraft>[];
    for (var i = 0; i < input.sellingOptions.length; i++) {
      final option = input.sellingOptions[i];
      final kind = (isLoose && i == 0)
          ? SellingOptionKind.measured
          : SellingOptionKind.fixed;
      options.add(
        SellingOptionDraft(
          id: option.id,
          label: option.label.trim(),
          baseUnitsPerInputUnit: _parsePositiveInteger(
            option.baseUnitsPerInputUnit,
            'Selling-unit conversion',
          ),
          pricePaise: _parsePaise(
            i == 0 ? input.defaultSellingPrice : option.price,
            'Selling price',
          ),
          pricedBaseQuantity: _parsePositiveInteger(
            option.pricedBaseQuantity,
            'Priced quantity',
          ),
          kind: kind,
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
        costPricePaise: _parsePaise(input.costPrice, 'Cost price'),
        defaultSellingPricePaise: _parsePaise(
          input.defaultSellingPrice,
          'Selling price',
        ),
        baseUnit: input.baseUnit,
        openingStockBaseQuantity: _parseNonNegativeInteger(
          input.openingStock,
          'Opening stock',
        ),
        lowStockThresholdBaseQuantity: input.lowStockThreshold.trim().isEmpty
            ? null
            : _parseNonNegativeInteger(
                input.lowStockThreshold,
                'Low-stock threshold',
              ),
        sellingOptions: options,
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
    final isLoose =
        input.baseUnit == BaseUnit.gram ||
        input.baseUnit == BaseUnit.millilitre;
    final options = <SellingOption>[];
    for (var index = 0; index < input.sellingOptions.length; index++) {
      final option = input.sellingOptions[index];
      final kind = (isLoose && index == 0)
          ? SellingOptionKind.measured
          : SellingOptionKind.fixed;
      options.add(
        SellingOption(
          id: option.id ?? '',
          productId: existing.id,
          label: option.label.trim(),
          baseUnitsPerInputUnit: _parsePositiveInteger(
            option.baseUnitsPerInputUnit,
            'Selling-unit conversion',
          ),
          pricePaise: _parsePaise(
            index == 0 ? input.defaultSellingPrice : option.price,
            'Selling price',
          ),
          pricedBaseQuantity: _parsePositiveInteger(
            option.pricedBaseQuantity,
            'Priced quantity',
          ),
          sortOrder: index,
          kind: kind,
          isActive: true,
        ),
      );
    }
    if (options.isEmpty) {
      throw const ValidationException('Add at least one selling option');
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
          costPricePaise: _parsePaise(input.costPrice, 'Cost price'),
          defaultSellingPricePaise: _parsePaise(
            input.defaultSellingPrice,
            'Selling price',
          ),
          baseUnit: input.baseUnit,
          imagePath: imagePath,
          lowStockThresholdBaseQuantity: input.lowStockThreshold.trim().isEmpty
              ? null
              : _parseNonNegativeInteger(
                  input.lowStockThreshold,
                  'Low-stock threshold',
                ),
          sellingOptions: options,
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

  Future<void> deleteProduct(
    Product product, {
    required String idempotencyKey,
  }) async {
    await repository.deleteProduct(product, idempotencyKey: idempotencyKey);
    invalidateProducts();
  }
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

int _parsePositiveInteger(String input, String label) {
  final parsed = int.tryParse(input.trim());
  if (parsed == null || parsed <= 0) {
    throw ValidationException('$label must be a positive whole number');
  }
  return parsed;
}

int _parseNonNegativeInteger(String input, String label) {
  final normalized = input.trim();
  if (normalized.isEmpty) return 0;
  final parsed = int.tryParse(normalized);
  if (parsed == null || parsed < 0) {
    throw ValidationException('$label must be a non-negative whole number');
  }
  return parsed;
}

String? _optional(String input) {
  final normalized = input.trim();
  return normalized.isEmpty ? null : normalized;
}
