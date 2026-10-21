import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/l10n/app_localizations.dart';

enum DefaultSaleMode { item, looseQuantity, fixedPackOnly }

final class PackEntry {
  const PackEntry({
    required this.id,
    required this.name,
    required this.contains,
    required this.price,
    required this.barcode,
    required this.isActive,
    this.source,
  });

  final String? id;
  final String name;
  final QuantityEntry contains;
  final String price;
  final String? barcode;
  final bool isActive;

  /// The saved option this entry was built from. The form can only draw an
  /// option as a name, contents and price, so anything that is not a plain
  /// fixed pack (a measured "per kg" option) keeps its real kind and pricing
  /// basis here and is sent back as such.
  final SellingOption? source;

  bool get isMeasured => source?.kind == SellingOptionKind.measured;

  PackEntry copyWith({
    String? id,
    String? name,
    QuantityEntry? contains,
    String? price,
    Object? barcode = _notProvided,
    bool? isActive,
    Object? source = _notProvided,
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
      source: identical(source, _notProvided)
          ? this.source
          : (source as SellingOption?),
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
    this.hsnCode = '',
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
    this.defaultSource,
  });

  final String name;
  final String barcode;
  final String category;
  final String hsnCode;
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

  /// The saved option currently shown as the default way to sell, if any.
  final SellingOption? defaultSource;

  /// Whether every user-editable value matches [other]. Used to tell a form
  /// the user has changed from one they only opened.
  bool hasSameValuesAs(ProductFormState other) =>
      name == other.name &&
      barcode == other.barcode &&
      category == other.category &&
      hsnCode == other.hsnCode &&
      selectedImagePath == other.selectedImagePath &&
      catalogEntryId == other.catalogEntryId &&
      baseUnit == other.baseUnit &&
      saleMode == other.saleMode &&
      defaultOptionId == other.defaultOptionId &&
      priceBasis == other.priceBasis &&
      defaultPack == other.defaultPack &&
      sellingPrice == other.sellingPrice &&
      costPrice == other.costPrice &&
      costBasisBaseQuantity == other.costBasisBaseQuantity &&
      lowStockAlert == other.lowStockAlert &&
      _samePacks(activePacks, other.activePacks) &&
      _samePacks(retiredPacks, other.retiredPacks);

  static bool _samePacks(List<PackEntry> a, List<PackEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The default option can be switched off only when it is saved and another
  /// way to sell stays on.
  bool get canSwitchOffDefault =>
      defaultOptionId != null && activePacks.isNotEmpty;

  /// Label and price line for the default option's row in the lifecycle list.
  ({String label, String detail})? defaultOptionSummary(AppLocalizations l10n) {
    final source = defaultSource;
    final pack = defaultPack;
    final label = pack?.name ?? source?.label;
    if (label == null) return null;
    final price = pack?.price ?? sellingPrice;
    final detail = switch (saleMode) {
      DefaultSaleMode.looseQuantity => l10n.inventoryDefaultDetailLoose(
        '₹$price',
        '${priceBasis.amount} ${priceBasis.unit.localizedSymbol(l10n)}',
      ),
      DefaultSaleMode.fixedPackOnly => '₹$price',
      DefaultSaleMode.item => l10n.inventoryDefaultDetailEach('₹$price'),
    };
    return (label: label, detail: detail);
  }

  /// Stops selling the default option and promotes the next active one, so
  /// the form always has a default. The old default stays on the product as an
  /// inactive option with its type and pricing basis intact.
  ProductFormState? switchDefaultOff() {
    if (!canSwitchOffDefault) return null;
    final PackEntry? old = saleMode == DefaultSaleMode.fixedPackOnly
        ? defaultPack?.copyWith(isActive: false)
        : (defaultSource == null
              ? null
              : _sellingOptionToPackEntry(
                  defaultSource!.copyWith(isActive: false),
                  baseUnit,
                ));
    if (old == null) return null;

    final next = activePacks.first;
    final rest = activePacks.skip(1).toList();
    final retired = [...retiredPacks, old];
    final source = next.source;
    if (source != null && source.kind == SellingOptionKind.measured) {
      return copyWith(
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: next.id,
        defaultSource: source,
        priceBasis: _baseQuantityToQuantityEntry(
          source.pricedBaseQuantity,
          baseUnit,
        ),
        sellingPrice: next.price,
        defaultPack: null,
        activePacks: rest,
        retiredPacks: retired,
      );
    }
    return copyWith(
      saleMode: DefaultSaleMode.fixedPackOnly,
      defaultOptionId: next.id,
      defaultSource: source,
      priceBasis: _defaultPriceBasisForUnit(baseUnit),
      sellingPrice: next.price,
      defaultPack: next,
      activePacks: rest,
      retiredPacks: retired,
    );
  }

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
        hsnCode: '',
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
      hsnCode: '',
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

    // A piece product is sold "by the item" only while its first active option
    // really is one piece. If the single piece is switched off and a box is
    // first, the box is a pack and must stay one.
    final firstIsOneItem =
        primaryOpt == null ||
        (primaryOpt.kind == SellingOptionKind.fixed &&
            primaryOpt.baseUnitsPerInputUnit == 1);
    if (product.baseUnit == BaseUnit.piece && firstIsOneItem) {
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
      hsnCode: product.hsnCode ?? '',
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
      defaultSource: primaryOpt,
    );
  }

  ProductFormState copyWith({
    String? name,
    String? barcode,
    String? category,
    String? hsnCode,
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
    Object? defaultSource = _notProvided,
  }) {
    return ProductFormState(
      name: name ?? this.name,
      barcode: barcode ?? this.barcode,
      category: category ?? this.category,
      hsnCode: hsnCode ?? this.hsnCode,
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
      defaultSource: identical(defaultSource, _notProvided)
          ? this.defaultSource
          : (defaultSource as SellingOption?),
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
    source: opt,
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
