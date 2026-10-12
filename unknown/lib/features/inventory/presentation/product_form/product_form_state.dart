import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';

enum DefaultSaleMode { item, looseQuantity, fixedPackOnly }

final class PackEntry {
  const PackEntry({
    required this.id,
    required this.name,
    required this.contains,
    required this.price,
    required this.barcode,
    required this.isActive,
  });

  final String? id;
  final String name;
  final QuantityEntry contains;
  final String price;
  final String? barcode;
  final bool isActive;

  PackEntry copyWith({
    String? id,
    String? name,
    QuantityEntry? contains,
    String? price,
    Object? barcode = _notProvided,
    bool? isActive,
  }) {
    return PackEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      contains: contains ?? this.contains,
      price: price ?? this.price,
      barcode: identical(barcode, _notProvided)
          ? this.barcode
          : (barcode as String?),
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PackEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          contains == other.contains &&
          price == other.price &&
          barcode == other.barcode &&
          isActive == other.isActive;

  @override
  int get hashCode => Object.hash(id, name, contains, price, barcode, isActive);

  @override
  String toString() =>
      'PackEntry(id: $id, name: $name, contains: $contains, price: $price, barcode: $barcode, isActive: $isActive)';
}

const _notProvided = Object();

final class ProductFormState {
  const ProductFormState({
    required this.name,
    required this.barcode,
    required this.category,
    required this.selectedImagePath,
    required this.catalogEntryId,
    required this.baseUnit,
    required this.saleMode,
    required this.defaultOptionId,
    required this.priceBasis,
    required this.defaultPack,
    required this.sellingPrice,
    required this.costPrice,
    required this.costBasisBaseQuantity,
    required this.lowStockAlert,
    required this.activePacks,
    required this.retiredPacks,
  });

  final String name;
  final String barcode;
  final String category;
  final String? selectedImagePath;
  final String? catalogEntryId;
  final BaseUnit baseUnit;
  final DefaultSaleMode saleMode;
  final String? defaultOptionId;
  final QuantityEntry priceBasis;
  final PackEntry? defaultPack;
  final String sellingPrice;
  final String costPrice;
  final int? costBasisBaseQuantity;
  final QuantityEntry? lowStockAlert;
  final List<PackEntry> activePacks;
  final List<PackEntry> retiredPacks;

  bool get needsCostBasisConfirmation =>
      costPrice.trim().isNotEmpty && costBasisBaseQuantity == null;

  factory ProductFormState.blank({
    CatalogSuggestion? suggestion,
    String? initialBarcode,
  }) {
    if (suggestion != null) {
      final baseUnit = suggestion.netContentUnit ?? BaseUnit.piece;
      final saleMode = switch (baseUnit) {
        BaseUnit.piece => DefaultSaleMode.item,
        BaseUnit.gram || BaseUnit.millilitre => DefaultSaleMode.looseQuantity,
      };
      final priceBasis = _defaultPriceBasisForUnit(baseUnit);

      return ProductFormState(
        name: suggestion.suggestedName,
        barcode: suggestion.code,
        category: suggestion.suggestedCategory ?? '',
        selectedImagePath: null,
        catalogEntryId: suggestion.catalogEntryId,
        baseUnit: baseUnit,
        saleMode: saleMode,
        defaultOptionId: null,
        priceBasis: priceBasis,
        defaultPack: null,
        sellingPrice: '',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );
    }

    return ProductFormState(
      name: '',
      barcode: initialBarcode ?? '',
      category: '',
      selectedImagePath: null,
      catalogEntryId: null,
      baseUnit: BaseUnit.piece,
      saleMode: DefaultSaleMode.item,
      defaultOptionId: null,
      priceBasis: const QuantityEntry(amount: '1', unit: QuantityUnit.item),
      defaultPack: null,
      sellingPrice: '',
      costPrice: '',
      costBasisBaseQuantity: null,
      lowStockAlert: null,
      activePacks: const [],
      retiredPacks: const [],
    );
  }

  factory ProductFormState.fromProduct(Product product) {
    final activeOpts = product.activeSellingOptions;
    final primaryOpt = activeOpts.isNotEmpty ? activeOpts.first : null;

    final DefaultSaleMode saleMode;
    final PackEntry? defaultPack;
    final QuantityEntry priceBasis;
    final String sellingPrice;
    final List<PackEntry> activePacks;

    if (product.baseUnit == BaseUnit.piece) {
      saleMode = DefaultSaleMode.item;
      defaultPack = null;
      priceBasis = const QuantityEntry(amount: '1', unit: QuantityUnit.item);
      sellingPrice = primaryOpt != null
          ? formatPaiseToRupees(primaryOpt.pricePaise)
          : '';
      activePacks = activeOpts
          .skip(1)
          .map((opt) => _sellingOptionToPackEntry(opt, product.baseUnit))
          .toList();
    } else {
      if (primaryOpt != null && primaryOpt.kind == SellingOptionKind.fixed) {
        saleMode = DefaultSaleMode.fixedPackOnly;
        defaultPack = _sellingOptionToPackEntry(primaryOpt, product.baseUnit);
        priceBasis = _defaultPriceBasisForUnit(product.baseUnit);
        sellingPrice = formatPaiseToRupees(primaryOpt.pricePaise);
        activePacks = activeOpts
            .skip(1)
            .map((opt) => _sellingOptionToPackEntry(opt, product.baseUnit))
            .toList();
      } else {
        saleMode = DefaultSaleMode.looseQuantity;
        defaultPack = null;
        priceBasis = primaryOpt != null
            ? _baseQuantityToQuantityEntry(
                primaryOpt.pricedBaseQuantity,
                product.baseUnit,
              )
            : _defaultPriceBasisForUnit(product.baseUnit);
        sellingPrice = primaryOpt != null
            ? formatPaiseToRupees(primaryOpt.pricePaise)
            : '';
        activePacks = activeOpts
            .skip(1)
            .map((opt) => _sellingOptionToPackEntry(opt, product.baseUnit))
            .toList();
      }
    }

    final retiredPacks = product.retiredSellingOptions
        .map((opt) => _sellingOptionToPackEntry(opt, product.baseUnit))
        .toList();

    final costPrice =
        product.costPricePaise == 0 && product.costBasisBaseQuantity == null
        ? ''
        : formatPaiseToRupees(product.costPricePaise);

    final lowStockAlert = product.lowStockThresholdBaseQuantity != null
        ? _baseQuantityToQuantityEntry(
            product.lowStockThresholdBaseQuantity!,
            product.baseUnit,
          )
        : null;

    return ProductFormState(
      name: product.name,
      barcode: product.barcode ?? '',
      category: product.category ?? '',
      selectedImagePath: product.imagePath,
      catalogEntryId: null,
      baseUnit: product.baseUnit,
      saleMode: saleMode,
      defaultOptionId: primaryOpt?.id,
      priceBasis: priceBasis,
      defaultPack: defaultPack,
      sellingPrice: sellingPrice,
      costPrice: costPrice,
      costBasisBaseQuantity: product.costBasisBaseQuantity,
      lowStockAlert: lowStockAlert,
      activePacks: activePacks,
      retiredPacks: retiredPacks,
    );
  }

