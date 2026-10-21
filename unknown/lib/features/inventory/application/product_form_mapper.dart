import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

ProductFormInput productFormStateToInput(ProductFormState state) {
  // Validate cost basis
  final costText = state.costPrice.trim();
  final int? costBasisBaseQuantity;
  if (costText.isEmpty) {
    costBasisBaseQuantity = null;
  } else {
    if (state.costBasisBaseQuantity == null) {
      throw const ValidationException(
        'Confirm the quantity this cost applies to before saving',
        field: 'costBasis',
      );
    }
    costBasisBaseQuantity = state.costBasisBaseQuantity;
  }

  // Low stock threshold
  final int? lowStockThresholdBaseQuantity;
  if (state.lowStockAlert != null) {
    lowStockThresholdBaseQuantity = quantityEntryToBaseQuantity(
      state.lowStockAlert!,
      expectedBaseUnit: state.baseUnit,
    );
  } else {
    lowStockThresholdBaseQuantity = null;
  }

  // Selling options
  final options = <SellingOptionInput>[];

  switch (state.saleMode) {
    case DefaultSaleMode.item:
      options.add(
        SellingOptionInput(
          id: state.defaultOptionId,
          label: 'piece',
          baseUnitsPerInputUnit: 1,
          price: state.sellingPrice,
          pricedBaseQuantity: 1,
          kind: SellingOptionKind.fixed,
          barcode: null,
        ),
      );
    case DefaultSaleMode.looseQuantity:
      final pricedQty =
          quantityEntryToBaseQuantity(
            state.priceBasis,
            expectedBaseUnit: state.baseUnit,
          ) ??
          1;
      final String label;
      if (state.priceBasis.amount == '1' &&
          state.priceBasis.unit == QuantityUnit.kilogram) {
        label = 'kg';
      } else if (state.priceBasis.amount == '1' &&
          state.priceBasis.unit == QuantityUnit.litre) {
        label = 'litre';
      } else {
        label = '${state.priceBasis.amount} ${state.priceBasis.unit.symbol}';
      }

      options.add(
        SellingOptionInput(
          id: state.defaultOptionId,
          label: label,
          baseUnitsPerInputUnit: 1,
          price: state.sellingPrice,
          pricedBaseQuantity: pricedQty,
          kind: SellingOptionKind.measured,
          barcode: null,
        ),
      );
    case DefaultSaleMode.fixedPackOnly:
      final defaultPack = state.defaultPack;
      if (defaultPack != null) {
        final containedQty =
            quantityEntryToBaseQuantity(
              defaultPack.contains,
              expectedBaseUnit: state.baseUnit,
            ) ??
            1;
        options.add(
          SellingOptionInput(
            id: defaultPack.id,
            label: defaultPack.name,
            baseUnitsPerInputUnit: containedQty,
            price: defaultPack.price,
            pricedBaseQuantity: containedQty,
            kind: SellingOptionKind.fixed,
            barcode: defaultPack.barcode,
          ),
        );
      }
  }

  // Turns a pack row back into an option. A row built from something other
  // than a plain fixed pack (a measured "per kg" option) keeps its real kind
  // and pricing basis; the form only ever offers it a switch.
  SellingOptionInput packInput(PackEntry pack, {required bool isActive}) {
    final source = pack.source;
    if (source != null && source.kind != SellingOptionKind.fixed) {
      return SellingOptionInput(
        id: pack.id,
        label: pack.name,
        baseUnitsPerInputUnit: source.baseUnitsPerInputUnit,
        price: pack.price,
        pricedBaseQuantity: source.pricedBaseQuantity,
        kind: source.kind,
        isActive: isActive,
      );
    }
    final containedQty =
        quantityEntryToBaseQuantity(
          pack.contains,
          expectedBaseUnit: state.baseUnit,
        ) ??
        1;
    return SellingOptionInput(
      id: pack.id,
      label: pack.name,
      baseUnitsPerInputUnit: containedQty,
      price: pack.price,
      pricedBaseQuantity: containedQty,
      kind: SellingOptionKind.fixed,
      barcode: pack.barcode,
      isActive: isActive,
    );
  }

  // Additional active packs
  for (final pack in state.activePacks) {
    options.add(packInput(pack, isActive: true));
  }

  // Packs switched off stay on the product. They are sent explicitly so the
  // server keeps them (with their barcodes) instead of seeing an omission.
  final retired = <SellingOptionInput>[];
  for (final pack in state.retiredPacks) {
    retired.add(packInput(pack, isActive: false));
  }

  final defaultSellingPrice = switch (state.saleMode) {
    DefaultSaleMode.item || DefaultSaleMode.looseQuantity => state.sellingPrice,
    DefaultSaleMode.fixedPackOnly =>
      state.defaultPack?.price ?? state.sellingPrice,
  };
  final normalizedDefaultSellingPrice = defaultSellingPrice.trim().isEmpty
      ? '0'
      : defaultSellingPrice;

  return ProductFormInput(
    name: state.name,
    barcode: state.barcode,
    category: state.category,
    hsnCode: state.hsnCode,
    costPrice: costText,
    costBasisBaseQuantity: costBasisBaseQuantity,
    defaultSellingPrice: normalizedDefaultSellingPrice,
    baseUnit: state.baseUnit,
    lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity,
    sellingOptions: options,
    retiredSellingOptions: retired,
    selectedImagePath: state.selectedImagePath,
    catalogEntryId: state.catalogEntryId,
  );
}