  ProductFormState copyWith({
    String? name,
    String? barcode,
    String? category,
    Object? selectedImagePath = _notProvided,
    Object? catalogEntryId = _notProvided,
    BaseUnit? baseUnit,
    DefaultSaleMode? saleMode,
    Object? defaultOptionId = _notProvided,
    QuantityEntry? priceBasis,
    Object? defaultPack = _notProvided,
    String? sellingPrice,
    String? costPrice,
    Object? costBasisBaseQuantity = _notProvided,
    Object? lowStockAlert = _notProvided,
    List<PackEntry>? activePacks,
    List<PackEntry>? retiredPacks,
  }) {
    return ProductFormState(
      name: name ?? this.name,
      barcode: barcode ?? this.barcode,
      category: category ?? this.category,
      selectedImagePath: identical(selectedImagePath, _notProvided)
          ? this.selectedImagePath
          : (selectedImagePath as String?),
      catalogEntryId: identical(catalogEntryId, _notProvided)
          ? this.catalogEntryId
          : (catalogEntryId as String?),
      baseUnit: baseUnit ?? this.baseUnit,
      saleMode: saleMode ?? this.saleMode,
      defaultOptionId: identical(defaultOptionId, _notProvided)
          ? this.defaultOptionId
          : (defaultOptionId as String?),
      priceBasis: priceBasis ?? this.priceBasis,
      defaultPack: identical(defaultPack, _notProvided)
          ? this.defaultPack
          : (defaultPack as PackEntry?),
      sellingPrice: sellingPrice ?? this.sellingPrice,
      costPrice: costPrice ?? this.costPrice,
      costBasisBaseQuantity: identical(costBasisBaseQuantity, _notProvided)
          ? this.costBasisBaseQuantity
          : (costBasisBaseQuantity as int?),
      lowStockAlert: identical(lowStockAlert, _notProvided)
          ? this.lowStockAlert
          : (lowStockAlert as QuantityEntry?),
      activePacks: activePacks ?? this.activePacks,
      retiredPacks: retiredPacks ?? this.retiredPacks,
    );
  }
}

QuantityEntry _defaultPriceBasisForUnit(BaseUnit baseUnit) {
  return switch (baseUnit) {
    BaseUnit.piece => const QuantityEntry(amount: '1', unit: QuantityUnit.item),
    BaseUnit.gram => const QuantityEntry(
      amount: '1',
      unit: QuantityUnit.kilogram,
    ),
    BaseUnit.millilitre => const QuantityEntry(
      amount: '1',
      unit: QuantityUnit.litre,
    ),
  };
}

QuantityEntry _baseQuantityToQuantityEntry(
  int baseQuantity,
  BaseUnit baseUnit,
) {
  switch (baseUnit) {
    case BaseUnit.piece:
      return QuantityEntry(
        amount: baseQuantity.toString(),
        unit: QuantityUnit.item,
      );
    case BaseUnit.gram:
      if (baseQuantity >= 1000 && baseQuantity % 1000 == 0) {
        return QuantityEntry(
          amount: (baseQuantity ~/ 1000).toString(),
          unit: QuantityUnit.kilogram,
        );
      }
      return QuantityEntry(
        amount: baseQuantity.toString(),
        unit: QuantityUnit.gram,
      );
    case BaseUnit.millilitre:
      if (baseQuantity >= 1000 && baseQuantity % 1000 == 0) {
        return QuantityEntry(
          amount: (baseQuantity ~/ 1000).toString(),
          unit: QuantityUnit.litre,
        );
      }
      return QuantityEntry(
        amount: baseQuantity.toString(),
        unit: QuantityUnit.millilitre,
      );
  }
}

PackEntry _sellingOptionToPackEntry(SellingOption opt, BaseUnit baseUnit) {
  return PackEntry(
    id: opt.id,
    name: opt.label,
    contains: _baseQuantityToQuantityEntry(opt.baseUnitsPerInputUnit, baseUnit),
    price: formatPaiseToRupees(opt.pricePaise),
    barcode: opt.barcode,
    isActive: opt.isActive,
  );
}

String formatPaiseToRupees(int paise) {
  final whole = paise ~/ 100;
  final remainder = paise % 100;
  if (remainder == 0) {
    return whole.toString();
  }
  return '$whole.${remainder.toString().padLeft(2, '0')}';
}
