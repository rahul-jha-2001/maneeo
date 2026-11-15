// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ProductsTable extends Products
    with TableInfo<$ProductsTable, ProductRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProductsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _barcodeMeta = const VerificationMeta(
    'barcode',
  );
  @override
  late final GeneratedColumn<String> barcode = GeneratedColumn<String>(
    'barcode',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _imagePathMeta = const VerificationMeta(
    'imagePath',
  );
  @override
  late final GeneratedColumn<String> imagePath = GeneratedColumn<String>(
    'image_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hsnCodeMeta = const VerificationMeta(
    'hsnCode',
  );
  @override
  late final GeneratedColumn<String> hsnCode = GeneratedColumn<String>(
    'hsn_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _costPricePaiseMeta = const VerificationMeta(
    'costPricePaise',
  );
  @override
  late final GeneratedColumn<int> costPricePaise = GeneratedColumn<int>(
    'cost_price_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _costBasisBaseQuantityMeta =
      const VerificationMeta('costBasisBaseQuantity');
  @override
  late final GeneratedColumn<int> costBasisBaseQuantity = GeneratedColumn<int>(
    'cost_basis_base_quantity',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _defaultSellingPricePaiseMeta =
      const VerificationMeta('defaultSellingPricePaise');
  @override
  late final GeneratedColumn<int> defaultSellingPricePaise =
      GeneratedColumn<int>(
        'default_selling_price_paise',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _baseUnitMeta = const VerificationMeta(
    'baseUnit',
  );
  @override
  late final GeneratedColumn<String> baseUnit = GeneratedColumn<String>(
    'base_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stockBaseQuantityMeta = const VerificationMeta(
    'stockBaseQuantity',
  );
  @override
  late final GeneratedColumn<int> stockBaseQuantity = GeneratedColumn<int>(
    'stock_base_quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _committedBaseQuantityMeta =
      const VerificationMeta('committedBaseQuantity');
  @override
  late final GeneratedColumn<int> committedBaseQuantity = GeneratedColumn<int>(
    'committed_base_quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lowStockThresholdBaseQuantityMeta =
      const VerificationMeta('lowStockThresholdBaseQuantity');
  @override
  late final GeneratedColumn<int> lowStockThresholdBaseQuantity =
      GeneratedColumn<int>(
        'low_stock_threshold_base_quantity',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _deactivatedAtMeta = const VerificationMeta(
    'deactivatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> deactivatedAt =
      GeneratedColumn<DateTime>(
        'deactivated_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    barcode,
    name,
    imagePath,
    category,
    hsnCode,
    costPricePaise,
    costBasisBaseQuantity,
    defaultSellingPricePaise,
    baseUnit,
    stockBaseQuantity,
    committedBaseQuantity,
    lowStockThresholdBaseQuantity,
    isActive,
    deactivatedAt,
    createdAt,
    updatedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'products';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProductRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('barcode')) {
      context.handle(
        _barcodeMeta,
        barcode.isAcceptableOrUnknown(data['barcode']!, _barcodeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('image_path')) {
      context.handle(
        _imagePathMeta,
        imagePath.isAcceptableOrUnknown(data['image_path']!, _imagePathMeta),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('hsn_code')) {
      context.handle(
        _hsnCodeMeta,
        hsnCode.isAcceptableOrUnknown(data['hsn_code']!, _hsnCodeMeta),
      );
    }
    if (data.containsKey('cost_price_paise')) {
      context.handle(
        _costPricePaiseMeta,
        costPricePaise.isAcceptableOrUnknown(
          data['cost_price_paise']!,
          _costPricePaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_costPricePaiseMeta);
    }
    if (data.containsKey('cost_basis_base_quantity')) {
      context.handle(
        _costBasisBaseQuantityMeta,
        costBasisBaseQuantity.isAcceptableOrUnknown(
          data['cost_basis_base_quantity']!,
          _costBasisBaseQuantityMeta,
        ),
      );
    }
    if (data.containsKey('default_selling_price_paise')) {
      context.handle(
        _defaultSellingPricePaiseMeta,
        defaultSellingPricePaise.isAcceptableOrUnknown(
          data['default_selling_price_paise']!,
          _defaultSellingPricePaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_defaultSellingPricePaiseMeta);
    }
    if (data.containsKey('base_unit')) {
      context.handle(
        _baseUnitMeta,
        baseUnit.isAcceptableOrUnknown(data['base_unit']!, _baseUnitMeta),
      );
    } else if (isInserting) {
      context.missing(_baseUnitMeta);
    }
    if (data.containsKey('stock_base_quantity')) {
      context.handle(
        _stockBaseQuantityMeta,
        stockBaseQuantity.isAcceptableOrUnknown(
          data['stock_base_quantity']!,
          _stockBaseQuantityMeta,
        ),
      );
    }
    if (data.containsKey('committed_base_quantity')) {
      context.handle(
        _committedBaseQuantityMeta,
        committedBaseQuantity.isAcceptableOrUnknown(
          data['committed_base_quantity']!,
          _committedBaseQuantityMeta,
        ),
      );
    }
    if (data.containsKey('low_stock_threshold_base_quantity')) {
      context.handle(
        _lowStockThresholdBaseQuantityMeta,
        lowStockThresholdBaseQuantity.isAcceptableOrUnknown(
          data['low_stock_threshold_base_quantity']!,
          _lowStockThresholdBaseQuantityMeta,
        ),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('deactivated_at')) {
      context.handle(
        _deactivatedAtMeta,
        deactivatedAt.isAcceptableOrUnknown(
          data['deactivated_at']!,
          _deactivatedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ProductRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProductRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      barcode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}barcode'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      imagePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}image_path'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      ),
      hsnCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hsn_code'],
      ),
      costPricePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost_price_paise'],
      )!,
      costBasisBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost_basis_base_quantity'],
      ),
      defaultSellingPricePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}default_selling_price_paise'],
      )!,
      baseUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_unit'],
      )!,
      stockBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stock_base_quantity'],
      )!,
      committedBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}committed_base_quantity'],
      )!,
      lowStockThresholdBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}low_stock_threshold_base_quantity'],
      ),
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      deactivatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}deactivated_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  $ProductsTable createAlias(String alias) {
    return $ProductsTable(attachedDatabase, alias);
  }
}

class ProductRow extends DataClass implements Insertable<ProductRow> {
  final String id;
  final String? barcode;
  final String name;
  final String? imagePath;
  final String? category;
  final String? hsnCode;
  final int costPricePaise;
  final int? costBasisBaseQuantity;
  final int defaultSellingPricePaise;
  final String baseUnit;
  final int stockBaseQuantity;

  /// Base units reserved for accepted orders. A server-owned figure, written
  /// only by stock sync; the counter uses it to warn before billing into it.
  final int committedBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final bool isActive;
  final DateTime? deactivatedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  const ProductRow({
    required this.id,
    this.barcode,
    required this.name,
    this.imagePath,
    this.category,
    this.hsnCode,
    required this.costPricePaise,
    this.costBasisBaseQuantity,
    required this.defaultSellingPricePaise,
    required this.baseUnit,
    required this.stockBaseQuantity,
    required this.committedBaseQuantity,
    this.lowStockThresholdBaseQuantity,
    required this.isActive,
    this.deactivatedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || barcode != null) {
      map['barcode'] = Variable<String>(barcode);
    }
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || imagePath != null) {
      map['image_path'] = Variable<String>(imagePath);
    }
    if (!nullToAbsent || category != null) {
      map['category'] = Variable<String>(category);
    }
    if (!nullToAbsent || hsnCode != null) {
      map['hsn_code'] = Variable<String>(hsnCode);
    }
    map['cost_price_paise'] = Variable<int>(costPricePaise);
    if (!nullToAbsent || costBasisBaseQuantity != null) {
      map['cost_basis_base_quantity'] = Variable<int>(costBasisBaseQuantity);
    }
    map['default_selling_price_paise'] = Variable<int>(
      defaultSellingPricePaise,
    );
    map['base_unit'] = Variable<String>(baseUnit);
    map['stock_base_quantity'] = Variable<int>(stockBaseQuantity);
    map['committed_base_quantity'] = Variable<int>(committedBaseQuantity);
    if (!nullToAbsent || lowStockThresholdBaseQuantity != null) {
      map['low_stock_threshold_base_quantity'] = Variable<int>(
        lowStockThresholdBaseQuantity,
      );
    }
    map['is_active'] = Variable<bool>(isActive);
    if (!nullToAbsent || deactivatedAt != null) {
      map['deactivated_at'] = Variable<DateTime>(deactivatedAt);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    map['version'] = Variable<int>(version);
    return map;
  }

  ProductsCompanion toCompanion(bool nullToAbsent) {
    return ProductsCompanion(
      id: Value(id),
      barcode: barcode == null && nullToAbsent
          ? const Value.absent()
          : Value(barcode),
      name: Value(name),
      imagePath: imagePath == null && nullToAbsent
          ? const Value.absent()
          : Value(imagePath),
      category: category == null && nullToAbsent
          ? const Value.absent()
          : Value(category),
      hsnCode: hsnCode == null && nullToAbsent
          ? const Value.absent()
          : Value(hsnCode),
      costPricePaise: Value(costPricePaise),
      costBasisBaseQuantity: costBasisBaseQuantity == null && nullToAbsent
          ? const Value.absent()
          : Value(costBasisBaseQuantity),
      defaultSellingPricePaise: Value(defaultSellingPricePaise),
      baseUnit: Value(baseUnit),
      stockBaseQuantity: Value(stockBaseQuantity),
      committedBaseQuantity: Value(committedBaseQuantity),
      lowStockThresholdBaseQuantity:
          lowStockThresholdBaseQuantity == null && nullToAbsent
          ? const Value.absent()
          : Value(lowStockThresholdBaseQuantity),
      isActive: Value(isActive),
      deactivatedAt: deactivatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deactivatedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      version: Value(version),
    );
  }

  factory ProductRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProductRow(
      id: serializer.fromJson<String>(json['id']),
      barcode: serializer.fromJson<String?>(json['barcode']),
      name: serializer.fromJson<String>(json['name']),
      imagePath: serializer.fromJson<String?>(json['imagePath']),
      category: serializer.fromJson<String?>(json['category']),
      hsnCode: serializer.fromJson<String?>(json['hsnCode']),
      costPricePaise: serializer.fromJson<int>(json['costPricePaise']),
      costBasisBaseQuantity: serializer.fromJson<int?>(
        json['costBasisBaseQuantity'],
      ),
      defaultSellingPricePaise: serializer.fromJson<int>(
        json['defaultSellingPricePaise'],
      ),
      baseUnit: serializer.fromJson<String>(json['baseUnit']),
      stockBaseQuantity: serializer.fromJson<int>(json['stockBaseQuantity']),
      committedBaseQuantity: serializer.fromJson<int>(
        json['committedBaseQuantity'],
      ),
      lowStockThresholdBaseQuantity: serializer.fromJson<int?>(
        json['lowStockThresholdBaseQuantity'],
      ),
      isActive: serializer.fromJson<bool>(json['isActive']),
      deactivatedAt: serializer.fromJson<DateTime?>(json['deactivatedAt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'barcode': serializer.toJson<String?>(barcode),
      'name': serializer.toJson<String>(name),
      'imagePath': serializer.toJson<String?>(imagePath),
      'category': serializer.toJson<String?>(category),
      'hsnCode': serializer.toJson<String?>(hsnCode),
      'costPricePaise': serializer.toJson<int>(costPricePaise),
      'costBasisBaseQuantity': serializer.toJson<int?>(costBasisBaseQuantity),
      'defaultSellingPricePaise': serializer.toJson<int>(
        defaultSellingPricePaise,
      ),
      'baseUnit': serializer.toJson<String>(baseUnit),
      'stockBaseQuantity': serializer.toJson<int>(stockBaseQuantity),
      'committedBaseQuantity': serializer.toJson<int>(committedBaseQuantity),
      'lowStockThresholdBaseQuantity': serializer.toJson<int?>(
        lowStockThresholdBaseQuantity,
      ),
      'isActive': serializer.toJson<bool>(isActive),
      'deactivatedAt': serializer.toJson<DateTime?>(deactivatedAt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  ProductRow copyWith({
    String? id,
    Value<String?> barcode = const Value.absent(),
    String? name,
    Value<String?> imagePath = const Value.absent(),
    Value<String?> category = const Value.absent(),
    Value<String?> hsnCode = const Value.absent(),
    int? costPricePaise,
    Value<int?> costBasisBaseQuantity = const Value.absent(),
    int? defaultSellingPricePaise,
    String? baseUnit,
    int? stockBaseQuantity,
    int? committedBaseQuantity,
    Value<int?> lowStockThresholdBaseQuantity = const Value.absent(),
    bool? isActive,
    Value<DateTime?> deactivatedAt = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
  }) => ProductRow(
    id: id ?? this.id,
    barcode: barcode.present ? barcode.value : this.barcode,
    name: name ?? this.name,
    imagePath: imagePath.present ? imagePath.value : this.imagePath,
    category: category.present ? category.value : this.category,
    hsnCode: hsnCode.present ? hsnCode.value : this.hsnCode,
    costPricePaise: costPricePaise ?? this.costPricePaise,
    costBasisBaseQuantity: costBasisBaseQuantity.present
        ? costBasisBaseQuantity.value
        : this.costBasisBaseQuantity,
    defaultSellingPricePaise:
        defaultSellingPricePaise ?? this.defaultSellingPricePaise,
    baseUnit: baseUnit ?? this.baseUnit,
    stockBaseQuantity: stockBaseQuantity ?? this.stockBaseQuantity,
    committedBaseQuantity: committedBaseQuantity ?? this.committedBaseQuantity,
    lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity.present
        ? lowStockThresholdBaseQuantity.value
        : this.lowStockThresholdBaseQuantity,
    isActive: isActive ?? this.isActive,
    deactivatedAt: deactivatedAt.present
        ? deactivatedAt.value
        : this.deactivatedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    version: version ?? this.version,
  );
  ProductRow copyWithCompanion(ProductsCompanion data) {
    return ProductRow(
      id: data.id.present ? data.id.value : this.id,
      barcode: data.barcode.present ? data.barcode.value : this.barcode,
      name: data.name.present ? data.name.value : this.name,
      imagePath: data.imagePath.present ? data.imagePath.value : this.imagePath,
      category: data.category.present ? data.category.value : this.category,
      hsnCode: data.hsnCode.present ? data.hsnCode.value : this.hsnCode,
      costPricePaise: data.costPricePaise.present
          ? data.costPricePaise.value
          : this.costPricePaise,
      costBasisBaseQuantity: data.costBasisBaseQuantity.present
          ? data.costBasisBaseQuantity.value
          : this.costBasisBaseQuantity,
      defaultSellingPricePaise: data.defaultSellingPricePaise.present
          ? data.defaultSellingPricePaise.value
          : this.defaultSellingPricePaise,
      baseUnit: data.baseUnit.present ? data.baseUnit.value : this.baseUnit,
      stockBaseQuantity: data.stockBaseQuantity.present
          ? data.stockBaseQuantity.value
          : this.stockBaseQuantity,
      committedBaseQuantity: data.committedBaseQuantity.present
          ? data.committedBaseQuantity.value
          : this.committedBaseQuantity,
      lowStockThresholdBaseQuantity: data.lowStockThresholdBaseQuantity.present
          ? data.lowStockThresholdBaseQuantity.value
          : this.lowStockThresholdBaseQuantity,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      deactivatedAt: data.deactivatedAt.present
          ? data.deactivatedAt.value
          : this.deactivatedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProductRow(')
          ..write('id: $id, ')
          ..write('barcode: $barcode, ')
          ..write('name: $name, ')
          ..write('imagePath: $imagePath, ')
          ..write('category: $category, ')
          ..write('hsnCode: $hsnCode, ')
          ..write('costPricePaise: $costPricePaise, ')
          ..write('costBasisBaseQuantity: $costBasisBaseQuantity, ')
          ..write('defaultSellingPricePaise: $defaultSellingPricePaise, ')
          ..write('baseUnit: $baseUnit, ')
          ..write('stockBaseQuantity: $stockBaseQuantity, ')
          ..write('committedBaseQuantity: $committedBaseQuantity, ')
          ..write(
            'lowStockThresholdBaseQuantity: $lowStockThresholdBaseQuantity, ',
          )
          ..write('isActive: $isActive, ')
          ..write('deactivatedAt: $deactivatedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    barcode,
    name,
    imagePath,
    category,
    hsnCode,
    costPricePaise,
    costBasisBaseQuantity,
    defaultSellingPricePaise,
    baseUnit,
    stockBaseQuantity,
    committedBaseQuantity,
    lowStockThresholdBaseQuantity,
    isActive,
    deactivatedAt,
    createdAt,
    updatedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProductRow &&
          other.id == this.id &&
          other.barcode == this.barcode &&
          other.name == this.name &&
          other.imagePath == this.imagePath &&
          other.category == this.category &&
          other.hsnCode == this.hsnCode &&
          other.costPricePaise == this.costPricePaise &&
          other.costBasisBaseQuantity == this.costBasisBaseQuantity &&
          other.defaultSellingPricePaise == this.defaultSellingPricePaise &&
          other.baseUnit == this.baseUnit &&
          other.stockBaseQuantity == this.stockBaseQuantity &&
          other.committedBaseQuantity == this.committedBaseQuantity &&
          other.lowStockThresholdBaseQuantity ==
              this.lowStockThresholdBaseQuantity &&
          other.isActive == this.isActive &&
          other.deactivatedAt == this.deactivatedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.version == this.version);
}

class ProductsCompanion extends UpdateCompanion<ProductRow> {
  final Value<String> id;
  final Value<String?> barcode;
  final Value<String> name;
  final Value<String?> imagePath;
  final Value<String?> category;
  final Value<String?> hsnCode;
  final Value<int> costPricePaise;
  final Value<int?> costBasisBaseQuantity;
  final Value<int> defaultSellingPricePaise;
  final Value<String> baseUnit;
  final Value<int> stockBaseQuantity;
  final Value<int> committedBaseQuantity;
  final Value<int?> lowStockThresholdBaseQuantity;
  final Value<bool> isActive;
  final Value<DateTime?> deactivatedAt;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> version;
  final Value<int> rowid;
  const ProductsCompanion({
    this.id = const Value.absent(),
    this.barcode = const Value.absent(),
    this.name = const Value.absent(),
    this.imagePath = const Value.absent(),
    this.category = const Value.absent(),
    this.hsnCode = const Value.absent(),
    this.costPricePaise = const Value.absent(),
    this.costBasisBaseQuantity = const Value.absent(),
    this.defaultSellingPricePaise = const Value.absent(),
    this.baseUnit = const Value.absent(),
    this.stockBaseQuantity = const Value.absent(),
    this.committedBaseQuantity = const Value.absent(),
    this.lowStockThresholdBaseQuantity = const Value.absent(),
    this.isActive = const Value.absent(),
    this.deactivatedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProductsCompanion.insert({
    required String id,
    this.barcode = const Value.absent(),
    required String name,
    this.imagePath = const Value.absent(),
    this.category = const Value.absent(),
    this.hsnCode = const Value.absent(),
    required int costPricePaise,
    this.costBasisBaseQuantity = const Value.absent(),
    required int defaultSellingPricePaise,
    required String baseUnit,
    this.stockBaseQuantity = const Value.absent(),
    this.committedBaseQuantity = const Value.absent(),
    this.lowStockThresholdBaseQuantity = const Value.absent(),
    this.isActive = const Value.absent(),
    this.deactivatedAt = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       costPricePaise = Value(costPricePaise),
       defaultSellingPricePaise = Value(defaultSellingPricePaise),
       baseUnit = Value(baseUnit),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ProductRow> custom({
    Expression<String>? id,
    Expression<String>? barcode,
    Expression<String>? name,
    Expression<String>? imagePath,
    Expression<String>? category,
    Expression<String>? hsnCode,
    Expression<int>? costPricePaise,
    Expression<int>? costBasisBaseQuantity,
    Expression<int>? defaultSellingPricePaise,
    Expression<String>? baseUnit,
    Expression<int>? stockBaseQuantity,
    Expression<int>? committedBaseQuantity,
    Expression<int>? lowStockThresholdBaseQuantity,
    Expression<bool>? isActive,
    Expression<DateTime>? deactivatedAt,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (barcode != null) 'barcode': barcode,
      if (name != null) 'name': name,
      if (imagePath != null) 'image_path': imagePath,
      if (category != null) 'category': category,
      if (hsnCode != null) 'hsn_code': hsnCode,
      if (costPricePaise != null) 'cost_price_paise': costPricePaise,
      if (costBasisBaseQuantity != null)
        'cost_basis_base_quantity': costBasisBaseQuantity,
      if (defaultSellingPricePaise != null)
        'default_selling_price_paise': defaultSellingPricePaise,
      if (baseUnit != null) 'base_unit': baseUnit,
      if (stockBaseQuantity != null) 'stock_base_quantity': stockBaseQuantity,
      if (committedBaseQuantity != null)
        'committed_base_quantity': committedBaseQuantity,
      if (lowStockThresholdBaseQuantity != null)
        'low_stock_threshold_base_quantity': lowStockThresholdBaseQuantity,
      if (isActive != null) 'is_active': isActive,
      if (deactivatedAt != null) 'deactivated_at': deactivatedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProductsCompanion copyWith({
    Value<String>? id,
    Value<String?>? barcode,
    Value<String>? name,
    Value<String?>? imagePath,
    Value<String?>? category,
    Value<String?>? hsnCode,
    Value<int>? costPricePaise,
    Value<int?>? costBasisBaseQuantity,
    Value<int>? defaultSellingPricePaise,
    Value<String>? baseUnit,
    Value<int>? stockBaseQuantity,
    Value<int>? committedBaseQuantity,
    Value<int?>? lowStockThresholdBaseQuantity,
    Value<bool>? isActive,
    Value<DateTime?>? deactivatedAt,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return ProductsCompanion(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      category: category ?? this.category,
      hsnCode: hsnCode ?? this.hsnCode,
      costPricePaise: costPricePaise ?? this.costPricePaise,
      costBasisBaseQuantity:
          costBasisBaseQuantity ?? this.costBasisBaseQuantity,
      defaultSellingPricePaise:
          defaultSellingPricePaise ?? this.defaultSellingPricePaise,
      baseUnit: baseUnit ?? this.baseUnit,
      stockBaseQuantity: stockBaseQuantity ?? this.stockBaseQuantity,
      committedBaseQuantity:
          committedBaseQuantity ?? this.committedBaseQuantity,
      lowStockThresholdBaseQuantity:
          lowStockThresholdBaseQuantity ?? this.lowStockThresholdBaseQuantity,
      isActive: isActive ?? this.isActive,
      deactivatedAt: deactivatedAt ?? this.deactivatedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (barcode.present) {
      map['barcode'] = Variable<String>(barcode.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (imagePath.present) {
      map['image_path'] = Variable<String>(imagePath.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (hsnCode.present) {
      map['hsn_code'] = Variable<String>(hsnCode.value);
    }
    if (costPricePaise.present) {
      map['cost_price_paise'] = Variable<int>(costPricePaise.value);
    }
    if (costBasisBaseQuantity.present) {
      map['cost_basis_base_quantity'] = Variable<int>(
        costBasisBaseQuantity.value,
      );
    }
    if (defaultSellingPricePaise.present) {
      map['default_selling_price_paise'] = Variable<int>(
        defaultSellingPricePaise.value,
      );
    }
    if (baseUnit.present) {
      map['base_unit'] = Variable<String>(baseUnit.value);
    }
    if (stockBaseQuantity.present) {
      map['stock_base_quantity'] = Variable<int>(stockBaseQuantity.value);
    }
    if (committedBaseQuantity.present) {
      map['committed_base_quantity'] = Variable<int>(
        committedBaseQuantity.value,
      );
    }
    if (lowStockThresholdBaseQuantity.present) {
      map['low_stock_threshold_base_quantity'] = Variable<int>(
        lowStockThresholdBaseQuantity.value,
      );
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (deactivatedAt.present) {
      map['deactivated_at'] = Variable<DateTime>(deactivatedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProductsCompanion(')
          ..write('id: $id, ')
          ..write('barcode: $barcode, ')
          ..write('name: $name, ')
          ..write('imagePath: $imagePath, ')
          ..write('category: $category, ')
          ..write('hsnCode: $hsnCode, ')
          ..write('costPricePaise: $costPricePaise, ')
          ..write('costBasisBaseQuantity: $costBasisBaseQuantity, ')
          ..write('defaultSellingPricePaise: $defaultSellingPricePaise, ')
          ..write('baseUnit: $baseUnit, ')
          ..write('stockBaseQuantity: $stockBaseQuantity, ')
          ..write('committedBaseQuantity: $committedBaseQuantity, ')
          ..write(
            'lowStockThresholdBaseQuantity: $lowStockThresholdBaseQuantity, ',
          )
          ..write('isActive: $isActive, ')
          ..write('deactivatedAt: $deactivatedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SellingOptionsTable extends SellingOptions
    with TableInfo<$SellingOptionsTable, SellingOptionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SellingOptionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _productIdMeta = const VerificationMeta(
    'productId',
  );
  @override
  late final GeneratedColumn<String> productId = GeneratedColumn<String>(
    'product_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES products (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseUnitsPerInputUnitMeta =
      const VerificationMeta('baseUnitsPerInputUnit');
  @override
  late final GeneratedColumn<int> baseUnitsPerInputUnit = GeneratedColumn<int>(
    'base_units_per_input_unit',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pricePaiseMeta = const VerificationMeta(
    'pricePaise',
  );
  @override
  late final GeneratedColumn<int> pricePaise = GeneratedColumn<int>(
    'price_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pricedBaseQuantityMeta =
      const VerificationMeta('pricedBaseQuantity');
  @override
  late final GeneratedColumn<int> pricedBaseQuantity = GeneratedColumn<int>(
    'priced_base_quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('fixed'),
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _barcodeMeta = const VerificationMeta(
    'barcode',
  );
  @override
  late final GeneratedColumn<String> barcode = GeneratedColumn<String>(
    'barcode',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    productId,
    label,
    baseUnitsPerInputUnit,
    pricePaise,
    pricedBaseQuantity,
    sortOrder,
    kind,
    isActive,
    barcode,
    version,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'selling_options';
  @override
  VerificationContext validateIntegrity(
    Insertable<SellingOptionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('product_id')) {
      context.handle(
        _productIdMeta,
        productId.isAcceptableOrUnknown(data['product_id']!, _productIdMeta),
      );
    } else if (isInserting) {
      context.missing(_productIdMeta);
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('base_units_per_input_unit')) {
      context.handle(
        _baseUnitsPerInputUnitMeta,
        baseUnitsPerInputUnit.isAcceptableOrUnknown(
          data['base_units_per_input_unit']!,
          _baseUnitsPerInputUnitMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseUnitsPerInputUnitMeta);
    }
    if (data.containsKey('price_paise')) {
      context.handle(
        _pricePaiseMeta,
        pricePaise.isAcceptableOrUnknown(data['price_paise']!, _pricePaiseMeta),
      );
    } else if (isInserting) {
      context.missing(_pricePaiseMeta);
    }
    if (data.containsKey('priced_base_quantity')) {
      context.handle(
        _pricedBaseQuantityMeta,
        pricedBaseQuantity.isAcceptableOrUnknown(
          data['priced_base_quantity']!,
          _pricedBaseQuantityMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_pricedBaseQuantityMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('barcode')) {
      context.handle(
        _barcodeMeta,
        barcode.isAcceptableOrUnknown(data['barcode']!, _barcodeMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SellingOptionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SellingOptionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      productId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}product_id'],
      )!,
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      )!,
      baseUnitsPerInputUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_units_per_input_unit'],
      )!,
      pricePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}price_paise'],
      )!,
      pricedBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}priced_base_quantity'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      barcode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}barcode'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $SellingOptionsTable createAlias(String alias) {
    return $SellingOptionsTable(attachedDatabase, alias);
  }
}

class SellingOptionRow extends DataClass
    implements Insertable<SellingOptionRow> {
  final String id;
  final String productId;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final int sortOrder;
  final String kind;
  final bool isActive;
  final String? barcode;
  final int version;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  const SellingOptionRow({
    required this.id,
    required this.productId,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.sortOrder,
    required this.kind,
    required this.isActive,
    this.barcode,
    required this.version,
    this.createdAt,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['product_id'] = Variable<String>(productId);
    map['label'] = Variable<String>(label);
    map['base_units_per_input_unit'] = Variable<int>(baseUnitsPerInputUnit);
    map['price_paise'] = Variable<int>(pricePaise);
    map['priced_base_quantity'] = Variable<int>(pricedBaseQuantity);
    map['sort_order'] = Variable<int>(sortOrder);
    map['kind'] = Variable<String>(kind);
    map['is_active'] = Variable<bool>(isActive);
    if (!nullToAbsent || barcode != null) {
      map['barcode'] = Variable<String>(barcode);
    }
    map['version'] = Variable<int>(version);
    if (!nullToAbsent || createdAt != null) {
      map['created_at'] = Variable<DateTime>(createdAt);
    }
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<DateTime>(updatedAt);
    }
    return map;
  }

  SellingOptionsCompanion toCompanion(bool nullToAbsent) {
    return SellingOptionsCompanion(
      id: Value(id),
      productId: Value(productId),
      label: Value(label),
      baseUnitsPerInputUnit: Value(baseUnitsPerInputUnit),
      pricePaise: Value(pricePaise),
      pricedBaseQuantity: Value(pricedBaseQuantity),
      sortOrder: Value(sortOrder),
      kind: Value(kind),
      isActive: Value(isActive),
      barcode: barcode == null && nullToAbsent
          ? const Value.absent()
          : Value(barcode),
      version: Value(version),
      createdAt: createdAt == null && nullToAbsent
          ? const Value.absent()
          : Value(createdAt),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory SellingOptionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SellingOptionRow(
      id: serializer.fromJson<String>(json['id']),
      productId: serializer.fromJson<String>(json['productId']),
      label: serializer.fromJson<String>(json['label']),
      baseUnitsPerInputUnit: serializer.fromJson<int>(
        json['baseUnitsPerInputUnit'],
      ),
      pricePaise: serializer.fromJson<int>(json['pricePaise']),
      pricedBaseQuantity: serializer.fromJson<int>(json['pricedBaseQuantity']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      kind: serializer.fromJson<String>(json['kind']),
      isActive: serializer.fromJson<bool>(json['isActive']),
      barcode: serializer.fromJson<String?>(json['barcode']),
      version: serializer.fromJson<int>(json['version']),
      createdAt: serializer.fromJson<DateTime?>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'productId': serializer.toJson<String>(productId),
      'label': serializer.toJson<String>(label),
      'baseUnitsPerInputUnit': serializer.toJson<int>(baseUnitsPerInputUnit),
      'pricePaise': serializer.toJson<int>(pricePaise),
      'pricedBaseQuantity': serializer.toJson<int>(pricedBaseQuantity),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'kind': serializer.toJson<String>(kind),
      'isActive': serializer.toJson<bool>(isActive),
      'barcode': serializer.toJson<String?>(barcode),
      'version': serializer.toJson<int>(version),
      'createdAt': serializer.toJson<DateTime?>(createdAt),
      'updatedAt': serializer.toJson<DateTime?>(updatedAt),
    };
  }

  SellingOptionRow copyWith({
    String? id,
    String? productId,
    String? label,
    int? baseUnitsPerInputUnit,
    int? pricePaise,
    int? pricedBaseQuantity,
    int? sortOrder,
    String? kind,
    bool? isActive,
    Value<String?> barcode = const Value.absent(),
    int? version,
    Value<DateTime?> createdAt = const Value.absent(),
    Value<DateTime?> updatedAt = const Value.absent(),
  }) => SellingOptionRow(
    id: id ?? this.id,
    productId: productId ?? this.productId,
    label: label ?? this.label,
    baseUnitsPerInputUnit: baseUnitsPerInputUnit ?? this.baseUnitsPerInputUnit,
    pricePaise: pricePaise ?? this.pricePaise,
    pricedBaseQuantity: pricedBaseQuantity ?? this.pricedBaseQuantity,
    sortOrder: sortOrder ?? this.sortOrder,
    kind: kind ?? this.kind,
    isActive: isActive ?? this.isActive,
    barcode: barcode.present ? barcode.value : this.barcode,
    version: version ?? this.version,
    createdAt: createdAt.present ? createdAt.value : this.createdAt,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  SellingOptionRow copyWithCompanion(SellingOptionsCompanion data) {
    return SellingOptionRow(
      id: data.id.present ? data.id.value : this.id,
      productId: data.productId.present ? data.productId.value : this.productId,
      label: data.label.present ? data.label.value : this.label,
      baseUnitsPerInputUnit: data.baseUnitsPerInputUnit.present
          ? data.baseUnitsPerInputUnit.value
          : this.baseUnitsPerInputUnit,
      pricePaise: data.pricePaise.present
          ? data.pricePaise.value
          : this.pricePaise,
      pricedBaseQuantity: data.pricedBaseQuantity.present
          ? data.pricedBaseQuantity.value
          : this.pricedBaseQuantity,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      kind: data.kind.present ? data.kind.value : this.kind,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      barcode: data.barcode.present ? data.barcode.value : this.barcode,
      version: data.version.present ? data.version.value : this.version,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SellingOptionRow(')
          ..write('id: $id, ')
          ..write('productId: $productId, ')
          ..write('label: $label, ')
          ..write('baseUnitsPerInputUnit: $baseUnitsPerInputUnit, ')
          ..write('pricePaise: $pricePaise, ')
          ..write('pricedBaseQuantity: $pricedBaseQuantity, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('kind: $kind, ')
          ..write('isActive: $isActive, ')
          ..write('barcode: $barcode, ')
          ..write('version: $version, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    productId,
    label,
    baseUnitsPerInputUnit,
    pricePaise,
    pricedBaseQuantity,
    sortOrder,
    kind,
    isActive,
    barcode,
    version,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SellingOptionRow &&
          other.id == this.id &&
          other.productId == this.productId &&
          other.label == this.label &&
          other.baseUnitsPerInputUnit == this.baseUnitsPerInputUnit &&
          other.pricePaise == this.pricePaise &&
          other.pricedBaseQuantity == this.pricedBaseQuantity &&
          other.sortOrder == this.sortOrder &&
          other.kind == this.kind &&
          other.isActive == this.isActive &&
          other.barcode == this.barcode &&
          other.version == this.version &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class SellingOptionsCompanion extends UpdateCompanion<SellingOptionRow> {
  final Value<String> id;
  final Value<String> productId;
  final Value<String> label;
  final Value<int> baseUnitsPerInputUnit;
  final Value<int> pricePaise;
  final Value<int> pricedBaseQuantity;
  final Value<int> sortOrder;
  final Value<String> kind;
  final Value<bool> isActive;
  final Value<String?> barcode;
  final Value<int> version;
  final Value<DateTime?> createdAt;
  final Value<DateTime?> updatedAt;
  final Value<int> rowid;
  const SellingOptionsCompanion({
    this.id = const Value.absent(),
    this.productId = const Value.absent(),
    this.label = const Value.absent(),
    this.baseUnitsPerInputUnit = const Value.absent(),
    this.pricePaise = const Value.absent(),
    this.pricedBaseQuantity = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.kind = const Value.absent(),
    this.isActive = const Value.absent(),
    this.barcode = const Value.absent(),
    this.version = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SellingOptionsCompanion.insert({
    required String id,
    required String productId,
    required String label,
    required int baseUnitsPerInputUnit,
    required int pricePaise,
    required int pricedBaseQuantity,
    required int sortOrder,
    this.kind = const Value.absent(),
    this.isActive = const Value.absent(),
    this.barcode = const Value.absent(),
    this.version = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       productId = Value(productId),
       label = Value(label),
       baseUnitsPerInputUnit = Value(baseUnitsPerInputUnit),
       pricePaise = Value(pricePaise),
       pricedBaseQuantity = Value(pricedBaseQuantity),
       sortOrder = Value(sortOrder);
  static Insertable<SellingOptionRow> custom({
    Expression<String>? id,
    Expression<String>? productId,
    Expression<String>? label,
    Expression<int>? baseUnitsPerInputUnit,
    Expression<int>? pricePaise,
    Expression<int>? pricedBaseQuantity,
    Expression<int>? sortOrder,
    Expression<String>? kind,
    Expression<bool>? isActive,
    Expression<String>? barcode,
    Expression<int>? version,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (productId != null) 'product_id': productId,
      if (label != null) 'label': label,
      if (baseUnitsPerInputUnit != null)
        'base_units_per_input_unit': baseUnitsPerInputUnit,
      if (pricePaise != null) 'price_paise': pricePaise,
      if (pricedBaseQuantity != null)
        'priced_base_quantity': pricedBaseQuantity,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (kind != null) 'kind': kind,
      if (isActive != null) 'is_active': isActive,
      if (barcode != null) 'barcode': barcode,
      if (version != null) 'version': version,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SellingOptionsCompanion copyWith({
    Value<String>? id,
    Value<String>? productId,
    Value<String>? label,
    Value<int>? baseUnitsPerInputUnit,
    Value<int>? pricePaise,
    Value<int>? pricedBaseQuantity,
    Value<int>? sortOrder,
    Value<String>? kind,
    Value<bool>? isActive,
    Value<String?>? barcode,
    Value<int>? version,
    Value<DateTime?>? createdAt,
    Value<DateTime?>? updatedAt,
    Value<int>? rowid,
  }) {
    return SellingOptionsCompanion(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      label: label ?? this.label,
      baseUnitsPerInputUnit:
          baseUnitsPerInputUnit ?? this.baseUnitsPerInputUnit,
      pricePaise: pricePaise ?? this.pricePaise,
      pricedBaseQuantity: pricedBaseQuantity ?? this.pricedBaseQuantity,
      sortOrder: sortOrder ?? this.sortOrder,
      kind: kind ?? this.kind,
      isActive: isActive ?? this.isActive,
      barcode: barcode ?? this.barcode,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (productId.present) {
      map['product_id'] = Variable<String>(productId.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (baseUnitsPerInputUnit.present) {
      map['base_units_per_input_unit'] = Variable<int>(
        baseUnitsPerInputUnit.value,
      );
    }
    if (pricePaise.present) {
      map['price_paise'] = Variable<int>(pricePaise.value);
    }
    if (pricedBaseQuantity.present) {
      map['priced_base_quantity'] = Variable<int>(pricedBaseQuantity.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (barcode.present) {
      map['barcode'] = Variable<String>(barcode.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SellingOptionsCompanion(')
          ..write('id: $id, ')
          ..write('productId: $productId, ')
          ..write('label: $label, ')
          ..write('baseUnitsPerInputUnit: $baseUnitsPerInputUnit, ')
          ..write('pricePaise: $pricePaise, ')
          ..write('pricedBaseQuantity: $pricedBaseQuantity, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('kind: $kind, ')
          ..write('isActive: $isActive, ')
          ..write('barcode: $barcode, ')
          ..write('version: $version, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StockTransactionsTable extends StockTransactions
    with TableInfo<$StockTransactionsTable, StockTransactionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StockTransactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _productIdMeta = const VerificationMeta(
    'productId',
  );
  @override
  late final GeneratedColumn<String> productId = GeneratedColumn<String>(
    'product_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES products (id)',
    ),
  );
  static const VerificationMeta _deltaBaseQuantityMeta = const VerificationMeta(
    'deltaBaseQuantity',
  );
  @override
  late final GeneratedColumn<int> deltaBaseQuantity = GeneratedColumn<int>(
    'delta_base_quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _receiptKindMeta = const VerificationMeta(
    'receiptKind',
  );
  @override
  late final GeneratedColumn<String> receiptKind = GeneratedColumn<String>(
    'receipt_kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _receiptSellingOptionIdMeta =
      const VerificationMeta('receiptSellingOptionId');
  @override
  late final GeneratedColumn<String> receiptSellingOptionId =
      GeneratedColumn<String>(
        'receipt_selling_option_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _receiptInputQuantityMeta =
      const VerificationMeta('receiptInputQuantity');
  @override
  late final GeneratedColumn<String> receiptInputQuantity =
      GeneratedColumn<String>(
        'receipt_input_quantity',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _receiptInputUnitMeta = const VerificationMeta(
    'receiptInputUnit',
  );
  @override
  late final GeneratedColumn<String> receiptInputUnit = GeneratedColumn<String>(
    'receipt_input_unit',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _receiptUnitLabelMeta = const VerificationMeta(
    'receiptUnitLabel',
  );
  @override
  late final GeneratedColumn<String> receiptUnitLabel = GeneratedColumn<String>(
    'receipt_unit_label',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _receiptUnitBaseQuantityMeta =
      const VerificationMeta('receiptUnitBaseQuantity');
  @override
  late final GeneratedColumn<int> receiptUnitBaseQuantity =
      GeneratedColumn<int>(
        'receipt_unit_base_quantity',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _receiptTotalCostPaiseMeta =
      const VerificationMeta('receiptTotalCostPaise');
  @override
  late final GeneratedColumn<int> receiptTotalCostPaise = GeneratedColumn<int>(
    'receipt_total_cost_paise',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _receiptSellingPricePaiseMeta =
      const VerificationMeta('receiptSellingPricePaise');
  @override
  late final GeneratedColumn<int> receiptSellingPricePaise =
      GeneratedColumn<int>(
        'receipt_selling_price_paise',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _receiptSellingPriceBasisBaseQuantityMeta =
      const VerificationMeta('receiptSellingPriceBasisBaseQuantity');
  @override
  late final GeneratedColumn<int> receiptSellingPriceBasisBaseQuantity =
      GeneratedColumn<int>(
        'receipt_selling_price_basis_base_quantity',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _receiptPrimarySellingOptionIdMeta =
      const VerificationMeta('receiptPrimarySellingOptionId');
  @override
  late final GeneratedColumn<String> receiptPrimarySellingOptionId =
      GeneratedColumn<String>(
        'receipt_primary_selling_option_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    productId,
    deltaBaseQuantity,
    type,
    reason,
    createdAt,
    receiptKind,
    receiptSellingOptionId,
    receiptInputQuantity,
    receiptInputUnit,
    receiptUnitLabel,
    receiptUnitBaseQuantity,
    receiptTotalCostPaise,
    receiptSellingPricePaise,
    receiptSellingPriceBasisBaseQuantity,
    receiptPrimarySellingOptionId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stock_transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<StockTransactionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('product_id')) {
      context.handle(
        _productIdMeta,
        productId.isAcceptableOrUnknown(data['product_id']!, _productIdMeta),
      );
    } else if (isInserting) {
      context.missing(_productIdMeta);
    }
    if (data.containsKey('delta_base_quantity')) {
      context.handle(
        _deltaBaseQuantityMeta,
        deltaBaseQuantity.isAcceptableOrUnknown(
          data['delta_base_quantity']!,
          _deltaBaseQuantityMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_deltaBaseQuantityMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('receipt_kind')) {
      context.handle(
        _receiptKindMeta,
        receiptKind.isAcceptableOrUnknown(
          data['receipt_kind']!,
          _receiptKindMeta,
        ),
      );
    }
    if (data.containsKey('receipt_selling_option_id')) {
      context.handle(
        _receiptSellingOptionIdMeta,
        receiptSellingOptionId.isAcceptableOrUnknown(
          data['receipt_selling_option_id']!,
          _receiptSellingOptionIdMeta,
        ),
      );
    }
    if (data.containsKey('receipt_input_quantity')) {
      context.handle(
        _receiptInputQuantityMeta,
        receiptInputQuantity.isAcceptableOrUnknown(
          data['receipt_input_quantity']!,
          _receiptInputQuantityMeta,
        ),
      );
    }
    if (data.containsKey('receipt_input_unit')) {
      context.handle(
        _receiptInputUnitMeta,
        receiptInputUnit.isAcceptableOrUnknown(
          data['receipt_input_unit']!,
          _receiptInputUnitMeta,
        ),
      );
    }
    if (data.containsKey('receipt_unit_label')) {
      context.handle(
        _receiptUnitLabelMeta,
        receiptUnitLabel.isAcceptableOrUnknown(
          data['receipt_unit_label']!,
          _receiptUnitLabelMeta,
        ),
      );
    }
    if (data.containsKey('receipt_unit_base_quantity')) {
      context.handle(
        _receiptUnitBaseQuantityMeta,
        receiptUnitBaseQuantity.isAcceptableOrUnknown(
          data['receipt_unit_base_quantity']!,
          _receiptUnitBaseQuantityMeta,
        ),
      );
    }
    if (data.containsKey('receipt_total_cost_paise')) {
      context.handle(
        _receiptTotalCostPaiseMeta,
        receiptTotalCostPaise.isAcceptableOrUnknown(
          data['receipt_total_cost_paise']!,
          _receiptTotalCostPaiseMeta,
        ),
      );
    }
    if (data.containsKey('receipt_selling_price_paise')) {
      context.handle(
        _receiptSellingPricePaiseMeta,
        receiptSellingPricePaise.isAcceptableOrUnknown(
          data['receipt_selling_price_paise']!,
          _receiptSellingPricePaiseMeta,
        ),
      );
    }
    if (data.containsKey('receipt_selling_price_basis_base_quantity')) {
      context.handle(
        _receiptSellingPriceBasisBaseQuantityMeta,
        receiptSellingPriceBasisBaseQuantity.isAcceptableOrUnknown(
          data['receipt_selling_price_basis_base_quantity']!,
          _receiptSellingPriceBasisBaseQuantityMeta,
        ),
      );
    }
    if (data.containsKey('receipt_primary_selling_option_id')) {
      context.handle(
        _receiptPrimarySellingOptionIdMeta,
        receiptPrimarySellingOptionId.isAcceptableOrUnknown(
          data['receipt_primary_selling_option_id']!,
          _receiptPrimarySellingOptionIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StockTransactionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StockTransactionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      productId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}product_id'],
      )!,
      deltaBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delta_base_quantity'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      receiptKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_kind'],
      ),
      receiptSellingOptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_selling_option_id'],
      ),
      receiptInputQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_input_quantity'],
      ),
      receiptInputUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_input_unit'],
      ),
      receiptUnitLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_unit_label'],
      ),
      receiptUnitBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}receipt_unit_base_quantity'],
      ),
      receiptTotalCostPaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}receipt_total_cost_paise'],
      ),
      receiptSellingPricePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}receipt_selling_price_paise'],
      ),
      receiptSellingPriceBasisBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}receipt_selling_price_basis_base_quantity'],
      ),
      receiptPrimarySellingOptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_primary_selling_option_id'],
      ),
    );
  }

  @override
  $StockTransactionsTable createAlias(String alias) {
    return $StockTransactionsTable(attachedDatabase, alias);
  }
}

class StockTransactionRow extends DataClass
    implements Insertable<StockTransactionRow> {
  final String id;
  final String productId;
  final int deltaBaseQuantity;
  final String type;
  final String? reason;
  final DateTime createdAt;
  final String? receiptKind;
  final String? receiptSellingOptionId;
  final String? receiptInputQuantity;
  final String? receiptInputUnit;
  final String? receiptUnitLabel;
  final int? receiptUnitBaseQuantity;
  final int? receiptTotalCostPaise;
  final int? receiptSellingPricePaise;
  final int? receiptSellingPriceBasisBaseQuantity;
  final String? receiptPrimarySellingOptionId;
  const StockTransactionRow({
    required this.id,
    required this.productId,
    required this.deltaBaseQuantity,
    required this.type,
    this.reason,
    required this.createdAt,
    this.receiptKind,
    this.receiptSellingOptionId,
    this.receiptInputQuantity,
    this.receiptInputUnit,
    this.receiptUnitLabel,
    this.receiptUnitBaseQuantity,
    this.receiptTotalCostPaise,
    this.receiptSellingPricePaise,
    this.receiptSellingPriceBasisBaseQuantity,
    this.receiptPrimarySellingOptionId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['product_id'] = Variable<String>(productId);
    map['delta_base_quantity'] = Variable<int>(deltaBaseQuantity);
    map['type'] = Variable<String>(type);
    if (!nullToAbsent || reason != null) {
      map['reason'] = Variable<String>(reason);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || receiptKind != null) {
      map['receipt_kind'] = Variable<String>(receiptKind);
    }
    if (!nullToAbsent || receiptSellingOptionId != null) {
      map['receipt_selling_option_id'] = Variable<String>(
        receiptSellingOptionId,
      );
    }
    if (!nullToAbsent || receiptInputQuantity != null) {
      map['receipt_input_quantity'] = Variable<String>(receiptInputQuantity);
    }
    if (!nullToAbsent || receiptInputUnit != null) {
      map['receipt_input_unit'] = Variable<String>(receiptInputUnit);
    }
    if (!nullToAbsent || receiptUnitLabel != null) {
      map['receipt_unit_label'] = Variable<String>(receiptUnitLabel);
    }
    if (!nullToAbsent || receiptUnitBaseQuantity != null) {
      map['receipt_unit_base_quantity'] = Variable<int>(
        receiptUnitBaseQuantity,
      );
    }
    if (!nullToAbsent || receiptTotalCostPaise != null) {
      map['receipt_total_cost_paise'] = Variable<int>(receiptTotalCostPaise);
    }
    if (!nullToAbsent || receiptSellingPricePaise != null) {
      map['receipt_selling_price_paise'] = Variable<int>(
        receiptSellingPricePaise,
      );
    }
    if (!nullToAbsent || receiptSellingPriceBasisBaseQuantity != null) {
      map['receipt_selling_price_basis_base_quantity'] = Variable<int>(
        receiptSellingPriceBasisBaseQuantity,
      );
    }
    if (!nullToAbsent || receiptPrimarySellingOptionId != null) {
      map['receipt_primary_selling_option_id'] = Variable<String>(
        receiptPrimarySellingOptionId,
      );
    }
    return map;
  }

  StockTransactionsCompanion toCompanion(bool nullToAbsent) {
    return StockTransactionsCompanion(
      id: Value(id),
      productId: Value(productId),
      deltaBaseQuantity: Value(deltaBaseQuantity),
      type: Value(type),
      reason: reason == null && nullToAbsent
          ? const Value.absent()
          : Value(reason),
      createdAt: Value(createdAt),
      receiptKind: receiptKind == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptKind),
      receiptSellingOptionId: receiptSellingOptionId == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptSellingOptionId),
      receiptInputQuantity: receiptInputQuantity == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptInputQuantity),
      receiptInputUnit: receiptInputUnit == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptInputUnit),
      receiptUnitLabel: receiptUnitLabel == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptUnitLabel),
      receiptUnitBaseQuantity: receiptUnitBaseQuantity == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptUnitBaseQuantity),
      receiptTotalCostPaise: receiptTotalCostPaise == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptTotalCostPaise),
      receiptSellingPricePaise: receiptSellingPricePaise == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptSellingPricePaise),
      receiptSellingPriceBasisBaseQuantity:
          receiptSellingPriceBasisBaseQuantity == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptSellingPriceBasisBaseQuantity),
      receiptPrimarySellingOptionId:
          receiptPrimarySellingOptionId == null && nullToAbsent
          ? const Value.absent()
          : Value(receiptPrimarySellingOptionId),
    );
  }

  factory StockTransactionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StockTransactionRow(
      id: serializer.fromJson<String>(json['id']),
      productId: serializer.fromJson<String>(json['productId']),
      deltaBaseQuantity: serializer.fromJson<int>(json['deltaBaseQuantity']),
      type: serializer.fromJson<String>(json['type']),
      reason: serializer.fromJson<String?>(json['reason']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      receiptKind: serializer.fromJson<String?>(json['receiptKind']),
      receiptSellingOptionId: serializer.fromJson<String?>(
        json['receiptSellingOptionId'],
      ),
      receiptInputQuantity: serializer.fromJson<String?>(
        json['receiptInputQuantity'],
      ),
      receiptInputUnit: serializer.fromJson<String?>(json['receiptInputUnit']),
      receiptUnitLabel: serializer.fromJson<String?>(json['receiptUnitLabel']),
      receiptUnitBaseQuantity: serializer.fromJson<int?>(
        json['receiptUnitBaseQuantity'],
      ),
      receiptTotalCostPaise: serializer.fromJson<int?>(
        json['receiptTotalCostPaise'],
      ),
      receiptSellingPricePaise: serializer.fromJson<int?>(
        json['receiptSellingPricePaise'],
      ),
      receiptSellingPriceBasisBaseQuantity: serializer.fromJson<int?>(
        json['receiptSellingPriceBasisBaseQuantity'],
      ),
      receiptPrimarySellingOptionId: serializer.fromJson<String?>(
        json['receiptPrimarySellingOptionId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'productId': serializer.toJson<String>(productId),
      'deltaBaseQuantity': serializer.toJson<int>(deltaBaseQuantity),
      'type': serializer.toJson<String>(type),
      'reason': serializer.toJson<String?>(reason),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'receiptKind': serializer.toJson<String?>(receiptKind),
      'receiptSellingOptionId': serializer.toJson<String?>(
        receiptSellingOptionId,
      ),
      'receiptInputQuantity': serializer.toJson<String?>(receiptInputQuantity),
      'receiptInputUnit': serializer.toJson<String?>(receiptInputUnit),
      'receiptUnitLabel': serializer.toJson<String?>(receiptUnitLabel),
      'receiptUnitBaseQuantity': serializer.toJson<int?>(
        receiptUnitBaseQuantity,
      ),
      'receiptTotalCostPaise': serializer.toJson<int?>(receiptTotalCostPaise),
      'receiptSellingPricePaise': serializer.toJson<int?>(
        receiptSellingPricePaise,
      ),
      'receiptSellingPriceBasisBaseQuantity': serializer.toJson<int?>(
        receiptSellingPriceBasisBaseQuantity,
      ),
      'receiptPrimarySellingOptionId': serializer.toJson<String?>(
        receiptPrimarySellingOptionId,
      ),
    };
  }

  StockTransactionRow copyWith({
    String? id,
    String? productId,
    int? deltaBaseQuantity,
    String? type,
    Value<String?> reason = const Value.absent(),
    DateTime? createdAt,
    Value<String?> receiptKind = const Value.absent(),
    Value<String?> receiptSellingOptionId = const Value.absent(),
    Value<String?> receiptInputQuantity = const Value.absent(),
    Value<String?> receiptInputUnit = const Value.absent(),
    Value<String?> receiptUnitLabel = const Value.absent(),
    Value<int?> receiptUnitBaseQuantity = const Value.absent(),
    Value<int?> receiptTotalCostPaise = const Value.absent(),
    Value<int?> receiptSellingPricePaise = const Value.absent(),
    Value<int?> receiptSellingPriceBasisBaseQuantity = const Value.absent(),
    Value<String?> receiptPrimarySellingOptionId = const Value.absent(),
  }) => StockTransactionRow(
    id: id ?? this.id,
    productId: productId ?? this.productId,
    deltaBaseQuantity: deltaBaseQuantity ?? this.deltaBaseQuantity,
    type: type ?? this.type,
    reason: reason.present ? reason.value : this.reason,
    createdAt: createdAt ?? this.createdAt,
    receiptKind: receiptKind.present ? receiptKind.value : this.receiptKind,
    receiptSellingOptionId: receiptSellingOptionId.present
        ? receiptSellingOptionId.value
        : this.receiptSellingOptionId,
    receiptInputQuantity: receiptInputQuantity.present
        ? receiptInputQuantity.value
        : this.receiptInputQuantity,
    receiptInputUnit: receiptInputUnit.present
        ? receiptInputUnit.value
        : this.receiptInputUnit,
    receiptUnitLabel: receiptUnitLabel.present
        ? receiptUnitLabel.value
        : this.receiptUnitLabel,
    receiptUnitBaseQuantity: receiptUnitBaseQuantity.present
        ? receiptUnitBaseQuantity.value
        : this.receiptUnitBaseQuantity,
    receiptTotalCostPaise: receiptTotalCostPaise.present
        ? receiptTotalCostPaise.value
        : this.receiptTotalCostPaise,
    receiptSellingPricePaise: receiptSellingPricePaise.present
        ? receiptSellingPricePaise.value
        : this.receiptSellingPricePaise,
    receiptSellingPriceBasisBaseQuantity:
        receiptSellingPriceBasisBaseQuantity.present
        ? receiptSellingPriceBasisBaseQuantity.value
        : this.receiptSellingPriceBasisBaseQuantity,
    receiptPrimarySellingOptionId: receiptPrimarySellingOptionId.present
        ? receiptPrimarySellingOptionId.value
        : this.receiptPrimarySellingOptionId,
  );
  StockTransactionRow copyWithCompanion(StockTransactionsCompanion data) {
    return StockTransactionRow(
      id: data.id.present ? data.id.value : this.id,
      productId: data.productId.present ? data.productId.value : this.productId,
      deltaBaseQuantity: data.deltaBaseQuantity.present
          ? data.deltaBaseQuantity.value
          : this.deltaBaseQuantity,
      type: data.type.present ? data.type.value : this.type,
      reason: data.reason.present ? data.reason.value : this.reason,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      receiptKind: data.receiptKind.present
          ? data.receiptKind.value
          : this.receiptKind,
      receiptSellingOptionId: data.receiptSellingOptionId.present
          ? data.receiptSellingOptionId.value
          : this.receiptSellingOptionId,
      receiptInputQuantity: data.receiptInputQuantity.present
          ? data.receiptInputQuantity.value
          : this.receiptInputQuantity,
      receiptInputUnit: data.receiptInputUnit.present
          ? data.receiptInputUnit.value
          : this.receiptInputUnit,
      receiptUnitLabel: data.receiptUnitLabel.present
          ? data.receiptUnitLabel.value
          : this.receiptUnitLabel,
      receiptUnitBaseQuantity: data.receiptUnitBaseQuantity.present
          ? data.receiptUnitBaseQuantity.value
          : this.receiptUnitBaseQuantity,
      receiptTotalCostPaise: data.receiptTotalCostPaise.present
          ? data.receiptTotalCostPaise.value
          : this.receiptTotalCostPaise,
      receiptSellingPricePaise: data.receiptSellingPricePaise.present
          ? data.receiptSellingPricePaise.value
          : this.receiptSellingPricePaise,
      receiptSellingPriceBasisBaseQuantity:
          data.receiptSellingPriceBasisBaseQuantity.present
          ? data.receiptSellingPriceBasisBaseQuantity.value
          : this.receiptSellingPriceBasisBaseQuantity,
      receiptPrimarySellingOptionId: data.receiptPrimarySellingOptionId.present
          ? data.receiptPrimarySellingOptionId.value
          : this.receiptPrimarySellingOptionId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StockTransactionRow(')
          ..write('id: $id, ')
          ..write('productId: $productId, ')
          ..write('deltaBaseQuantity: $deltaBaseQuantity, ')
          ..write('type: $type, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt, ')
          ..write('receiptKind: $receiptKind, ')
          ..write('receiptSellingOptionId: $receiptSellingOptionId, ')
          ..write('receiptInputQuantity: $receiptInputQuantity, ')
          ..write('receiptInputUnit: $receiptInputUnit, ')
          ..write('receiptUnitLabel: $receiptUnitLabel, ')
          ..write('receiptUnitBaseQuantity: $receiptUnitBaseQuantity, ')
          ..write('receiptTotalCostPaise: $receiptTotalCostPaise, ')
          ..write('receiptSellingPricePaise: $receiptSellingPricePaise, ')
          ..write(
            'receiptSellingPriceBasisBaseQuantity: $receiptSellingPriceBasisBaseQuantity, ',
          )
          ..write(
            'receiptPrimarySellingOptionId: $receiptPrimarySellingOptionId',
          )
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    productId,
    deltaBaseQuantity,
    type,
    reason,
    createdAt,
    receiptKind,
    receiptSellingOptionId,
    receiptInputQuantity,
    receiptInputUnit,
    receiptUnitLabel,
    receiptUnitBaseQuantity,
    receiptTotalCostPaise,
    receiptSellingPricePaise,
    receiptSellingPriceBasisBaseQuantity,
    receiptPrimarySellingOptionId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StockTransactionRow &&
          other.id == this.id &&
          other.productId == this.productId &&
          other.deltaBaseQuantity == this.deltaBaseQuantity &&
          other.type == this.type &&
          other.reason == this.reason &&
          other.createdAt == this.createdAt &&
          other.receiptKind == this.receiptKind &&
          other.receiptSellingOptionId == this.receiptSellingOptionId &&
          other.receiptInputQuantity == this.receiptInputQuantity &&
          other.receiptInputUnit == this.receiptInputUnit &&
          other.receiptUnitLabel == this.receiptUnitLabel &&
          other.receiptUnitBaseQuantity == this.receiptUnitBaseQuantity &&
          other.receiptTotalCostPaise == this.receiptTotalCostPaise &&
          other.receiptSellingPricePaise == this.receiptSellingPricePaise &&
          other.receiptSellingPriceBasisBaseQuantity ==
              this.receiptSellingPriceBasisBaseQuantity &&
          other.receiptPrimarySellingOptionId ==
              this.receiptPrimarySellingOptionId);
}

class StockTransactionsCompanion extends UpdateCompanion<StockTransactionRow> {
  final Value<String> id;
  final Value<String> productId;
  final Value<int> deltaBaseQuantity;
  final Value<String> type;
  final Value<String?> reason;
  final Value<DateTime> createdAt;
  final Value<String?> receiptKind;
  final Value<String?> receiptSellingOptionId;
  final Value<String?> receiptInputQuantity;
  final Value<String?> receiptInputUnit;
  final Value<String?> receiptUnitLabel;
  final Value<int?> receiptUnitBaseQuantity;
  final Value<int?> receiptTotalCostPaise;
  final Value<int?> receiptSellingPricePaise;
  final Value<int?> receiptSellingPriceBasisBaseQuantity;
  final Value<String?> receiptPrimarySellingOptionId;
  final Value<int> rowid;
  const StockTransactionsCompanion({
    this.id = const Value.absent(),
    this.productId = const Value.absent(),
    this.deltaBaseQuantity = const Value.absent(),
    this.type = const Value.absent(),
    this.reason = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.receiptKind = const Value.absent(),
    this.receiptSellingOptionId = const Value.absent(),
    this.receiptInputQuantity = const Value.absent(),
    this.receiptInputUnit = const Value.absent(),
    this.receiptUnitLabel = const Value.absent(),
    this.receiptUnitBaseQuantity = const Value.absent(),
    this.receiptTotalCostPaise = const Value.absent(),
    this.receiptSellingPricePaise = const Value.absent(),
    this.receiptSellingPriceBasisBaseQuantity = const Value.absent(),
    this.receiptPrimarySellingOptionId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StockTransactionsCompanion.insert({
    required String id,
    required String productId,
    required int deltaBaseQuantity,
    required String type,
    this.reason = const Value.absent(),
    required DateTime createdAt,
    this.receiptKind = const Value.absent(),
    this.receiptSellingOptionId = const Value.absent(),
    this.receiptInputQuantity = const Value.absent(),
    this.receiptInputUnit = const Value.absent(),
    this.receiptUnitLabel = const Value.absent(),
    this.receiptUnitBaseQuantity = const Value.absent(),
    this.receiptTotalCostPaise = const Value.absent(),
    this.receiptSellingPricePaise = const Value.absent(),
    this.receiptSellingPriceBasisBaseQuantity = const Value.absent(),
    this.receiptPrimarySellingOptionId = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       productId = Value(productId),
       deltaBaseQuantity = Value(deltaBaseQuantity),
       type = Value(type),
       createdAt = Value(createdAt);
  static Insertable<StockTransactionRow> custom({
    Expression<String>? id,
    Expression<String>? productId,
    Expression<int>? deltaBaseQuantity,
    Expression<String>? type,
    Expression<String>? reason,
    Expression<DateTime>? createdAt,
    Expression<String>? receiptKind,
    Expression<String>? receiptSellingOptionId,
    Expression<String>? receiptInputQuantity,
    Expression<String>? receiptInputUnit,
    Expression<String>? receiptUnitLabel,
    Expression<int>? receiptUnitBaseQuantity,
    Expression<int>? receiptTotalCostPaise,
    Expression<int>? receiptSellingPricePaise,
    Expression<int>? receiptSellingPriceBasisBaseQuantity,
    Expression<String>? receiptPrimarySellingOptionId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (productId != null) 'product_id': productId,
      if (deltaBaseQuantity != null) 'delta_base_quantity': deltaBaseQuantity,
      if (type != null) 'type': type,
      if (reason != null) 'reason': reason,
      if (createdAt != null) 'created_at': createdAt,
      if (receiptKind != null) 'receipt_kind': receiptKind,
      if (receiptSellingOptionId != null)
        'receipt_selling_option_id': receiptSellingOptionId,
      if (receiptInputQuantity != null)
        'receipt_input_quantity': receiptInputQuantity,
      if (receiptInputUnit != null) 'receipt_input_unit': receiptInputUnit,
      if (receiptUnitLabel != null) 'receipt_unit_label': receiptUnitLabel,
      if (receiptUnitBaseQuantity != null)
        'receipt_unit_base_quantity': receiptUnitBaseQuantity,
      if (receiptTotalCostPaise != null)
        'receipt_total_cost_paise': receiptTotalCostPaise,
      if (receiptSellingPricePaise != null)
        'receipt_selling_price_paise': receiptSellingPricePaise,
      if (receiptSellingPriceBasisBaseQuantity != null)
        'receipt_selling_price_basis_base_quantity':
            receiptSellingPriceBasisBaseQuantity,
      if (receiptPrimarySellingOptionId != null)
        'receipt_primary_selling_option_id': receiptPrimarySellingOptionId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StockTransactionsCompanion copyWith({
    Value<String>? id,
    Value<String>? productId,
    Value<int>? deltaBaseQuantity,
    Value<String>? type,
    Value<String?>? reason,
    Value<DateTime>? createdAt,
    Value<String?>? receiptKind,
    Value<String?>? receiptSellingOptionId,
    Value<String?>? receiptInputQuantity,
    Value<String?>? receiptInputUnit,
    Value<String?>? receiptUnitLabel,
    Value<int?>? receiptUnitBaseQuantity,
    Value<int?>? receiptTotalCostPaise,
    Value<int?>? receiptSellingPricePaise,
    Value<int?>? receiptSellingPriceBasisBaseQuantity,
    Value<String?>? receiptPrimarySellingOptionId,
    Value<int>? rowid,
  }) {
    return StockTransactionsCompanion(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      deltaBaseQuantity: deltaBaseQuantity ?? this.deltaBaseQuantity,
      type: type ?? this.type,
      reason: reason ?? this.reason,
      createdAt: createdAt ?? this.createdAt,
      receiptKind: receiptKind ?? this.receiptKind,
      receiptSellingOptionId:
          receiptSellingOptionId ?? this.receiptSellingOptionId,
      receiptInputQuantity: receiptInputQuantity ?? this.receiptInputQuantity,
      receiptInputUnit: receiptInputUnit ?? this.receiptInputUnit,
      receiptUnitLabel: receiptUnitLabel ?? this.receiptUnitLabel,
      receiptUnitBaseQuantity:
          receiptUnitBaseQuantity ?? this.receiptUnitBaseQuantity,
      receiptTotalCostPaise:
          receiptTotalCostPaise ?? this.receiptTotalCostPaise,
      receiptSellingPricePaise:
          receiptSellingPricePaise ?? this.receiptSellingPricePaise,
      receiptSellingPriceBasisBaseQuantity:
          receiptSellingPriceBasisBaseQuantity ??
          this.receiptSellingPriceBasisBaseQuantity,
      receiptPrimarySellingOptionId:
          receiptPrimarySellingOptionId ?? this.receiptPrimarySellingOptionId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (productId.present) {
      map['product_id'] = Variable<String>(productId.value);
    }
    if (deltaBaseQuantity.present) {
      map['delta_base_quantity'] = Variable<int>(deltaBaseQuantity.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (receiptKind.present) {
      map['receipt_kind'] = Variable<String>(receiptKind.value);
    }
    if (receiptSellingOptionId.present) {
      map['receipt_selling_option_id'] = Variable<String>(
        receiptSellingOptionId.value,
      );
    }
    if (receiptInputQuantity.present) {
      map['receipt_input_quantity'] = Variable<String>(
        receiptInputQuantity.value,
      );
    }
    if (receiptInputUnit.present) {
      map['receipt_input_unit'] = Variable<String>(receiptInputUnit.value);
    }
    if (receiptUnitLabel.present) {
      map['receipt_unit_label'] = Variable<String>(receiptUnitLabel.value);
    }
    if (receiptUnitBaseQuantity.present) {
      map['receipt_unit_base_quantity'] = Variable<int>(
        receiptUnitBaseQuantity.value,
      );
    }
    if (receiptTotalCostPaise.present) {
      map['receipt_total_cost_paise'] = Variable<int>(
        receiptTotalCostPaise.value,
      );
    }
    if (receiptSellingPricePaise.present) {
      map['receipt_selling_price_paise'] = Variable<int>(
        receiptSellingPricePaise.value,
      );
    }
    if (receiptSellingPriceBasisBaseQuantity.present) {
      map['receipt_selling_price_basis_base_quantity'] = Variable<int>(
        receiptSellingPriceBasisBaseQuantity.value,
      );
    }
    if (receiptPrimarySellingOptionId.present) {
      map['receipt_primary_selling_option_id'] = Variable<String>(
        receiptPrimarySellingOptionId.value,
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StockTransactionsCompanion(')
          ..write('id: $id, ')
          ..write('productId: $productId, ')
          ..write('deltaBaseQuantity: $deltaBaseQuantity, ')
          ..write('type: $type, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt, ')
          ..write('receiptKind: $receiptKind, ')
          ..write('receiptSellingOptionId: $receiptSellingOptionId, ')
          ..write('receiptInputQuantity: $receiptInputQuantity, ')
          ..write('receiptInputUnit: $receiptInputUnit, ')
          ..write('receiptUnitLabel: $receiptUnitLabel, ')
          ..write('receiptUnitBaseQuantity: $receiptUnitBaseQuantity, ')
          ..write('receiptTotalCostPaise: $receiptTotalCostPaise, ')
          ..write('receiptSellingPricePaise: $receiptSellingPricePaise, ')
          ..write(
            'receiptSellingPriceBasisBaseQuantity: $receiptSellingPriceBasisBaseQuantity, ',
          )
          ..write(
            'receiptPrimarySellingOptionId: $receiptPrimarySellingOptionId, ',
          )
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BillsTable extends Bills with TableInfo<$BillsTable, BillRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BillsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _numberMeta = const VerificationMeta('number');
  @override
  late final GeneratedColumn<int> number = GeneratedColumn<int>(
    'number',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _localOrdinalMeta = const VerificationMeta(
    'localOrdinal',
  );
  @override
  late final GeneratedColumn<int> localOrdinal = GeneratedColumn<int>(
    'local_ordinal',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<DateTime> completedAt = GeneratedColumn<DateTime>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverVersionMeta = const VerificationMeta(
    'serverVersion',
  );
  @override
  late final GeneratedColumn<int> serverVersion = GeneratedColumn<int>(
    'server_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _projectedServerVersionMeta =
      const VerificationMeta('projectedServerVersion');
  @override
  late final GeneratedColumn<int> projectedServerVersion = GeneratedColumn<int>(
    'projected_server_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _creatorUserIdMeta = const VerificationMeta(
    'creatorUserId',
  );
  @override
  late final GeneratedColumn<String> creatorUserId = GeneratedColumn<String>(
    'creator_user_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ownerDeviceIdMeta = const VerificationMeta(
    'ownerDeviceId',
  );
  @override
  late final GeneratedColumn<String> ownerDeviceId = GeneratedColumn<String>(
    'owner_device_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastDeviceSequenceMeta =
      const VerificationMeta('lastDeviceSequence');
  @override
  late final GeneratedColumn<int> lastDeviceSequence = GeneratedColumn<int>(
    'last_device_sequence',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncStateMeta = const VerificationMeta(
    'syncState',
  );
  @override
  late final GeneratedColumn<String> syncState = GeneratedColumn<String>(
    'sync_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('synced'),
  );
  static const VerificationMeta _syncErrorCodeMeta = const VerificationMeta(
    'syncErrorCode',
  );
  @override
  late final GeneratedColumn<String> syncErrorCode = GeneratedColumn<String>(
    'sync_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastLocalAtMeta = const VerificationMeta(
    'lastLocalAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastLocalAt = GeneratedColumn<DateTime>(
    'last_local_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastServerAtMeta = const VerificationMeta(
    'lastServerAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastServerAt = GeneratedColumn<DateTime>(
    'last_server_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storeId,
    number,
    localOrdinal,
    status,
    createdAt,
    updatedAt,
    completedAt,
    displayName,
    serverVersion,
    projectedServerVersion,
    creatorUserId,
    ownerDeviceId,
    lastDeviceSequence,
    syncState,
    syncErrorCode,
    lastLocalAt,
    lastServerAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bills';
  @override
  VerificationContext validateIntegrity(
    Insertable<BillRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    }
    if (data.containsKey('number')) {
      context.handle(
        _numberMeta,
        number.isAcceptableOrUnknown(data['number']!, _numberMeta),
      );
    }
    if (data.containsKey('local_ordinal')) {
      context.handle(
        _localOrdinalMeta,
        localOrdinal.isAcceptableOrUnknown(
          data['local_ordinal']!,
          _localOrdinalMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    }
    if (data.containsKey('server_version')) {
      context.handle(
        _serverVersionMeta,
        serverVersion.isAcceptableOrUnknown(
          data['server_version']!,
          _serverVersionMeta,
        ),
      );
    }
    if (data.containsKey('projected_server_version')) {
      context.handle(
        _projectedServerVersionMeta,
        projectedServerVersion.isAcceptableOrUnknown(
          data['projected_server_version']!,
          _projectedServerVersionMeta,
        ),
      );
    }
    if (data.containsKey('creator_user_id')) {
      context.handle(
        _creatorUserIdMeta,
        creatorUserId.isAcceptableOrUnknown(
          data['creator_user_id']!,
          _creatorUserIdMeta,
        ),
      );
    }
    if (data.containsKey('owner_device_id')) {
      context.handle(
        _ownerDeviceIdMeta,
        ownerDeviceId.isAcceptableOrUnknown(
          data['owner_device_id']!,
          _ownerDeviceIdMeta,
        ),
      );
    }
    if (data.containsKey('last_device_sequence')) {
      context.handle(
        _lastDeviceSequenceMeta,
        lastDeviceSequence.isAcceptableOrUnknown(
          data['last_device_sequence']!,
          _lastDeviceSequenceMeta,
        ),
      );
    }
    if (data.containsKey('sync_state')) {
      context.handle(
        _syncStateMeta,
        syncState.isAcceptableOrUnknown(data['sync_state']!, _syncStateMeta),
      );
    }
    if (data.containsKey('sync_error_code')) {
      context.handle(
        _syncErrorCodeMeta,
        syncErrorCode.isAcceptableOrUnknown(
          data['sync_error_code']!,
          _syncErrorCodeMeta,
        ),
      );
    }
    if (data.containsKey('last_local_at')) {
      context.handle(
        _lastLocalAtMeta,
        lastLocalAt.isAcceptableOrUnknown(
          data['last_local_at']!,
          _lastLocalAtMeta,
        ),
      );
    }
    if (data.containsKey('last_server_at')) {
      context.handle(
        _lastServerAtMeta,
        lastServerAt.isAcceptableOrUnknown(
          data['last_server_at']!,
          _lastServerAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {storeId, localOrdinal},
  ];
  @override
  BillRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BillRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      number: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}number'],
      ),
      localOrdinal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_ordinal'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}completed_at'],
      ),
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      ),
      serverVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_version'],
      )!,
      projectedServerVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}projected_server_version'],
      )!,
      creatorUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creator_user_id'],
      ),
      ownerDeviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_device_id'],
      ),
      lastDeviceSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_device_sequence'],
      ),
      syncState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_state'],
      )!,
      syncErrorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_error_code'],
      ),
      lastLocalAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_local_at'],
      ),
      lastServerAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_server_at'],
      ),
    );
  }

  @override
  $BillsTable createAlias(String alias) {
    return $BillsTable(attachedDatabase, alias);
  }
}

class BillRow extends DataClass implements Insertable<BillRow> {
  final String id;
  final String storeId;
  final int? number;
  final int? localOrdinal;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final String? displayName;
  final int serverVersion;
  final int projectedServerVersion;
  final String? creatorUserId;
  final String? ownerDeviceId;
  final int? lastDeviceSequence;
  final String syncState;
  final String? syncErrorCode;
  final DateTime? lastLocalAt;
  final DateTime? lastServerAt;
  const BillRow({
    required this.id,
    required this.storeId,
    this.number,
    this.localOrdinal,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.displayName,
    required this.serverVersion,
    required this.projectedServerVersion,
    this.creatorUserId,
    this.ownerDeviceId,
    this.lastDeviceSequence,
    required this.syncState,
    this.syncErrorCode,
    this.lastLocalAt,
    this.lastServerAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['store_id'] = Variable<String>(storeId);
    if (!nullToAbsent || number != null) {
      map['number'] = Variable<int>(number);
    }
    if (!nullToAbsent || localOrdinal != null) {
      map['local_ordinal'] = Variable<int>(localOrdinal);
    }
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<DateTime>(completedAt);
    }
    if (!nullToAbsent || displayName != null) {
      map['display_name'] = Variable<String>(displayName);
    }
    map['server_version'] = Variable<int>(serverVersion);
    map['projected_server_version'] = Variable<int>(projectedServerVersion);
    if (!nullToAbsent || creatorUserId != null) {
      map['creator_user_id'] = Variable<String>(creatorUserId);
    }
    if (!nullToAbsent || ownerDeviceId != null) {
      map['owner_device_id'] = Variable<String>(ownerDeviceId);
    }
    if (!nullToAbsent || lastDeviceSequence != null) {
      map['last_device_sequence'] = Variable<int>(lastDeviceSequence);
    }
    map['sync_state'] = Variable<String>(syncState);
    if (!nullToAbsent || syncErrorCode != null) {
      map['sync_error_code'] = Variable<String>(syncErrorCode);
    }
    if (!nullToAbsent || lastLocalAt != null) {
      map['last_local_at'] = Variable<DateTime>(lastLocalAt);
    }
    if (!nullToAbsent || lastServerAt != null) {
      map['last_server_at'] = Variable<DateTime>(lastServerAt);
    }
    return map;
  }

  BillsCompanion toCompanion(bool nullToAbsent) {
    return BillsCompanion(
      id: Value(id),
      storeId: Value(storeId),
      number: number == null && nullToAbsent
          ? const Value.absent()
          : Value(number),
      localOrdinal: localOrdinal == null && nullToAbsent
          ? const Value.absent()
          : Value(localOrdinal),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
      displayName: displayName == null && nullToAbsent
          ? const Value.absent()
          : Value(displayName),
      serverVersion: Value(serverVersion),
      projectedServerVersion: Value(projectedServerVersion),
      creatorUserId: creatorUserId == null && nullToAbsent
          ? const Value.absent()
          : Value(creatorUserId),
      ownerDeviceId: ownerDeviceId == null && nullToAbsent
          ? const Value.absent()
          : Value(ownerDeviceId),
      lastDeviceSequence: lastDeviceSequence == null && nullToAbsent
          ? const Value.absent()
          : Value(lastDeviceSequence),
      syncState: Value(syncState),
      syncErrorCode: syncErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(syncErrorCode),
      lastLocalAt: lastLocalAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastLocalAt),
      lastServerAt: lastServerAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastServerAt),
    );
  }

  factory BillRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BillRow(
      id: serializer.fromJson<String>(json['id']),
      storeId: serializer.fromJson<String>(json['storeId']),
      number: serializer.fromJson<int?>(json['number']),
      localOrdinal: serializer.fromJson<int?>(json['localOrdinal']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      completedAt: serializer.fromJson<DateTime?>(json['completedAt']),
      displayName: serializer.fromJson<String?>(json['displayName']),
      serverVersion: serializer.fromJson<int>(json['serverVersion']),
      projectedServerVersion: serializer.fromJson<int>(
        json['projectedServerVersion'],
      ),
      creatorUserId: serializer.fromJson<String?>(json['creatorUserId']),
      ownerDeviceId: serializer.fromJson<String?>(json['ownerDeviceId']),
      lastDeviceSequence: serializer.fromJson<int?>(json['lastDeviceSequence']),
      syncState: serializer.fromJson<String>(json['syncState']),
      syncErrorCode: serializer.fromJson<String?>(json['syncErrorCode']),
      lastLocalAt: serializer.fromJson<DateTime?>(json['lastLocalAt']),
      lastServerAt: serializer.fromJson<DateTime?>(json['lastServerAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'storeId': serializer.toJson<String>(storeId),
      'number': serializer.toJson<int?>(number),
      'localOrdinal': serializer.toJson<int?>(localOrdinal),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'completedAt': serializer.toJson<DateTime?>(completedAt),
      'displayName': serializer.toJson<String?>(displayName),
      'serverVersion': serializer.toJson<int>(serverVersion),
      'projectedServerVersion': serializer.toJson<int>(projectedServerVersion),
      'creatorUserId': serializer.toJson<String?>(creatorUserId),
      'ownerDeviceId': serializer.toJson<String?>(ownerDeviceId),
      'lastDeviceSequence': serializer.toJson<int?>(lastDeviceSequence),
      'syncState': serializer.toJson<String>(syncState),
      'syncErrorCode': serializer.toJson<String?>(syncErrorCode),
      'lastLocalAt': serializer.toJson<DateTime?>(lastLocalAt),
      'lastServerAt': serializer.toJson<DateTime?>(lastServerAt),
    };
  }

  BillRow copyWith({
    String? id,
    String? storeId,
    Value<int?> number = const Value.absent(),
    Value<int?> localOrdinal = const Value.absent(),
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> completedAt = const Value.absent(),
    Value<String?> displayName = const Value.absent(),
    int? serverVersion,
    int? projectedServerVersion,
    Value<String?> creatorUserId = const Value.absent(),
    Value<String?> ownerDeviceId = const Value.absent(),
    Value<int?> lastDeviceSequence = const Value.absent(),
    String? syncState,
    Value<String?> syncErrorCode = const Value.absent(),
    Value<DateTime?> lastLocalAt = const Value.absent(),
    Value<DateTime?> lastServerAt = const Value.absent(),
  }) => BillRow(
    id: id ?? this.id,
    storeId: storeId ?? this.storeId,
    number: number.present ? number.value : this.number,
    localOrdinal: localOrdinal.present ? localOrdinal.value : this.localOrdinal,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
    displayName: displayName.present ? displayName.value : this.displayName,
    serverVersion: serverVersion ?? this.serverVersion,
    projectedServerVersion:
        projectedServerVersion ?? this.projectedServerVersion,
    creatorUserId: creatorUserId.present
        ? creatorUserId.value
        : this.creatorUserId,
    ownerDeviceId: ownerDeviceId.present
        ? ownerDeviceId.value
        : this.ownerDeviceId,
    lastDeviceSequence: lastDeviceSequence.present
        ? lastDeviceSequence.value
        : this.lastDeviceSequence,
    syncState: syncState ?? this.syncState,
    syncErrorCode: syncErrorCode.present
        ? syncErrorCode.value
        : this.syncErrorCode,
    lastLocalAt: lastLocalAt.present ? lastLocalAt.value : this.lastLocalAt,
    lastServerAt: lastServerAt.present ? lastServerAt.value : this.lastServerAt,
  );
  BillRow copyWithCompanion(BillsCompanion data) {
    return BillRow(
      id: data.id.present ? data.id.value : this.id,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      number: data.number.present ? data.number.value : this.number,
      localOrdinal: data.localOrdinal.present
          ? data.localOrdinal.value
          : this.localOrdinal,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      serverVersion: data.serverVersion.present
          ? data.serverVersion.value
          : this.serverVersion,
      projectedServerVersion: data.projectedServerVersion.present
          ? data.projectedServerVersion.value
          : this.projectedServerVersion,
      creatorUserId: data.creatorUserId.present
          ? data.creatorUserId.value
          : this.creatorUserId,
      ownerDeviceId: data.ownerDeviceId.present
          ? data.ownerDeviceId.value
          : this.ownerDeviceId,
      lastDeviceSequence: data.lastDeviceSequence.present
          ? data.lastDeviceSequence.value
          : this.lastDeviceSequence,
      syncState: data.syncState.present ? data.syncState.value : this.syncState,
      syncErrorCode: data.syncErrorCode.present
          ? data.syncErrorCode.value
          : this.syncErrorCode,
      lastLocalAt: data.lastLocalAt.present
          ? data.lastLocalAt.value
          : this.lastLocalAt,
      lastServerAt: data.lastServerAt.present
          ? data.lastServerAt.value
          : this.lastServerAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BillRow(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('number: $number, ')
          ..write('localOrdinal: $localOrdinal, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('displayName: $displayName, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('projectedServerVersion: $projectedServerVersion, ')
          ..write('creatorUserId: $creatorUserId, ')
          ..write('ownerDeviceId: $ownerDeviceId, ')
          ..write('lastDeviceSequence: $lastDeviceSequence, ')
          ..write('syncState: $syncState, ')
          ..write('syncErrorCode: $syncErrorCode, ')
          ..write('lastLocalAt: $lastLocalAt, ')
          ..write('lastServerAt: $lastServerAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    storeId,
    number,
    localOrdinal,
    status,
    createdAt,
    updatedAt,
    completedAt,
    displayName,
    serverVersion,
    projectedServerVersion,
    creatorUserId,
    ownerDeviceId,
    lastDeviceSequence,
    syncState,
    syncErrorCode,
    lastLocalAt,
    lastServerAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BillRow &&
          other.id == this.id &&
          other.storeId == this.storeId &&
          other.number == this.number &&
          other.localOrdinal == this.localOrdinal &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.completedAt == this.completedAt &&
          other.displayName == this.displayName &&
          other.serverVersion == this.serverVersion &&
          other.projectedServerVersion == this.projectedServerVersion &&
          other.creatorUserId == this.creatorUserId &&
          other.ownerDeviceId == this.ownerDeviceId &&
          other.lastDeviceSequence == this.lastDeviceSequence &&
          other.syncState == this.syncState &&
          other.syncErrorCode == this.syncErrorCode &&
          other.lastLocalAt == this.lastLocalAt &&
          other.lastServerAt == this.lastServerAt);
}

class BillsCompanion extends UpdateCompanion<BillRow> {
  final Value<String> id;
  final Value<String> storeId;
  final Value<int?> number;
  final Value<int?> localOrdinal;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> completedAt;
  final Value<String?> displayName;
  final Value<int> serverVersion;
  final Value<int> projectedServerVersion;
  final Value<String?> creatorUserId;
  final Value<String?> ownerDeviceId;
  final Value<int?> lastDeviceSequence;
  final Value<String> syncState;
  final Value<String?> syncErrorCode;
  final Value<DateTime?> lastLocalAt;
  final Value<DateTime?> lastServerAt;
  final Value<int> rowid;
  const BillsCompanion({
    this.id = const Value.absent(),
    this.storeId = const Value.absent(),
    this.number = const Value.absent(),
    this.localOrdinal = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.displayName = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.projectedServerVersion = const Value.absent(),
    this.creatorUserId = const Value.absent(),
    this.ownerDeviceId = const Value.absent(),
    this.lastDeviceSequence = const Value.absent(),
    this.syncState = const Value.absent(),
    this.syncErrorCode = const Value.absent(),
    this.lastLocalAt = const Value.absent(),
    this.lastServerAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BillsCompanion.insert({
    required String id,
    this.storeId = const Value.absent(),
    this.number = const Value.absent(),
    this.localOrdinal = const Value.absent(),
    required String status,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.completedAt = const Value.absent(),
    this.displayName = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.projectedServerVersion = const Value.absent(),
    this.creatorUserId = const Value.absent(),
    this.ownerDeviceId = const Value.absent(),
    this.lastDeviceSequence = const Value.absent(),
    this.syncState = const Value.absent(),
    this.syncErrorCode = const Value.absent(),
    this.lastLocalAt = const Value.absent(),
    this.lastServerAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       status = Value(status),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<BillRow> custom({
    Expression<String>? id,
    Expression<String>? storeId,
    Expression<int>? number,
    Expression<int>? localOrdinal,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? completedAt,
    Expression<String>? displayName,
    Expression<int>? serverVersion,
    Expression<int>? projectedServerVersion,
    Expression<String>? creatorUserId,
    Expression<String>? ownerDeviceId,
    Expression<int>? lastDeviceSequence,
    Expression<String>? syncState,
    Expression<String>? syncErrorCode,
    Expression<DateTime>? lastLocalAt,
    Expression<DateTime>? lastServerAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storeId != null) 'store_id': storeId,
      if (number != null) 'number': number,
      if (localOrdinal != null) 'local_ordinal': localOrdinal,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (displayName != null) 'display_name': displayName,
      if (serverVersion != null) 'server_version': serverVersion,
      if (projectedServerVersion != null)
        'projected_server_version': projectedServerVersion,
      if (creatorUserId != null) 'creator_user_id': creatorUserId,
      if (ownerDeviceId != null) 'owner_device_id': ownerDeviceId,
      if (lastDeviceSequence != null)
        'last_device_sequence': lastDeviceSequence,
      if (syncState != null) 'sync_state': syncState,
      if (syncErrorCode != null) 'sync_error_code': syncErrorCode,
      if (lastLocalAt != null) 'last_local_at': lastLocalAt,
      if (lastServerAt != null) 'last_server_at': lastServerAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BillsCompanion copyWith({
    Value<String>? id,
    Value<String>? storeId,
    Value<int?>? number,
    Value<int?>? localOrdinal,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? completedAt,
    Value<String?>? displayName,
    Value<int>? serverVersion,
    Value<int>? projectedServerVersion,
    Value<String?>? creatorUserId,
    Value<String?>? ownerDeviceId,
    Value<int?>? lastDeviceSequence,
    Value<String>? syncState,
    Value<String?>? syncErrorCode,
    Value<DateTime?>? lastLocalAt,
    Value<DateTime?>? lastServerAt,
    Value<int>? rowid,
  }) {
    return BillsCompanion(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      number: number ?? this.number,
      localOrdinal: localOrdinal ?? this.localOrdinal,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      displayName: displayName ?? this.displayName,
      serverVersion: serverVersion ?? this.serverVersion,
      projectedServerVersion:
          projectedServerVersion ?? this.projectedServerVersion,
      creatorUserId: creatorUserId ?? this.creatorUserId,
      ownerDeviceId: ownerDeviceId ?? this.ownerDeviceId,
      lastDeviceSequence: lastDeviceSequence ?? this.lastDeviceSequence,
      syncState: syncState ?? this.syncState,
      syncErrorCode: syncErrorCode ?? this.syncErrorCode,
      lastLocalAt: lastLocalAt ?? this.lastLocalAt,
      lastServerAt: lastServerAt ?? this.lastServerAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (number.present) {
      map['number'] = Variable<int>(number.value);
    }
    if (localOrdinal.present) {
      map['local_ordinal'] = Variable<int>(localOrdinal.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<DateTime>(completedAt.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (serverVersion.present) {
      map['server_version'] = Variable<int>(serverVersion.value);
    }
    if (projectedServerVersion.present) {
      map['projected_server_version'] = Variable<int>(
        projectedServerVersion.value,
      );
    }
    if (creatorUserId.present) {
      map['creator_user_id'] = Variable<String>(creatorUserId.value);
    }
    if (ownerDeviceId.present) {
      map['owner_device_id'] = Variable<String>(ownerDeviceId.value);
    }
    if (lastDeviceSequence.present) {
      map['last_device_sequence'] = Variable<int>(lastDeviceSequence.value);
    }
    if (syncState.present) {
      map['sync_state'] = Variable<String>(syncState.value);
    }
    if (syncErrorCode.present) {
      map['sync_error_code'] = Variable<String>(syncErrorCode.value);
    }
    if (lastLocalAt.present) {
      map['last_local_at'] = Variable<DateTime>(lastLocalAt.value);
    }
    if (lastServerAt.present) {
      map['last_server_at'] = Variable<DateTime>(lastServerAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BillsCompanion(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('number: $number, ')
          ..write('localOrdinal: $localOrdinal, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('displayName: $displayName, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('projectedServerVersion: $projectedServerVersion, ')
          ..write('creatorUserId: $creatorUserId, ')
          ..write('ownerDeviceId: $ownerDeviceId, ')
          ..write('lastDeviceSequence: $lastDeviceSequence, ')
          ..write('syncState: $syncState, ')
          ..write('syncErrorCode: $syncErrorCode, ')
          ..write('lastLocalAt: $lastLocalAt, ')
          ..write('lastServerAt: $lastServerAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BillLinesTable extends BillLines
    with TableInfo<$BillLinesTable, BillLineRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BillLinesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _billIdMeta = const VerificationMeta('billId');
  @override
  late final GeneratedColumn<String> billId = GeneratedColumn<String>(
    'bill_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES bills (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _productIdMeta = const VerificationMeta(
    'productId',
  );
  @override
  late final GeneratedColumn<String> productId = GeneratedColumn<String>(
    'product_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES products (id)',
    ),
  );
  static const VerificationMeta _productNameMeta = const VerificationMeta(
    'productName',
  );
  @override
  late final GeneratedColumn<String> productName = GeneratedColumn<String>(
    'product_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sellingOptionIdMeta = const VerificationMeta(
    'sellingOptionId',
  );
  @override
  late final GeneratedColumn<String> sellingOptionId = GeneratedColumn<String>(
    'selling_option_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sellingOptionLabelMeta =
      const VerificationMeta('sellingOptionLabel');
  @override
  late final GeneratedColumn<String> sellingOptionLabel =
      GeneratedColumn<String>(
        'selling_option_label',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _baseUnitsPerInputUnitMeta =
      const VerificationMeta('baseUnitsPerInputUnit');
  @override
  late final GeneratedColumn<int> baseUnitsPerInputUnit = GeneratedColumn<int>(
    'base_units_per_input_unit',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseQuantityMeta = const VerificationMeta(
    'baseQuantity',
  );
  @override
  late final GeneratedColumn<int> baseQuantity = GeneratedColumn<int>(
    'base_quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitPricePaiseMeta = const VerificationMeta(
    'unitPricePaise',
  );
  @override
  late final GeneratedColumn<int> unitPricePaise = GeneratedColumn<int>(
    'unit_price_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pricedBaseQuantityMeta =
      const VerificationMeta('pricedBaseQuantity');
  @override
  late final GeneratedColumn<int> pricedBaseQuantity = GeneratedColumn<int>(
    'priced_base_quantity',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lineTotalPaiseMeta = const VerificationMeta(
    'lineTotalPaise',
  );
  @override
  late final GeneratedColumn<int> lineTotalPaise = GeneratedColumn<int>(
    'line_total_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sellingOptionKindMeta = const VerificationMeta(
    'sellingOptionKind',
  );
  @override
  late final GeneratedColumn<String> sellingOptionKind =
      GeneratedColumn<String>(
        'selling_option_kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('fixed'),
      );
  static const VerificationMeta _productBaseUnitMeta = const VerificationMeta(
    'productBaseUnit',
  );
  @override
  late final GeneratedColumn<String> productBaseUnit = GeneratedColumn<String>(
    'product_base_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('piece'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storeId,
    billId,
    productId,
    productName,
    sellingOptionId,
    sellingOptionLabel,
    baseUnitsPerInputUnit,
    baseQuantity,
    unitPricePaise,
    pricedBaseQuantity,
    lineTotalPaise,
    createdAt,
    sellingOptionKind,
    productBaseUnit,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bill_lines';
  @override
  VerificationContext validateIntegrity(
    Insertable<BillLineRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    }
    if (data.containsKey('bill_id')) {
      context.handle(
        _billIdMeta,
        billId.isAcceptableOrUnknown(data['bill_id']!, _billIdMeta),
      );
    } else if (isInserting) {
      context.missing(_billIdMeta);
    }
    if (data.containsKey('product_id')) {
      context.handle(
        _productIdMeta,
        productId.isAcceptableOrUnknown(data['product_id']!, _productIdMeta),
      );
    } else if (isInserting) {
      context.missing(_productIdMeta);
    }
    if (data.containsKey('product_name')) {
      context.handle(
        _productNameMeta,
        productName.isAcceptableOrUnknown(
          data['product_name']!,
          _productNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_productNameMeta);
    }
    if (data.containsKey('selling_option_id')) {
      context.handle(
        _sellingOptionIdMeta,
        sellingOptionId.isAcceptableOrUnknown(
          data['selling_option_id']!,
          _sellingOptionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sellingOptionIdMeta);
    }
    if (data.containsKey('selling_option_label')) {
      context.handle(
        _sellingOptionLabelMeta,
        sellingOptionLabel.isAcceptableOrUnknown(
          data['selling_option_label']!,
          _sellingOptionLabelMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sellingOptionLabelMeta);
    }
    if (data.containsKey('base_units_per_input_unit')) {
      context.handle(
        _baseUnitsPerInputUnitMeta,
        baseUnitsPerInputUnit.isAcceptableOrUnknown(
          data['base_units_per_input_unit']!,
          _baseUnitsPerInputUnitMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseUnitsPerInputUnitMeta);
    }
    if (data.containsKey('base_quantity')) {
      context.handle(
        _baseQuantityMeta,
        baseQuantity.isAcceptableOrUnknown(
          data['base_quantity']!,
          _baseQuantityMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseQuantityMeta);
    }
    if (data.containsKey('unit_price_paise')) {
      context.handle(
        _unitPricePaiseMeta,
        unitPricePaise.isAcceptableOrUnknown(
          data['unit_price_paise']!,
          _unitPricePaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_unitPricePaiseMeta);
    }
    if (data.containsKey('priced_base_quantity')) {
      context.handle(
        _pricedBaseQuantityMeta,
        pricedBaseQuantity.isAcceptableOrUnknown(
          data['priced_base_quantity']!,
          _pricedBaseQuantityMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_pricedBaseQuantityMeta);
    }
    if (data.containsKey('line_total_paise')) {
      context.handle(
        _lineTotalPaiseMeta,
        lineTotalPaise.isAcceptableOrUnknown(
          data['line_total_paise']!,
          _lineTotalPaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lineTotalPaiseMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('selling_option_kind')) {
      context.handle(
        _sellingOptionKindMeta,
        sellingOptionKind.isAcceptableOrUnknown(
          data['selling_option_kind']!,
          _sellingOptionKindMeta,
        ),
      );
    }
    if (data.containsKey('product_base_unit')) {
      context.handle(
        _productBaseUnitMeta,
        productBaseUnit.isAcceptableOrUnknown(
          data['product_base_unit']!,
          _productBaseUnitMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BillLineRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BillLineRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      billId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bill_id'],
      )!,
      productId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}product_id'],
      )!,
      productName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}product_name'],
      )!,
      sellingOptionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}selling_option_id'],
      )!,
      sellingOptionLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}selling_option_label'],
      )!,
      baseUnitsPerInputUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_units_per_input_unit'],
      )!,
      baseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_quantity'],
      )!,
      unitPricePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unit_price_paise'],
      )!,
      pricedBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}priced_base_quantity'],
      )!,
      lineTotalPaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}line_total_paise'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      sellingOptionKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}selling_option_kind'],
      )!,
      productBaseUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}product_base_unit'],
      )!,
    );
  }

  @override
  $BillLinesTable createAlias(String alias) {
    return $BillLinesTable(attachedDatabase, alias);
  }
}

class BillLineRow extends DataClass implements Insertable<BillLineRow> {
  final String id;
  final String storeId;
  final String billId;
  final String productId;
  final String productName;
  final String sellingOptionId;
  final String sellingOptionLabel;
  final int baseUnitsPerInputUnit;
  final int baseQuantity;
  final int unitPricePaise;
  final int pricedBaseQuantity;
  final int lineTotalPaise;
  final DateTime createdAt;
  final String sellingOptionKind;
  final String productBaseUnit;
  const BillLineRow({
    required this.id,
    required this.storeId,
    required this.billId,
    required this.productId,
    required this.productName,
    required this.sellingOptionId,
    required this.sellingOptionLabel,
    required this.baseUnitsPerInputUnit,
    required this.baseQuantity,
    required this.unitPricePaise,
    required this.pricedBaseQuantity,
    required this.lineTotalPaise,
    required this.createdAt,
    required this.sellingOptionKind,
    required this.productBaseUnit,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['store_id'] = Variable<String>(storeId);
    map['bill_id'] = Variable<String>(billId);
    map['product_id'] = Variable<String>(productId);
    map['product_name'] = Variable<String>(productName);
    map['selling_option_id'] = Variable<String>(sellingOptionId);
    map['selling_option_label'] = Variable<String>(sellingOptionLabel);
    map['base_units_per_input_unit'] = Variable<int>(baseUnitsPerInputUnit);
    map['base_quantity'] = Variable<int>(baseQuantity);
    map['unit_price_paise'] = Variable<int>(unitPricePaise);
    map['priced_base_quantity'] = Variable<int>(pricedBaseQuantity);
    map['line_total_paise'] = Variable<int>(lineTotalPaise);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['selling_option_kind'] = Variable<String>(sellingOptionKind);
    map['product_base_unit'] = Variable<String>(productBaseUnit);
    return map;
  }

  BillLinesCompanion toCompanion(bool nullToAbsent) {
    return BillLinesCompanion(
      id: Value(id),
      storeId: Value(storeId),
      billId: Value(billId),
      productId: Value(productId),
      productName: Value(productName),
      sellingOptionId: Value(sellingOptionId),
      sellingOptionLabel: Value(sellingOptionLabel),
      baseUnitsPerInputUnit: Value(baseUnitsPerInputUnit),
      baseQuantity: Value(baseQuantity),
      unitPricePaise: Value(unitPricePaise),
      pricedBaseQuantity: Value(pricedBaseQuantity),
      lineTotalPaise: Value(lineTotalPaise),
      createdAt: Value(createdAt),
      sellingOptionKind: Value(sellingOptionKind),
      productBaseUnit: Value(productBaseUnit),
    );
  }

  factory BillLineRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BillLineRow(
      id: serializer.fromJson<String>(json['id']),
      storeId: serializer.fromJson<String>(json['storeId']),
      billId: serializer.fromJson<String>(json['billId']),
      productId: serializer.fromJson<String>(json['productId']),
      productName: serializer.fromJson<String>(json['productName']),
      sellingOptionId: serializer.fromJson<String>(json['sellingOptionId']),
      sellingOptionLabel: serializer.fromJson<String>(
        json['sellingOptionLabel'],
      ),
      baseUnitsPerInputUnit: serializer.fromJson<int>(
        json['baseUnitsPerInputUnit'],
      ),
      baseQuantity: serializer.fromJson<int>(json['baseQuantity']),
      unitPricePaise: serializer.fromJson<int>(json['unitPricePaise']),
      pricedBaseQuantity: serializer.fromJson<int>(json['pricedBaseQuantity']),
      lineTotalPaise: serializer.fromJson<int>(json['lineTotalPaise']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      sellingOptionKind: serializer.fromJson<String>(json['sellingOptionKind']),
      productBaseUnit: serializer.fromJson<String>(json['productBaseUnit']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'storeId': serializer.toJson<String>(storeId),
      'billId': serializer.toJson<String>(billId),
      'productId': serializer.toJson<String>(productId),
      'productName': serializer.toJson<String>(productName),
      'sellingOptionId': serializer.toJson<String>(sellingOptionId),
      'sellingOptionLabel': serializer.toJson<String>(sellingOptionLabel),
      'baseUnitsPerInputUnit': serializer.toJson<int>(baseUnitsPerInputUnit),
      'baseQuantity': serializer.toJson<int>(baseQuantity),
      'unitPricePaise': serializer.toJson<int>(unitPricePaise),
      'pricedBaseQuantity': serializer.toJson<int>(pricedBaseQuantity),
      'lineTotalPaise': serializer.toJson<int>(lineTotalPaise),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'sellingOptionKind': serializer.toJson<String>(sellingOptionKind),
      'productBaseUnit': serializer.toJson<String>(productBaseUnit),
    };
  }

  BillLineRow copyWith({
    String? id,
    String? storeId,
    String? billId,
    String? productId,
    String? productName,
    String? sellingOptionId,
    String? sellingOptionLabel,
    int? baseUnitsPerInputUnit,
    int? baseQuantity,
    int? unitPricePaise,
    int? pricedBaseQuantity,
    int? lineTotalPaise,
    DateTime? createdAt,
    String? sellingOptionKind,
    String? productBaseUnit,
  }) => BillLineRow(
    id: id ?? this.id,
    storeId: storeId ?? this.storeId,
    billId: billId ?? this.billId,
    productId: productId ?? this.productId,
    productName: productName ?? this.productName,
    sellingOptionId: sellingOptionId ?? this.sellingOptionId,
    sellingOptionLabel: sellingOptionLabel ?? this.sellingOptionLabel,
    baseUnitsPerInputUnit: baseUnitsPerInputUnit ?? this.baseUnitsPerInputUnit,
    baseQuantity: baseQuantity ?? this.baseQuantity,
    unitPricePaise: unitPricePaise ?? this.unitPricePaise,
    pricedBaseQuantity: pricedBaseQuantity ?? this.pricedBaseQuantity,
    lineTotalPaise: lineTotalPaise ?? this.lineTotalPaise,
    createdAt: createdAt ?? this.createdAt,
    sellingOptionKind: sellingOptionKind ?? this.sellingOptionKind,
    productBaseUnit: productBaseUnit ?? this.productBaseUnit,
  );
  BillLineRow copyWithCompanion(BillLinesCompanion data) {
    return BillLineRow(
      id: data.id.present ? data.id.value : this.id,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      billId: data.billId.present ? data.billId.value : this.billId,
      productId: data.productId.present ? data.productId.value : this.productId,
      productName: data.productName.present
          ? data.productName.value
          : this.productName,
      sellingOptionId: data.sellingOptionId.present
          ? data.sellingOptionId.value
          : this.sellingOptionId,
      sellingOptionLabel: data.sellingOptionLabel.present
          ? data.sellingOptionLabel.value
          : this.sellingOptionLabel,
      baseUnitsPerInputUnit: data.baseUnitsPerInputUnit.present
          ? data.baseUnitsPerInputUnit.value
          : this.baseUnitsPerInputUnit,
      baseQuantity: data.baseQuantity.present
          ? data.baseQuantity.value
          : this.baseQuantity,
      unitPricePaise: data.unitPricePaise.present
          ? data.unitPricePaise.value
          : this.unitPricePaise,
      pricedBaseQuantity: data.pricedBaseQuantity.present
          ? data.pricedBaseQuantity.value
          : this.pricedBaseQuantity,
      lineTotalPaise: data.lineTotalPaise.present
          ? data.lineTotalPaise.value
          : this.lineTotalPaise,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      sellingOptionKind: data.sellingOptionKind.present
          ? data.sellingOptionKind.value
          : this.sellingOptionKind,
      productBaseUnit: data.productBaseUnit.present
          ? data.productBaseUnit.value
          : this.productBaseUnit,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BillLineRow(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('billId: $billId, ')
          ..write('productId: $productId, ')
          ..write('productName: $productName, ')
          ..write('sellingOptionId: $sellingOptionId, ')
          ..write('sellingOptionLabel: $sellingOptionLabel, ')
          ..write('baseUnitsPerInputUnit: $baseUnitsPerInputUnit, ')
          ..write('baseQuantity: $baseQuantity, ')
          ..write('unitPricePaise: $unitPricePaise, ')
          ..write('pricedBaseQuantity: $pricedBaseQuantity, ')
          ..write('lineTotalPaise: $lineTotalPaise, ')
          ..write('createdAt: $createdAt, ')
          ..write('sellingOptionKind: $sellingOptionKind, ')
          ..write('productBaseUnit: $productBaseUnit')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    storeId,
    billId,
    productId,
    productName,
    sellingOptionId,
    sellingOptionLabel,
    baseUnitsPerInputUnit,
    baseQuantity,
    unitPricePaise,
    pricedBaseQuantity,
    lineTotalPaise,
    createdAt,
    sellingOptionKind,
    productBaseUnit,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BillLineRow &&
          other.id == this.id &&
          other.storeId == this.storeId &&
          other.billId == this.billId &&
          other.productId == this.productId &&
          other.productName == this.productName &&
          other.sellingOptionId == this.sellingOptionId &&
          other.sellingOptionLabel == this.sellingOptionLabel &&
          other.baseUnitsPerInputUnit == this.baseUnitsPerInputUnit &&
          other.baseQuantity == this.baseQuantity &&
          other.unitPricePaise == this.unitPricePaise &&
          other.pricedBaseQuantity == this.pricedBaseQuantity &&
          other.lineTotalPaise == this.lineTotalPaise &&
          other.createdAt == this.createdAt &&
          other.sellingOptionKind == this.sellingOptionKind &&
          other.productBaseUnit == this.productBaseUnit);
}

class BillLinesCompanion extends UpdateCompanion<BillLineRow> {
  final Value<String> id;
  final Value<String> storeId;
  final Value<String> billId;
  final Value<String> productId;
  final Value<String> productName;
  final Value<String> sellingOptionId;
  final Value<String> sellingOptionLabel;
  final Value<int> baseUnitsPerInputUnit;
  final Value<int> baseQuantity;
  final Value<int> unitPricePaise;
  final Value<int> pricedBaseQuantity;
  final Value<int> lineTotalPaise;
  final Value<DateTime> createdAt;
  final Value<String> sellingOptionKind;
  final Value<String> productBaseUnit;
  final Value<int> rowid;
  const BillLinesCompanion({
    this.id = const Value.absent(),
    this.storeId = const Value.absent(),
    this.billId = const Value.absent(),
    this.productId = const Value.absent(),
    this.productName = const Value.absent(),
    this.sellingOptionId = const Value.absent(),
    this.sellingOptionLabel = const Value.absent(),
    this.baseUnitsPerInputUnit = const Value.absent(),
    this.baseQuantity = const Value.absent(),
    this.unitPricePaise = const Value.absent(),
    this.pricedBaseQuantity = const Value.absent(),
    this.lineTotalPaise = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.sellingOptionKind = const Value.absent(),
    this.productBaseUnit = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BillLinesCompanion.insert({
    required String id,
    this.storeId = const Value.absent(),
    required String billId,
    required String productId,
    required String productName,
    required String sellingOptionId,
    required String sellingOptionLabel,
    required int baseUnitsPerInputUnit,
    required int baseQuantity,
    required int unitPricePaise,
    required int pricedBaseQuantity,
    required int lineTotalPaise,
    required DateTime createdAt,
    this.sellingOptionKind = const Value.absent(),
    this.productBaseUnit = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       billId = Value(billId),
       productId = Value(productId),
       productName = Value(productName),
       sellingOptionId = Value(sellingOptionId),
       sellingOptionLabel = Value(sellingOptionLabel),
       baseUnitsPerInputUnit = Value(baseUnitsPerInputUnit),
       baseQuantity = Value(baseQuantity),
       unitPricePaise = Value(unitPricePaise),
       pricedBaseQuantity = Value(pricedBaseQuantity),
       lineTotalPaise = Value(lineTotalPaise),
       createdAt = Value(createdAt);
  static Insertable<BillLineRow> custom({
    Expression<String>? id,
    Expression<String>? storeId,
    Expression<String>? billId,
    Expression<String>? productId,
    Expression<String>? productName,
    Expression<String>? sellingOptionId,
    Expression<String>? sellingOptionLabel,
    Expression<int>? baseUnitsPerInputUnit,
    Expression<int>? baseQuantity,
    Expression<int>? unitPricePaise,
    Expression<int>? pricedBaseQuantity,
    Expression<int>? lineTotalPaise,
    Expression<DateTime>? createdAt,
    Expression<String>? sellingOptionKind,
    Expression<String>? productBaseUnit,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storeId != null) 'store_id': storeId,
      if (billId != null) 'bill_id': billId,
      if (productId != null) 'product_id': productId,
      if (productName != null) 'product_name': productName,
      if (sellingOptionId != null) 'selling_option_id': sellingOptionId,
      if (sellingOptionLabel != null)
        'selling_option_label': sellingOptionLabel,
      if (baseUnitsPerInputUnit != null)
        'base_units_per_input_unit': baseUnitsPerInputUnit,
      if (baseQuantity != null) 'base_quantity': baseQuantity,
      if (unitPricePaise != null) 'unit_price_paise': unitPricePaise,
      if (pricedBaseQuantity != null)
        'priced_base_quantity': pricedBaseQuantity,
      if (lineTotalPaise != null) 'line_total_paise': lineTotalPaise,
      if (createdAt != null) 'created_at': createdAt,
      if (sellingOptionKind != null) 'selling_option_kind': sellingOptionKind,
      if (productBaseUnit != null) 'product_base_unit': productBaseUnit,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BillLinesCompanion copyWith({
    Value<String>? id,
    Value<String>? storeId,
    Value<String>? billId,
    Value<String>? productId,
    Value<String>? productName,
    Value<String>? sellingOptionId,
    Value<String>? sellingOptionLabel,
    Value<int>? baseUnitsPerInputUnit,
    Value<int>? baseQuantity,
    Value<int>? unitPricePaise,
    Value<int>? pricedBaseQuantity,
    Value<int>? lineTotalPaise,
    Value<DateTime>? createdAt,
    Value<String>? sellingOptionKind,
    Value<String>? productBaseUnit,
    Value<int>? rowid,
  }) {
    return BillLinesCompanion(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      billId: billId ?? this.billId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      sellingOptionId: sellingOptionId ?? this.sellingOptionId,
      sellingOptionLabel: sellingOptionLabel ?? this.sellingOptionLabel,
      baseUnitsPerInputUnit:
          baseUnitsPerInputUnit ?? this.baseUnitsPerInputUnit,
      baseQuantity: baseQuantity ?? this.baseQuantity,
      unitPricePaise: unitPricePaise ?? this.unitPricePaise,
      pricedBaseQuantity: pricedBaseQuantity ?? this.pricedBaseQuantity,
      lineTotalPaise: lineTotalPaise ?? this.lineTotalPaise,
      createdAt: createdAt ?? this.createdAt,
      sellingOptionKind: sellingOptionKind ?? this.sellingOptionKind,
      productBaseUnit: productBaseUnit ?? this.productBaseUnit,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (billId.present) {
      map['bill_id'] = Variable<String>(billId.value);
    }
    if (productId.present) {
      map['product_id'] = Variable<String>(productId.value);
    }
    if (productName.present) {
      map['product_name'] = Variable<String>(productName.value);
    }
    if (sellingOptionId.present) {
      map['selling_option_id'] = Variable<String>(sellingOptionId.value);
    }
    if (sellingOptionLabel.present) {
      map['selling_option_label'] = Variable<String>(sellingOptionLabel.value);
    }
    if (baseUnitsPerInputUnit.present) {
      map['base_units_per_input_unit'] = Variable<int>(
        baseUnitsPerInputUnit.value,
      );
    }
    if (baseQuantity.present) {
      map['base_quantity'] = Variable<int>(baseQuantity.value);
    }
    if (unitPricePaise.present) {
      map['unit_price_paise'] = Variable<int>(unitPricePaise.value);
    }
    if (pricedBaseQuantity.present) {
      map['priced_base_quantity'] = Variable<int>(pricedBaseQuantity.value);
    }
    if (lineTotalPaise.present) {
      map['line_total_paise'] = Variable<int>(lineTotalPaise.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (sellingOptionKind.present) {
      map['selling_option_kind'] = Variable<String>(sellingOptionKind.value);
    }
    if (productBaseUnit.present) {
      map['product_base_unit'] = Variable<String>(productBaseUnit.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BillLinesCompanion(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('billId: $billId, ')
          ..write('productId: $productId, ')
          ..write('productName: $productName, ')
          ..write('sellingOptionId: $sellingOptionId, ')
          ..write('sellingOptionLabel: $sellingOptionLabel, ')
          ..write('baseUnitsPerInputUnit: $baseUnitsPerInputUnit, ')
          ..write('baseQuantity: $baseQuantity, ')
          ..write('unitPricePaise: $unitPricePaise, ')
          ..write('pricedBaseQuantity: $pricedBaseQuantity, ')
          ..write('lineTotalPaise: $lineTotalPaise, ')
          ..write('createdAt: $createdAt, ')
          ..write('sellingOptionKind: $sellingOptionKind, ')
          ..write('productBaseUnit: $productBaseUnit, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CustomersTable extends Customers
    with TableInfo<$CustomersTable, CustomerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CustomersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _phoneNumberMeta = const VerificationMeta(
    'phoneNumber',
  );
  @override
  late final GeneratedColumn<String> phoneNumber = GeneratedColumn<String>(
    'phone_number',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storeId,
    phoneNumber,
    displayName,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'customers';
  @override
  VerificationContext validateIntegrity(
    Insertable<CustomerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    }
    if (data.containsKey('phone_number')) {
      context.handle(
        _phoneNumberMeta,
        phoneNumber.isAcceptableOrUnknown(
          data['phone_number']!,
          _phoneNumberMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_phoneNumberMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {storeId, phoneNumber},
  ];
  @override
  CustomerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CustomerRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      phoneNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phone_number'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $CustomersTable createAlias(String alias) {
    return $CustomersTable(attachedDatabase, alias);
  }
}

class CustomerRow extends DataClass implements Insertable<CustomerRow> {
  final String id;
  final String storeId;
  final String phoneNumber;
  final String displayName;
  final DateTime createdAt;
  final DateTime updatedAt;
  const CustomerRow({
    required this.id,
    required this.storeId,
    required this.phoneNumber,
    required this.displayName,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['store_id'] = Variable<String>(storeId);
    map['phone_number'] = Variable<String>(phoneNumber);
    map['display_name'] = Variable<String>(displayName);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  CustomersCompanion toCompanion(bool nullToAbsent) {
    return CustomersCompanion(
      id: Value(id),
      storeId: Value(storeId),
      phoneNumber: Value(phoneNumber),
      displayName: Value(displayName),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory CustomerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CustomerRow(
      id: serializer.fromJson<String>(json['id']),
      storeId: serializer.fromJson<String>(json['storeId']),
      phoneNumber: serializer.fromJson<String>(json['phoneNumber']),
      displayName: serializer.fromJson<String>(json['displayName']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'storeId': serializer.toJson<String>(storeId),
      'phoneNumber': serializer.toJson<String>(phoneNumber),
      'displayName': serializer.toJson<String>(displayName),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  CustomerRow copyWith({
    String? id,
    String? storeId,
    String? phoneNumber,
    String? displayName,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => CustomerRow(
    id: id ?? this.id,
    storeId: storeId ?? this.storeId,
    phoneNumber: phoneNumber ?? this.phoneNumber,
    displayName: displayName ?? this.displayName,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  CustomerRow copyWithCompanion(CustomersCompanion data) {
    return CustomerRow(
      id: data.id.present ? data.id.value : this.id,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      phoneNumber: data.phoneNumber.present
          ? data.phoneNumber.value
          : this.phoneNumber,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CustomerRow(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('phoneNumber: $phoneNumber, ')
          ..write('displayName: $displayName, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, storeId, phoneNumber, displayName, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CustomerRow &&
          other.id == this.id &&
          other.storeId == this.storeId &&
          other.phoneNumber == this.phoneNumber &&
          other.displayName == this.displayName &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class CustomersCompanion extends UpdateCompanion<CustomerRow> {
  final Value<String> id;
  final Value<String> storeId;
  final Value<String> phoneNumber;
  final Value<String> displayName;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const CustomersCompanion({
    this.id = const Value.absent(),
    this.storeId = const Value.absent(),
    this.phoneNumber = const Value.absent(),
    this.displayName = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CustomersCompanion.insert({
    required String id,
    this.storeId = const Value.absent(),
    required String phoneNumber,
    required String displayName,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       phoneNumber = Value(phoneNumber),
       displayName = Value(displayName),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<CustomerRow> custom({
    Expression<String>? id,
    Expression<String>? storeId,
    Expression<String>? phoneNumber,
    Expression<String>? displayName,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storeId != null) 'store_id': storeId,
      if (phoneNumber != null) 'phone_number': phoneNumber,
      if (displayName != null) 'display_name': displayName,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CustomersCompanion copyWith({
    Value<String>? id,
    Value<String>? storeId,
    Value<String>? phoneNumber,
    Value<String>? displayName,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return CustomersCompanion(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      displayName: displayName ?? this.displayName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (phoneNumber.present) {
      map['phone_number'] = Variable<String>(phoneNumber.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CustomersCompanion(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('phoneNumber: $phoneNumber, ')
          ..write('displayName: $displayName, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BillSettlementsTable extends BillSettlements
    with TableInfo<$BillSettlementsTable, BillSettlementRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BillSettlementsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _billIdMeta = const VerificationMeta('billId');
  @override
  late final GeneratedColumn<String> billId = GeneratedColumn<String>(
    'bill_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'UNIQUE REFERENCES bills (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _methodMeta = const VerificationMeta('method');
  @override
  late final GeneratedColumn<String> method = GeneratedColumn<String>(
    'method',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountDuePaiseMeta = const VerificationMeta(
    'amountDuePaise',
  );
  @override
  late final GeneratedColumn<int> amountDuePaise = GeneratedColumn<int>(
    'amount_due_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountTenderedPaiseMeta =
      const VerificationMeta('amountTenderedPaise');
  @override
  late final GeneratedColumn<int> amountTenderedPaise = GeneratedColumn<int>(
    'amount_tendered_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _changeDuePaiseMeta = const VerificationMeta(
    'changeDuePaise',
  );
  @override
  late final GeneratedColumn<int> changeDuePaise = GeneratedColumn<int>(
    'change_due_paise',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordedByUserIdMeta = const VerificationMeta(
    'recordedByUserId',
  );
  @override
  late final GeneratedColumn<String> recordedByUserId = GeneratedColumn<String>(
    'recorded_by_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _customerIdMeta = const VerificationMeta(
    'customerId',
  );
  @override
  late final GeneratedColumn<String> customerId = GeneratedColumn<String>(
    'customer_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES customers (id)',
    ),
  );
  static const VerificationMeta _upiConfirmationMeta = const VerificationMeta(
    'upiConfirmation',
  );
  @override
  late final GeneratedColumn<String> upiConfirmation = GeneratedColumn<String>(
    'upi_confirmation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _upiReferenceMeta = const VerificationMeta(
    'upiReference',
  );
  @override
  late final GeneratedColumn<String> upiReference = GeneratedColumn<String>(
    'upi_reference',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creditDueDateMeta = const VerificationMeta(
    'creditDueDate',
  );
  @override
  late final GeneratedColumn<DateTime> creditDueDate =
      GeneratedColumn<DateTime>(
        'credit_due_date',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storeId,
    billId,
    method,
    status,
    amountDuePaise,
    amountTenderedPaise,
    changeDuePaise,
    recordedByUserId,
    createdAt,
    customerId,
    upiConfirmation,
    upiReference,
    creditDueDate,
    note,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bill_settlements';
  @override
  VerificationContext validateIntegrity(
    Insertable<BillSettlementRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    }
    if (data.containsKey('bill_id')) {
      context.handle(
        _billIdMeta,
        billId.isAcceptableOrUnknown(data['bill_id']!, _billIdMeta),
      );
    } else if (isInserting) {
      context.missing(_billIdMeta);
    }
    if (data.containsKey('method')) {
      context.handle(
        _methodMeta,
        method.isAcceptableOrUnknown(data['method']!, _methodMeta),
      );
    } else if (isInserting) {
      context.missing(_methodMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('amount_due_paise')) {
      context.handle(
        _amountDuePaiseMeta,
        amountDuePaise.isAcceptableOrUnknown(
          data['amount_due_paise']!,
          _amountDuePaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountDuePaiseMeta);
    }
    if (data.containsKey('amount_tendered_paise')) {
      context.handle(
        _amountTenderedPaiseMeta,
        amountTenderedPaise.isAcceptableOrUnknown(
          data['amount_tendered_paise']!,
          _amountTenderedPaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountTenderedPaiseMeta);
    }
    if (data.containsKey('change_due_paise')) {
      context.handle(
        _changeDuePaiseMeta,
        changeDuePaise.isAcceptableOrUnknown(
          data['change_due_paise']!,
          _changeDuePaiseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_changeDuePaiseMeta);
    }
    if (data.containsKey('recorded_by_user_id')) {
      context.handle(
        _recordedByUserIdMeta,
        recordedByUserId.isAcceptableOrUnknown(
          data['recorded_by_user_id']!,
          _recordedByUserIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_recordedByUserIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('customer_id')) {
      context.handle(
        _customerIdMeta,
        customerId.isAcceptableOrUnknown(data['customer_id']!, _customerIdMeta),
      );
    }
    if (data.containsKey('upi_confirmation')) {
      context.handle(
        _upiConfirmationMeta,
        upiConfirmation.isAcceptableOrUnknown(
          data['upi_confirmation']!,
          _upiConfirmationMeta,
        ),
      );
    }
    if (data.containsKey('upi_reference')) {
      context.handle(
        _upiReferenceMeta,
        upiReference.isAcceptableOrUnknown(
          data['upi_reference']!,
          _upiReferenceMeta,
        ),
      );
    }
    if (data.containsKey('credit_due_date')) {
      context.handle(
        _creditDueDateMeta,
        creditDueDate.isAcceptableOrUnknown(
          data['credit_due_date']!,
          _creditDueDateMeta,
        ),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BillSettlementRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BillSettlementRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      billId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bill_id'],
      )!,
      method: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}method'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      amountDuePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_due_paise'],
      )!,
      amountTenderedPaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_tendered_paise'],
      )!,
      changeDuePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}change_due_paise'],
      )!,
      recordedByUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recorded_by_user_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      customerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}customer_id'],
      ),
      upiConfirmation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}upi_confirmation'],
      ),
      upiReference: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}upi_reference'],
      ),
      creditDueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}credit_due_date'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
    );
  }

  @override
  $BillSettlementsTable createAlias(String alias) {
    return $BillSettlementsTable(attachedDatabase, alias);
  }
}

class BillSettlementRow extends DataClass
    implements Insertable<BillSettlementRow> {
  final String id;
  final String storeId;
  final String billId;
  final String method;
  final String status;
  final int amountDuePaise;
  final int amountTenderedPaise;
  final int changeDuePaise;
  final String recordedByUserId;
  final DateTime createdAt;
  final String? customerId;
  final String? upiConfirmation;
  final String? upiReference;
  final DateTime? creditDueDate;
  final String? note;
  const BillSettlementRow({
    required this.id,
    required this.storeId,
    required this.billId,
    required this.method,
    required this.status,
    required this.amountDuePaise,
    required this.amountTenderedPaise,
    required this.changeDuePaise,
    required this.recordedByUserId,
    required this.createdAt,
    this.customerId,
    this.upiConfirmation,
    this.upiReference,
    this.creditDueDate,
    this.note,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['store_id'] = Variable<String>(storeId);
    map['bill_id'] = Variable<String>(billId);
    map['method'] = Variable<String>(method);
    map['status'] = Variable<String>(status);
    map['amount_due_paise'] = Variable<int>(amountDuePaise);
    map['amount_tendered_paise'] = Variable<int>(amountTenderedPaise);
    map['change_due_paise'] = Variable<int>(changeDuePaise);
    map['recorded_by_user_id'] = Variable<String>(recordedByUserId);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || customerId != null) {
      map['customer_id'] = Variable<String>(customerId);
    }
    if (!nullToAbsent || upiConfirmation != null) {
      map['upi_confirmation'] = Variable<String>(upiConfirmation);
    }
    if (!nullToAbsent || upiReference != null) {
      map['upi_reference'] = Variable<String>(upiReference);
    }
    if (!nullToAbsent || creditDueDate != null) {
      map['credit_due_date'] = Variable<DateTime>(creditDueDate);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    return map;
  }

  BillSettlementsCompanion toCompanion(bool nullToAbsent) {
    return BillSettlementsCompanion(
      id: Value(id),
      storeId: Value(storeId),
      billId: Value(billId),
      method: Value(method),
      status: Value(status),
      amountDuePaise: Value(amountDuePaise),
      amountTenderedPaise: Value(amountTenderedPaise),
      changeDuePaise: Value(changeDuePaise),
      recordedByUserId: Value(recordedByUserId),
      createdAt: Value(createdAt),
      customerId: customerId == null && nullToAbsent
          ? const Value.absent()
          : Value(customerId),
      upiConfirmation: upiConfirmation == null && nullToAbsent
          ? const Value.absent()
          : Value(upiConfirmation),
      upiReference: upiReference == null && nullToAbsent
          ? const Value.absent()
          : Value(upiReference),
      creditDueDate: creditDueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(creditDueDate),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
    );
  }

  factory BillSettlementRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BillSettlementRow(
      id: serializer.fromJson<String>(json['id']),
      storeId: serializer.fromJson<String>(json['storeId']),
      billId: serializer.fromJson<String>(json['billId']),
      method: serializer.fromJson<String>(json['method']),
      status: serializer.fromJson<String>(json['status']),
      amountDuePaise: serializer.fromJson<int>(json['amountDuePaise']),
      amountTenderedPaise: serializer.fromJson<int>(
        json['amountTenderedPaise'],
      ),
      changeDuePaise: serializer.fromJson<int>(json['changeDuePaise']),
      recordedByUserId: serializer.fromJson<String>(json['recordedByUserId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      customerId: serializer.fromJson<String?>(json['customerId']),
      upiConfirmation: serializer.fromJson<String?>(json['upiConfirmation']),
      upiReference: serializer.fromJson<String?>(json['upiReference']),
      creditDueDate: serializer.fromJson<DateTime?>(json['creditDueDate']),
      note: serializer.fromJson<String?>(json['note']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'storeId': serializer.toJson<String>(storeId),
      'billId': serializer.toJson<String>(billId),
      'method': serializer.toJson<String>(method),
      'status': serializer.toJson<String>(status),
      'amountDuePaise': serializer.toJson<int>(amountDuePaise),
      'amountTenderedPaise': serializer.toJson<int>(amountTenderedPaise),
      'changeDuePaise': serializer.toJson<int>(changeDuePaise),
      'recordedByUserId': serializer.toJson<String>(recordedByUserId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'customerId': serializer.toJson<String?>(customerId),
      'upiConfirmation': serializer.toJson<String?>(upiConfirmation),
      'upiReference': serializer.toJson<String?>(upiReference),
      'creditDueDate': serializer.toJson<DateTime?>(creditDueDate),
      'note': serializer.toJson<String?>(note),
    };
  }

  BillSettlementRow copyWith({
    String? id,
    String? storeId,
    String? billId,
    String? method,
    String? status,
    int? amountDuePaise,
    int? amountTenderedPaise,
    int? changeDuePaise,
    String? recordedByUserId,
    DateTime? createdAt,
    Value<String?> customerId = const Value.absent(),
    Value<String?> upiConfirmation = const Value.absent(),
    Value<String?> upiReference = const Value.absent(),
    Value<DateTime?> creditDueDate = const Value.absent(),
    Value<String?> note = const Value.absent(),
  }) => BillSettlementRow(
    id: id ?? this.id,
    storeId: storeId ?? this.storeId,
    billId: billId ?? this.billId,
    method: method ?? this.method,
    status: status ?? this.status,
    amountDuePaise: amountDuePaise ?? this.amountDuePaise,
    amountTenderedPaise: amountTenderedPaise ?? this.amountTenderedPaise,
    changeDuePaise: changeDuePaise ?? this.changeDuePaise,
    recordedByUserId: recordedByUserId ?? this.recordedByUserId,
    createdAt: createdAt ?? this.createdAt,
    customerId: customerId.present ? customerId.value : this.customerId,
    upiConfirmation: upiConfirmation.present
        ? upiConfirmation.value
        : this.upiConfirmation,
    upiReference: upiReference.present ? upiReference.value : this.upiReference,
    creditDueDate: creditDueDate.present
        ? creditDueDate.value
        : this.creditDueDate,
    note: note.present ? note.value : this.note,
  );
  BillSettlementRow copyWithCompanion(BillSettlementsCompanion data) {
    return BillSettlementRow(
      id: data.id.present ? data.id.value : this.id,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      billId: data.billId.present ? data.billId.value : this.billId,
      method: data.method.present ? data.method.value : this.method,
      status: data.status.present ? data.status.value : this.status,
      amountDuePaise: data.amountDuePaise.present
          ? data.amountDuePaise.value
          : this.amountDuePaise,
      amountTenderedPaise: data.amountTenderedPaise.present
          ? data.amountTenderedPaise.value
          : this.amountTenderedPaise,
      changeDuePaise: data.changeDuePaise.present
          ? data.changeDuePaise.value
          : this.changeDuePaise,
      recordedByUserId: data.recordedByUserId.present
          ? data.recordedByUserId.value
          : this.recordedByUserId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      customerId: data.customerId.present
          ? data.customerId.value
          : this.customerId,
      upiConfirmation: data.upiConfirmation.present
          ? data.upiConfirmation.value
          : this.upiConfirmation,
      upiReference: data.upiReference.present
          ? data.upiReference.value
          : this.upiReference,
      creditDueDate: data.creditDueDate.present
          ? data.creditDueDate.value
          : this.creditDueDate,
      note: data.note.present ? data.note.value : this.note,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BillSettlementRow(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('billId: $billId, ')
          ..write('method: $method, ')
          ..write('status: $status, ')
          ..write('amountDuePaise: $amountDuePaise, ')
          ..write('amountTenderedPaise: $amountTenderedPaise, ')
          ..write('changeDuePaise: $changeDuePaise, ')
          ..write('recordedByUserId: $recordedByUserId, ')
          ..write('createdAt: $createdAt, ')
          ..write('customerId: $customerId, ')
          ..write('upiConfirmation: $upiConfirmation, ')
          ..write('upiReference: $upiReference, ')
          ..write('creditDueDate: $creditDueDate, ')
          ..write('note: $note')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    storeId,
    billId,
    method,
    status,
    amountDuePaise,
    amountTenderedPaise,
    changeDuePaise,
    recordedByUserId,
    createdAt,
    customerId,
    upiConfirmation,
    upiReference,
    creditDueDate,
    note,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BillSettlementRow &&
          other.id == this.id &&
          other.storeId == this.storeId &&
          other.billId == this.billId &&
          other.method == this.method &&
          other.status == this.status &&
          other.amountDuePaise == this.amountDuePaise &&
          other.amountTenderedPaise == this.amountTenderedPaise &&
          other.changeDuePaise == this.changeDuePaise &&
          other.recordedByUserId == this.recordedByUserId &&
          other.createdAt == this.createdAt &&
          other.customerId == this.customerId &&
          other.upiConfirmation == this.upiConfirmation &&
          other.upiReference == this.upiReference &&
          other.creditDueDate == this.creditDueDate &&
          other.note == this.note);
}

class BillSettlementsCompanion extends UpdateCompanion<BillSettlementRow> {
  final Value<String> id;
  final Value<String> storeId;
  final Value<String> billId;
  final Value<String> method;
  final Value<String> status;
  final Value<int> amountDuePaise;
  final Value<int> amountTenderedPaise;
  final Value<int> changeDuePaise;
  final Value<String> recordedByUserId;
  final Value<DateTime> createdAt;
  final Value<String?> customerId;
  final Value<String?> upiConfirmation;
  final Value<String?> upiReference;
  final Value<DateTime?> creditDueDate;
  final Value<String?> note;
  final Value<int> rowid;
  const BillSettlementsCompanion({
    this.id = const Value.absent(),
    this.storeId = const Value.absent(),
    this.billId = const Value.absent(),
    this.method = const Value.absent(),
    this.status = const Value.absent(),
    this.amountDuePaise = const Value.absent(),
    this.amountTenderedPaise = const Value.absent(),
    this.changeDuePaise = const Value.absent(),
    this.recordedByUserId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.customerId = const Value.absent(),
    this.upiConfirmation = const Value.absent(),
    this.upiReference = const Value.absent(),
    this.creditDueDate = const Value.absent(),
    this.note = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BillSettlementsCompanion.insert({
    required String id,
    this.storeId = const Value.absent(),
    required String billId,
    required String method,
    required String status,
    required int amountDuePaise,
    required int amountTenderedPaise,
    required int changeDuePaise,
    required String recordedByUserId,
    required DateTime createdAt,
    this.customerId = const Value.absent(),
    this.upiConfirmation = const Value.absent(),
    this.upiReference = const Value.absent(),
    this.creditDueDate = const Value.absent(),
    this.note = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       billId = Value(billId),
       method = Value(method),
       status = Value(status),
       amountDuePaise = Value(amountDuePaise),
       amountTenderedPaise = Value(amountTenderedPaise),
       changeDuePaise = Value(changeDuePaise),
       recordedByUserId = Value(recordedByUserId),
       createdAt = Value(createdAt);
  static Insertable<BillSettlementRow> custom({
    Expression<String>? id,
    Expression<String>? storeId,
    Expression<String>? billId,
    Expression<String>? method,
    Expression<String>? status,
    Expression<int>? amountDuePaise,
    Expression<int>? amountTenderedPaise,
    Expression<int>? changeDuePaise,
    Expression<String>? recordedByUserId,
    Expression<DateTime>? createdAt,
    Expression<String>? customerId,
    Expression<String>? upiConfirmation,
    Expression<String>? upiReference,
    Expression<DateTime>? creditDueDate,
    Expression<String>? note,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storeId != null) 'store_id': storeId,
      if (billId != null) 'bill_id': billId,
      if (method != null) 'method': method,
      if (status != null) 'status': status,
      if (amountDuePaise != null) 'amount_due_paise': amountDuePaise,
      if (amountTenderedPaise != null)
        'amount_tendered_paise': amountTenderedPaise,
      if (changeDuePaise != null) 'change_due_paise': changeDuePaise,
      if (recordedByUserId != null) 'recorded_by_user_id': recordedByUserId,
      if (createdAt != null) 'created_at': createdAt,
      if (customerId != null) 'customer_id': customerId,
      if (upiConfirmation != null) 'upi_confirmation': upiConfirmation,
      if (upiReference != null) 'upi_reference': upiReference,
      if (creditDueDate != null) 'credit_due_date': creditDueDate,
      if (note != null) 'note': note,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BillSettlementsCompanion copyWith({
    Value<String>? id,
    Value<String>? storeId,
    Value<String>? billId,
    Value<String>? method,
    Value<String>? status,
    Value<int>? amountDuePaise,
    Value<int>? amountTenderedPaise,
    Value<int>? changeDuePaise,
    Value<String>? recordedByUserId,
    Value<DateTime>? createdAt,
    Value<String?>? customerId,
    Value<String?>? upiConfirmation,
    Value<String?>? upiReference,
    Value<DateTime?>? creditDueDate,
    Value<String?>? note,
    Value<int>? rowid,
  }) {
    return BillSettlementsCompanion(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      billId: billId ?? this.billId,
      method: method ?? this.method,
      status: status ?? this.status,
      amountDuePaise: amountDuePaise ?? this.amountDuePaise,
      amountTenderedPaise: amountTenderedPaise ?? this.amountTenderedPaise,
      changeDuePaise: changeDuePaise ?? this.changeDuePaise,
      recordedByUserId: recordedByUserId ?? this.recordedByUserId,
      createdAt: createdAt ?? this.createdAt,
      customerId: customerId ?? this.customerId,
      upiConfirmation: upiConfirmation ?? this.upiConfirmation,
      upiReference: upiReference ?? this.upiReference,
      creditDueDate: creditDueDate ?? this.creditDueDate,
      note: note ?? this.note,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (billId.present) {
      map['bill_id'] = Variable<String>(billId.value);
    }
    if (method.present) {
      map['method'] = Variable<String>(method.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (amountDuePaise.present) {
      map['amount_due_paise'] = Variable<int>(amountDuePaise.value);
    }
    if (amountTenderedPaise.present) {
      map['amount_tendered_paise'] = Variable<int>(amountTenderedPaise.value);
    }
    if (changeDuePaise.present) {
      map['change_due_paise'] = Variable<int>(changeDuePaise.value);
    }
    if (recordedByUserId.present) {
      map['recorded_by_user_id'] = Variable<String>(recordedByUserId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (customerId.present) {
      map['customer_id'] = Variable<String>(customerId.value);
    }
    if (upiConfirmation.present) {
      map['upi_confirmation'] = Variable<String>(upiConfirmation.value);
    }
    if (upiReference.present) {
      map['upi_reference'] = Variable<String>(upiReference.value);
    }
    if (creditDueDate.present) {
      map['credit_due_date'] = Variable<DateTime>(creditDueDate.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BillSettlementsCompanion(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('billId: $billId, ')
          ..write('method: $method, ')
          ..write('status: $status, ')
          ..write('amountDuePaise: $amountDuePaise, ')
          ..write('amountTenderedPaise: $amountTenderedPaise, ')
          ..write('changeDuePaise: $changeDuePaise, ')
          ..write('recordedByUserId: $recordedByUserId, ')
          ..write('createdAt: $createdAt, ')
          ..write('customerId: $customerId, ')
          ..write('upiConfirmation: $upiConfirmation, ')
          ..write('upiReference: $upiReference, ')
          ..write('creditDueDate: $creditDueDate, ')
          ..write('note: $note, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StorePaymentProfilesTable extends StorePaymentProfiles
    with TableInfo<$StorePaymentProfilesTable, StorePaymentProfileRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StorePaymentProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _upiVpaMeta = const VerificationMeta('upiVpa');
  @override
  late final GeneratedColumn<String> upiVpa = GeneratedColumn<String>(
    'upi_vpa',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _upiPayeeNameMeta = const VerificationMeta(
    'upiPayeeName',
  );
  @override
  late final GeneratedColumn<String> upiPayeeName = GeneratedColumn<String>(
    'upi_payee_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    storeId,
    version,
    upiVpa,
    upiPayeeName,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'store_payment_profiles';
  @override
  VerificationContext validateIntegrity(
    Insertable<StorePaymentProfileRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storeIdMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('upi_vpa')) {
      context.handle(
        _upiVpaMeta,
        upiVpa.isAcceptableOrUnknown(data['upi_vpa']!, _upiVpaMeta),
      );
    }
    if (data.containsKey('upi_payee_name')) {
      context.handle(
        _upiPayeeNameMeta,
        upiPayeeName.isAcceptableOrUnknown(
          data['upi_payee_name']!,
          _upiPayeeNameMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {storeId};
  @override
  StorePaymentProfileRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StorePaymentProfileRow(
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      upiVpa: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}upi_vpa'],
      ),
      upiPayeeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}upi_payee_name'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StorePaymentProfilesTable createAlias(String alias) {
    return $StorePaymentProfilesTable(attachedDatabase, alias);
  }
}

class StorePaymentProfileRow extends DataClass
    implements Insertable<StorePaymentProfileRow> {
  final String storeId;
  final int version;
  final String? upiVpa;
  final String? upiPayeeName;
  final DateTime updatedAt;
  const StorePaymentProfileRow({
    required this.storeId,
    required this.version,
    this.upiVpa,
    this.upiPayeeName,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['store_id'] = Variable<String>(storeId);
    map['version'] = Variable<int>(version);
    if (!nullToAbsent || upiVpa != null) {
      map['upi_vpa'] = Variable<String>(upiVpa);
    }
    if (!nullToAbsent || upiPayeeName != null) {
      map['upi_payee_name'] = Variable<String>(upiPayeeName);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  StorePaymentProfilesCompanion toCompanion(bool nullToAbsent) {
    return StorePaymentProfilesCompanion(
      storeId: Value(storeId),
      version: Value(version),
      upiVpa: upiVpa == null && nullToAbsent
          ? const Value.absent()
          : Value(upiVpa),
      upiPayeeName: upiPayeeName == null && nullToAbsent
          ? const Value.absent()
          : Value(upiPayeeName),
      updatedAt: Value(updatedAt),
    );
  }

  factory StorePaymentProfileRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StorePaymentProfileRow(
      storeId: serializer.fromJson<String>(json['storeId']),
      version: serializer.fromJson<int>(json['version']),
      upiVpa: serializer.fromJson<String?>(json['upiVpa']),
      upiPayeeName: serializer.fromJson<String?>(json['upiPayeeName']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'storeId': serializer.toJson<String>(storeId),
      'version': serializer.toJson<int>(version),
      'upiVpa': serializer.toJson<String?>(upiVpa),
      'upiPayeeName': serializer.toJson<String?>(upiPayeeName),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  StorePaymentProfileRow copyWith({
    String? storeId,
    int? version,
    Value<String?> upiVpa = const Value.absent(),
    Value<String?> upiPayeeName = const Value.absent(),
    DateTime? updatedAt,
  }) => StorePaymentProfileRow(
    storeId: storeId ?? this.storeId,
    version: version ?? this.version,
    upiVpa: upiVpa.present ? upiVpa.value : this.upiVpa,
    upiPayeeName: upiPayeeName.present ? upiPayeeName.value : this.upiPayeeName,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  StorePaymentProfileRow copyWithCompanion(StorePaymentProfilesCompanion data) {
    return StorePaymentProfileRow(
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      version: data.version.present ? data.version.value : this.version,
      upiVpa: data.upiVpa.present ? data.upiVpa.value : this.upiVpa,
      upiPayeeName: data.upiPayeeName.present
          ? data.upiPayeeName.value
          : this.upiPayeeName,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StorePaymentProfileRow(')
          ..write('storeId: $storeId, ')
          ..write('version: $version, ')
          ..write('upiVpa: $upiVpa, ')
          ..write('upiPayeeName: $upiPayeeName, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(storeId, version, upiVpa, upiPayeeName, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StorePaymentProfileRow &&
          other.storeId == this.storeId &&
          other.version == this.version &&
          other.upiVpa == this.upiVpa &&
          other.upiPayeeName == this.upiPayeeName &&
          other.updatedAt == this.updatedAt);
}

class StorePaymentProfilesCompanion
    extends UpdateCompanion<StorePaymentProfileRow> {
  final Value<String> storeId;
  final Value<int> version;
  final Value<String?> upiVpa;
  final Value<String?> upiPayeeName;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const StorePaymentProfilesCompanion({
    this.storeId = const Value.absent(),
    this.version = const Value.absent(),
    this.upiVpa = const Value.absent(),
    this.upiPayeeName = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StorePaymentProfilesCompanion.insert({
    required String storeId,
    this.version = const Value.absent(),
    this.upiVpa = const Value.absent(),
    this.upiPayeeName = const Value.absent(),
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : storeId = Value(storeId),
       updatedAt = Value(updatedAt);
  static Insertable<StorePaymentProfileRow> custom({
    Expression<String>? storeId,
    Expression<int>? version,
    Expression<String>? upiVpa,
    Expression<String>? upiPayeeName,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (storeId != null) 'store_id': storeId,
      if (version != null) 'version': version,
      if (upiVpa != null) 'upi_vpa': upiVpa,
      if (upiPayeeName != null) 'upi_payee_name': upiPayeeName,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StorePaymentProfilesCompanion copyWith({
    Value<String>? storeId,
    Value<int>? version,
    Value<String?>? upiVpa,
    Value<String?>? upiPayeeName,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return StorePaymentProfilesCompanion(
      storeId: storeId ?? this.storeId,
      version: version ?? this.version,
      upiVpa: upiVpa ?? this.upiVpa,
      upiPayeeName: upiPayeeName ?? this.upiPayeeName,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (upiVpa.present) {
      map['upi_vpa'] = Variable<String>(upiVpa.value);
    }
    if (upiPayeeName.present) {
      map['upi_payee_name'] = Variable<String>(upiPayeeName.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StorePaymentProfilesCompanion(')
          ..write('storeId: $storeId, ')
          ..write('version: $version, ')
          ..write('upiVpa: $upiVpa, ')
          ..write('upiPayeeName: $upiPayeeName, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncMetadataTable extends SyncMetadata
    with TableInfo<$SyncMetadataTable, SyncMetadataRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncMetadataTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _catalogRevisionMeta = const VerificationMeta(
    'catalogRevision',
  );
  @override
  late final GeneratedColumn<int> catalogRevision = GeneratedColumn<int>(
    'catalog_revision',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stockRevisionMeta = const VerificationMeta(
    'stockRevision',
  );
  @override
  late final GeneratedColumn<int> stockRevision = GeneratedColumn<int>(
    'stock_revision',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _embeddingRevisionMeta = const VerificationMeta(
    'embeddingRevision',
  );
  @override
  late final GeneratedColumn<int> embeddingRevision = GeneratedColumn<int>(
    'embedding_revision',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _embeddingModelIdMeta = const VerificationMeta(
    'embeddingModelId',
  );
  @override
  late final GeneratedColumn<String> embeddingModelId = GeneratedColumn<String>(
    'embedding_model_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _embeddingDimensionMeta =
      const VerificationMeta('embeddingDimension');
  @override
  late final GeneratedColumn<int> embeddingDimension = GeneratedColumn<int>(
    'embedding_dimension',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _catalogSyncedAtMeta = const VerificationMeta(
    'catalogSyncedAt',
  );
  @override
  late final GeneratedColumn<DateTime> catalogSyncedAt =
      GeneratedColumn<DateTime>(
        'catalog_synced_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _stockSyncedAtMeta = const VerificationMeta(
    'stockSyncedAt',
  );
  @override
  late final GeneratedColumn<DateTime> stockSyncedAt =
      GeneratedColumn<DateTime>(
        'stock_synced_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _embeddingsSyncedAtMeta =
      const VerificationMeta('embeddingsSyncedAt');
  @override
  late final GeneratedColumn<DateTime> embeddingsSyncedAt =
      GeneratedColumn<DateTime>(
        'embeddings_synced_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storeId,
    catalogRevision,
    stockRevision,
    embeddingRevision,
    embeddingModelId,
    embeddingDimension,
    catalogSyncedAt,
    stockSyncedAt,
    embeddingsSyncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_metadata';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncMetadataRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storeIdMeta);
    }
    if (data.containsKey('catalog_revision')) {
      context.handle(
        _catalogRevisionMeta,
        catalogRevision.isAcceptableOrUnknown(
          data['catalog_revision']!,
          _catalogRevisionMeta,
        ),
      );
    }
    if (data.containsKey('stock_revision')) {
      context.handle(
        _stockRevisionMeta,
        stockRevision.isAcceptableOrUnknown(
          data['stock_revision']!,
          _stockRevisionMeta,
        ),
      );
    }
    if (data.containsKey('embedding_revision')) {
      context.handle(
        _embeddingRevisionMeta,
        embeddingRevision.isAcceptableOrUnknown(
          data['embedding_revision']!,
          _embeddingRevisionMeta,
        ),
      );
    }
    if (data.containsKey('embedding_model_id')) {
      context.handle(
        _embeddingModelIdMeta,
        embeddingModelId.isAcceptableOrUnknown(
          data['embedding_model_id']!,
          _embeddingModelIdMeta,
        ),
      );
    }
    if (data.containsKey('embedding_dimension')) {
      context.handle(
        _embeddingDimensionMeta,
        embeddingDimension.isAcceptableOrUnknown(
          data['embedding_dimension']!,
          _embeddingDimensionMeta,
        ),
      );
    }
    if (data.containsKey('catalog_synced_at')) {
      context.handle(
        _catalogSyncedAtMeta,
        catalogSyncedAt.isAcceptableOrUnknown(
          data['catalog_synced_at']!,
          _catalogSyncedAtMeta,
        ),
      );
    }
    if (data.containsKey('stock_synced_at')) {
      context.handle(
        _stockSyncedAtMeta,
        stockSyncedAt.isAcceptableOrUnknown(
          data['stock_synced_at']!,
          _stockSyncedAtMeta,
        ),
      );
    }
    if (data.containsKey('embeddings_synced_at')) {
      context.handle(
        _embeddingsSyncedAtMeta,
        embeddingsSyncedAt.isAcceptableOrUnknown(
          data['embeddings_synced_at']!,
          _embeddingsSyncedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncMetadataRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncMetadataRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      catalogRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}catalog_revision'],
      ),
      stockRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stock_revision'],
      ),
      embeddingRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}embedding_revision'],
      ),
      embeddingModelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}embedding_model_id'],
      ),
      embeddingDimension: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}embedding_dimension'],
      ),
      catalogSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}catalog_synced_at'],
      ),
      stockSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}stock_synced_at'],
      ),
      embeddingsSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}embeddings_synced_at'],
      ),
    );
  }

  @override
  $SyncMetadataTable createAlias(String alias) {
    return $SyncMetadataTable(attachedDatabase, alias);
  }
}

class SyncMetadataRow extends DataClass implements Insertable<SyncMetadataRow> {
  final int id;
  final String storeId;
  final int? catalogRevision;
  final int? stockRevision;
  final int? embeddingRevision;
  final String? embeddingModelId;
  final int? embeddingDimension;
  final DateTime? catalogSyncedAt;
  final DateTime? stockSyncedAt;
  final DateTime? embeddingsSyncedAt;
  const SyncMetadataRow({
    required this.id,
    required this.storeId,
    this.catalogRevision,
    this.stockRevision,
    this.embeddingRevision,
    this.embeddingModelId,
    this.embeddingDimension,
    this.catalogSyncedAt,
    this.stockSyncedAt,
    this.embeddingsSyncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['store_id'] = Variable<String>(storeId);
    if (!nullToAbsent || catalogRevision != null) {
      map['catalog_revision'] = Variable<int>(catalogRevision);
    }
    if (!nullToAbsent || stockRevision != null) {
      map['stock_revision'] = Variable<int>(stockRevision);
    }
    if (!nullToAbsent || embeddingRevision != null) {
      map['embedding_revision'] = Variable<int>(embeddingRevision);
    }
    if (!nullToAbsent || embeddingModelId != null) {
      map['embedding_model_id'] = Variable<String>(embeddingModelId);
    }
    if (!nullToAbsent || embeddingDimension != null) {
      map['embedding_dimension'] = Variable<int>(embeddingDimension);
    }
    if (!nullToAbsent || catalogSyncedAt != null) {
      map['catalog_synced_at'] = Variable<DateTime>(catalogSyncedAt);
    }
    if (!nullToAbsent || stockSyncedAt != null) {
      map['stock_synced_at'] = Variable<DateTime>(stockSyncedAt);
    }
    if (!nullToAbsent || embeddingsSyncedAt != null) {
      map['embeddings_synced_at'] = Variable<DateTime>(embeddingsSyncedAt);
    }
    return map;
  }

  SyncMetadataCompanion toCompanion(bool nullToAbsent) {
    return SyncMetadataCompanion(
      id: Value(id),
      storeId: Value(storeId),
      catalogRevision: catalogRevision == null && nullToAbsent
          ? const Value.absent()
          : Value(catalogRevision),
      stockRevision: stockRevision == null && nullToAbsent
          ? const Value.absent()
          : Value(stockRevision),
      embeddingRevision: embeddingRevision == null && nullToAbsent
          ? const Value.absent()
          : Value(embeddingRevision),
      embeddingModelId: embeddingModelId == null && nullToAbsent
          ? const Value.absent()
          : Value(embeddingModelId),
      embeddingDimension: embeddingDimension == null && nullToAbsent
          ? const Value.absent()
          : Value(embeddingDimension),
      catalogSyncedAt: catalogSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(catalogSyncedAt),
      stockSyncedAt: stockSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(stockSyncedAt),
      embeddingsSyncedAt: embeddingsSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(embeddingsSyncedAt),
    );
  }

  factory SyncMetadataRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncMetadataRow(
      id: serializer.fromJson<int>(json['id']),
      storeId: serializer.fromJson<String>(json['storeId']),
      catalogRevision: serializer.fromJson<int?>(json['catalogRevision']),
      stockRevision: serializer.fromJson<int?>(json['stockRevision']),
      embeddingRevision: serializer.fromJson<int?>(json['embeddingRevision']),
      embeddingModelId: serializer.fromJson<String?>(json['embeddingModelId']),
      embeddingDimension: serializer.fromJson<int?>(json['embeddingDimension']),
      catalogSyncedAt: serializer.fromJson<DateTime?>(json['catalogSyncedAt']),
      stockSyncedAt: serializer.fromJson<DateTime?>(json['stockSyncedAt']),
      embeddingsSyncedAt: serializer.fromJson<DateTime?>(
        json['embeddingsSyncedAt'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storeId': serializer.toJson<String>(storeId),
      'catalogRevision': serializer.toJson<int?>(catalogRevision),
      'stockRevision': serializer.toJson<int?>(stockRevision),
      'embeddingRevision': serializer.toJson<int?>(embeddingRevision),
      'embeddingModelId': serializer.toJson<String?>(embeddingModelId),
      'embeddingDimension': serializer.toJson<int?>(embeddingDimension),
      'catalogSyncedAt': serializer.toJson<DateTime?>(catalogSyncedAt),
      'stockSyncedAt': serializer.toJson<DateTime?>(stockSyncedAt),
      'embeddingsSyncedAt': serializer.toJson<DateTime?>(embeddingsSyncedAt),
    };
  }

  SyncMetadataRow copyWith({
    int? id,
    String? storeId,
    Value<int?> catalogRevision = const Value.absent(),
    Value<int?> stockRevision = const Value.absent(),
    Value<int?> embeddingRevision = const Value.absent(),
    Value<String?> embeddingModelId = const Value.absent(),
    Value<int?> embeddingDimension = const Value.absent(),
    Value<DateTime?> catalogSyncedAt = const Value.absent(),
    Value<DateTime?> stockSyncedAt = const Value.absent(),
    Value<DateTime?> embeddingsSyncedAt = const Value.absent(),
  }) => SyncMetadataRow(
    id: id ?? this.id,
    storeId: storeId ?? this.storeId,
    catalogRevision: catalogRevision.present
        ? catalogRevision.value
        : this.catalogRevision,
    stockRevision: stockRevision.present
        ? stockRevision.value
        : this.stockRevision,
    embeddingRevision: embeddingRevision.present
        ? embeddingRevision.value
        : this.embeddingRevision,
    embeddingModelId: embeddingModelId.present
        ? embeddingModelId.value
        : this.embeddingModelId,
    embeddingDimension: embeddingDimension.present
        ? embeddingDimension.value
        : this.embeddingDimension,
    catalogSyncedAt: catalogSyncedAt.present
        ? catalogSyncedAt.value
        : this.catalogSyncedAt,
    stockSyncedAt: stockSyncedAt.present
        ? stockSyncedAt.value
        : this.stockSyncedAt,
    embeddingsSyncedAt: embeddingsSyncedAt.present
        ? embeddingsSyncedAt.value
        : this.embeddingsSyncedAt,
  );
  SyncMetadataRow copyWithCompanion(SyncMetadataCompanion data) {
    return SyncMetadataRow(
      id: data.id.present ? data.id.value : this.id,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      catalogRevision: data.catalogRevision.present
          ? data.catalogRevision.value
          : this.catalogRevision,
      stockRevision: data.stockRevision.present
          ? data.stockRevision.value
          : this.stockRevision,
      embeddingRevision: data.embeddingRevision.present
          ? data.embeddingRevision.value
          : this.embeddingRevision,
      embeddingModelId: data.embeddingModelId.present
          ? data.embeddingModelId.value
          : this.embeddingModelId,
      embeddingDimension: data.embeddingDimension.present
          ? data.embeddingDimension.value
          : this.embeddingDimension,
      catalogSyncedAt: data.catalogSyncedAt.present
          ? data.catalogSyncedAt.value
          : this.catalogSyncedAt,
      stockSyncedAt: data.stockSyncedAt.present
          ? data.stockSyncedAt.value
          : this.stockSyncedAt,
      embeddingsSyncedAt: data.embeddingsSyncedAt.present
          ? data.embeddingsSyncedAt.value
          : this.embeddingsSyncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncMetadataRow(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('catalogRevision: $catalogRevision, ')
          ..write('stockRevision: $stockRevision, ')
          ..write('embeddingRevision: $embeddingRevision, ')
          ..write('embeddingModelId: $embeddingModelId, ')
          ..write('embeddingDimension: $embeddingDimension, ')
          ..write('catalogSyncedAt: $catalogSyncedAt, ')
          ..write('stockSyncedAt: $stockSyncedAt, ')
          ..write('embeddingsSyncedAt: $embeddingsSyncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    storeId,
    catalogRevision,
    stockRevision,
    embeddingRevision,
    embeddingModelId,
    embeddingDimension,
    catalogSyncedAt,
    stockSyncedAt,
    embeddingsSyncedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncMetadataRow &&
          other.id == this.id &&
          other.storeId == this.storeId &&
          other.catalogRevision == this.catalogRevision &&
          other.stockRevision == this.stockRevision &&
          other.embeddingRevision == this.embeddingRevision &&
          other.embeddingModelId == this.embeddingModelId &&
          other.embeddingDimension == this.embeddingDimension &&
          other.catalogSyncedAt == this.catalogSyncedAt &&
          other.stockSyncedAt == this.stockSyncedAt &&
          other.embeddingsSyncedAt == this.embeddingsSyncedAt);
}

class SyncMetadataCompanion extends UpdateCompanion<SyncMetadataRow> {
  final Value<int> id;
  final Value<String> storeId;
  final Value<int?> catalogRevision;
  final Value<int?> stockRevision;
  final Value<int?> embeddingRevision;
  final Value<String?> embeddingModelId;
  final Value<int?> embeddingDimension;
  final Value<DateTime?> catalogSyncedAt;
  final Value<DateTime?> stockSyncedAt;
  final Value<DateTime?> embeddingsSyncedAt;
  const SyncMetadataCompanion({
    this.id = const Value.absent(),
    this.storeId = const Value.absent(),
    this.catalogRevision = const Value.absent(),
    this.stockRevision = const Value.absent(),
    this.embeddingRevision = const Value.absent(),
    this.embeddingModelId = const Value.absent(),
    this.embeddingDimension = const Value.absent(),
    this.catalogSyncedAt = const Value.absent(),
    this.stockSyncedAt = const Value.absent(),
    this.embeddingsSyncedAt = const Value.absent(),
  });
  SyncMetadataCompanion.insert({
    this.id = const Value.absent(),
    required String storeId,
    this.catalogRevision = const Value.absent(),
    this.stockRevision = const Value.absent(),
    this.embeddingRevision = const Value.absent(),
    this.embeddingModelId = const Value.absent(),
    this.embeddingDimension = const Value.absent(),
    this.catalogSyncedAt = const Value.absent(),
    this.stockSyncedAt = const Value.absent(),
    this.embeddingsSyncedAt = const Value.absent(),
  }) : storeId = Value(storeId);
  static Insertable<SyncMetadataRow> custom({
    Expression<int>? id,
    Expression<String>? storeId,
    Expression<int>? catalogRevision,
    Expression<int>? stockRevision,
    Expression<int>? embeddingRevision,
    Expression<String>? embeddingModelId,
    Expression<int>? embeddingDimension,
    Expression<DateTime>? catalogSyncedAt,
    Expression<DateTime>? stockSyncedAt,
    Expression<DateTime>? embeddingsSyncedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storeId != null) 'store_id': storeId,
      if (catalogRevision != null) 'catalog_revision': catalogRevision,
      if (stockRevision != null) 'stock_revision': stockRevision,
      if (embeddingRevision != null) 'embedding_revision': embeddingRevision,
      if (embeddingModelId != null) 'embedding_model_id': embeddingModelId,
      if (embeddingDimension != null) 'embedding_dimension': embeddingDimension,
      if (catalogSyncedAt != null) 'catalog_synced_at': catalogSyncedAt,
      if (stockSyncedAt != null) 'stock_synced_at': stockSyncedAt,
      if (embeddingsSyncedAt != null)
        'embeddings_synced_at': embeddingsSyncedAt,
    });
  }

  SyncMetadataCompanion copyWith({
    Value<int>? id,
    Value<String>? storeId,
    Value<int?>? catalogRevision,
    Value<int?>? stockRevision,
    Value<int?>? embeddingRevision,
    Value<String?>? embeddingModelId,
    Value<int?>? embeddingDimension,
    Value<DateTime?>? catalogSyncedAt,
    Value<DateTime?>? stockSyncedAt,
    Value<DateTime?>? embeddingsSyncedAt,
  }) {
    return SyncMetadataCompanion(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      catalogRevision: catalogRevision ?? this.catalogRevision,
      stockRevision: stockRevision ?? this.stockRevision,
      embeddingRevision: embeddingRevision ?? this.embeddingRevision,
      embeddingModelId: embeddingModelId ?? this.embeddingModelId,
      embeddingDimension: embeddingDimension ?? this.embeddingDimension,
      catalogSyncedAt: catalogSyncedAt ?? this.catalogSyncedAt,
      stockSyncedAt: stockSyncedAt ?? this.stockSyncedAt,
      embeddingsSyncedAt: embeddingsSyncedAt ?? this.embeddingsSyncedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (catalogRevision.present) {
      map['catalog_revision'] = Variable<int>(catalogRevision.value);
    }
    if (stockRevision.present) {
      map['stock_revision'] = Variable<int>(stockRevision.value);
    }
    if (embeddingRevision.present) {
      map['embedding_revision'] = Variable<int>(embeddingRevision.value);
    }
    if (embeddingModelId.present) {
      map['embedding_model_id'] = Variable<String>(embeddingModelId.value);
    }
    if (embeddingDimension.present) {
      map['embedding_dimension'] = Variable<int>(embeddingDimension.value);
    }
    if (catalogSyncedAt.present) {
      map['catalog_synced_at'] = Variable<DateTime>(catalogSyncedAt.value);
    }
    if (stockSyncedAt.present) {
      map['stock_synced_at'] = Variable<DateTime>(stockSyncedAt.value);
    }
    if (embeddingsSyncedAt.present) {
      map['embeddings_synced_at'] = Variable<DateTime>(
        embeddingsSyncedAt.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncMetadataCompanion(')
          ..write('id: $id, ')
          ..write('storeId: $storeId, ')
          ..write('catalogRevision: $catalogRevision, ')
          ..write('stockRevision: $stockRevision, ')
          ..write('embeddingRevision: $embeddingRevision, ')
          ..write('embeddingModelId: $embeddingModelId, ')
          ..write('embeddingDimension: $embeddingDimension, ')
          ..write('catalogSyncedAt: $catalogSyncedAt, ')
          ..write('stockSyncedAt: $stockSyncedAt, ')
          ..write('embeddingsSyncedAt: $embeddingsSyncedAt')
          ..write(')'))
        .toString();
  }
}

class $ProductEmbeddingsTable extends ProductEmbeddings
    with TableInfo<$ProductEmbeddingsTable, ProductEmbeddingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProductEmbeddingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _imageIdMeta = const VerificationMeta(
    'imageId',
  );
  @override
  late final GeneratedColumn<String> imageId = GeneratedColumn<String>(
    'image_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _productIdMeta = const VerificationMeta(
    'productId',
  );
  @override
  late final GeneratedColumn<String> productId = GeneratedColumn<String>(
    'product_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dimensionMeta = const VerificationMeta(
    'dimension',
  );
  @override
  late final GeneratedColumn<int> dimension = GeneratedColumn<int>(
    'dimension',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _vectorMeta = const VerificationMeta('vector');
  @override
  late final GeneratedColumn<Uint8List> vector = GeneratedColumn<Uint8List>(
    'vector',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    imageId,
    productId,
    modelId,
    dimension,
    vector,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'product_embeddings';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProductEmbeddingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('image_id')) {
      context.handle(
        _imageIdMeta,
        imageId.isAcceptableOrUnknown(data['image_id']!, _imageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_imageIdMeta);
    }
    if (data.containsKey('product_id')) {
      context.handle(
        _productIdMeta,
        productId.isAcceptableOrUnknown(data['product_id']!, _productIdMeta),
      );
    } else if (isInserting) {
      context.missing(_productIdMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('dimension')) {
      context.handle(
        _dimensionMeta,
        dimension.isAcceptableOrUnknown(data['dimension']!, _dimensionMeta),
      );
    } else if (isInserting) {
      context.missing(_dimensionMeta);
    }
    if (data.containsKey('vector')) {
      context.handle(
        _vectorMeta,
        vector.isAcceptableOrUnknown(data['vector']!, _vectorMeta),
      );
    } else if (isInserting) {
      context.missing(_vectorMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {imageId};
  @override
  ProductEmbeddingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProductEmbeddingRow(
      imageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}image_id'],
      )!,
      productId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}product_id'],
      )!,
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      dimension: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dimension'],
      )!,
      vector: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}vector'],
      )!,
    );
  }

  @override
  $ProductEmbeddingsTable createAlias(String alias) {
    return $ProductEmbeddingsTable(attachedDatabase, alias);
  }
}

class ProductEmbeddingRow extends DataClass
    implements Insertable<ProductEmbeddingRow> {
  final String imageId;
  final String productId;
  final String modelId;
  final int dimension;
  final Uint8List vector;
  const ProductEmbeddingRow({
    required this.imageId,
    required this.productId,
    required this.modelId,
    required this.dimension,
    required this.vector,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['image_id'] = Variable<String>(imageId);
    map['product_id'] = Variable<String>(productId);
    map['model_id'] = Variable<String>(modelId);
    map['dimension'] = Variable<int>(dimension);
    map['vector'] = Variable<Uint8List>(vector);
    return map;
  }

  ProductEmbeddingsCompanion toCompanion(bool nullToAbsent) {
    return ProductEmbeddingsCompanion(
      imageId: Value(imageId),
      productId: Value(productId),
      modelId: Value(modelId),
      dimension: Value(dimension),
      vector: Value(vector),
    );
  }

  factory ProductEmbeddingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProductEmbeddingRow(
      imageId: serializer.fromJson<String>(json['imageId']),
      productId: serializer.fromJson<String>(json['productId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      dimension: serializer.fromJson<int>(json['dimension']),
      vector: serializer.fromJson<Uint8List>(json['vector']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'imageId': serializer.toJson<String>(imageId),
      'productId': serializer.toJson<String>(productId),
      'modelId': serializer.toJson<String>(modelId),
      'dimension': serializer.toJson<int>(dimension),
      'vector': serializer.toJson<Uint8List>(vector),
    };
  }

  ProductEmbeddingRow copyWith({
    String? imageId,
    String? productId,
    String? modelId,
    int? dimension,
    Uint8List? vector,
  }) => ProductEmbeddingRow(
    imageId: imageId ?? this.imageId,
    productId: productId ?? this.productId,
    modelId: modelId ?? this.modelId,
    dimension: dimension ?? this.dimension,
    vector: vector ?? this.vector,
  );
  ProductEmbeddingRow copyWithCompanion(ProductEmbeddingsCompanion data) {
    return ProductEmbeddingRow(
      imageId: data.imageId.present ? data.imageId.value : this.imageId,
      productId: data.productId.present ? data.productId.value : this.productId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      dimension: data.dimension.present ? data.dimension.value : this.dimension,
      vector: data.vector.present ? data.vector.value : this.vector,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProductEmbeddingRow(')
          ..write('imageId: $imageId, ')
          ..write('productId: $productId, ')
          ..write('modelId: $modelId, ')
          ..write('dimension: $dimension, ')
          ..write('vector: $vector')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    imageId,
    productId,
    modelId,
    dimension,
    $driftBlobEquality.hash(vector),
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProductEmbeddingRow &&
          other.imageId == this.imageId &&
          other.productId == this.productId &&
          other.modelId == this.modelId &&
          other.dimension == this.dimension &&
          $driftBlobEquality.equals(other.vector, this.vector));
}

class ProductEmbeddingsCompanion extends UpdateCompanion<ProductEmbeddingRow> {
  final Value<String> imageId;
  final Value<String> productId;
  final Value<String> modelId;
  final Value<int> dimension;
  final Value<Uint8List> vector;
  final Value<int> rowid;
  const ProductEmbeddingsCompanion({
    this.imageId = const Value.absent(),
    this.productId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.dimension = const Value.absent(),
    this.vector = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProductEmbeddingsCompanion.insert({
    required String imageId,
    required String productId,
    required String modelId,
    required int dimension,
    required Uint8List vector,
    this.rowid = const Value.absent(),
  }) : imageId = Value(imageId),
       productId = Value(productId),
       modelId = Value(modelId),
       dimension = Value(dimension),
       vector = Value(vector);
  static Insertable<ProductEmbeddingRow> custom({
    Expression<String>? imageId,
    Expression<String>? productId,
    Expression<String>? modelId,
    Expression<int>? dimension,
    Expression<Uint8List>? vector,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (imageId != null) 'image_id': imageId,
      if (productId != null) 'product_id': productId,
      if (modelId != null) 'model_id': modelId,
      if (dimension != null) 'dimension': dimension,
      if (vector != null) 'vector': vector,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProductEmbeddingsCompanion copyWith({
    Value<String>? imageId,
    Value<String>? productId,
    Value<String>? modelId,
    Value<int>? dimension,
    Value<Uint8List>? vector,
    Value<int>? rowid,
  }) {
    return ProductEmbeddingsCompanion(
      imageId: imageId ?? this.imageId,
      productId: productId ?? this.productId,
      modelId: modelId ?? this.modelId,
      dimension: dimension ?? this.dimension,
      vector: vector ?? this.vector,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (imageId.present) {
      map['image_id'] = Variable<String>(imageId.value);
    }
    if (productId.present) {
      map['product_id'] = Variable<String>(productId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (dimension.present) {
      map['dimension'] = Variable<int>(dimension.value);
    }
    if (vector.present) {
      map['vector'] = Variable<Uint8List>(vector.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProductEmbeddingsCompanion(')
          ..write('imageId: $imageId, ')
          ..write('productId: $productId, ')
          ..write('modelId: $modelId, ')
          ..write('dimension: $dimension, ')
          ..write('vector: $vector, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DeviceIdentitiesTable extends DeviceIdentities
    with TableInfo<$DeviceIdentitiesTable, DeviceIdentityRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DeviceIdentitiesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nextSequenceMeta = const VerificationMeta(
    'nextSequence',
  );
  @override
  late final GeneratedColumn<int> nextSequence = GeneratedColumn<int>(
    'next_sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, deviceId, nextSequence, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'device_identities';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeviceIdentityRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deviceIdMeta);
    }
    if (data.containsKey('next_sequence')) {
      context.handle(
        _nextSequenceMeta,
        nextSequence.isAcceptableOrUnknown(
          data['next_sequence']!,
          _nextSequenceMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DeviceIdentityRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeviceIdentityRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      )!,
      nextSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}next_sequence'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $DeviceIdentitiesTable createAlias(String alias) {
    return $DeviceIdentitiesTable(attachedDatabase, alias);
  }
}

class DeviceIdentityRow extends DataClass
    implements Insertable<DeviceIdentityRow> {
  final int id;
  final String deviceId;
  final int nextSequence;
  final DateTime createdAt;
  const DeviceIdentityRow({
    required this.id,
    required this.deviceId,
    required this.nextSequence,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['device_id'] = Variable<String>(deviceId);
    map['next_sequence'] = Variable<int>(nextSequence);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  DeviceIdentitiesCompanion toCompanion(bool nullToAbsent) {
    return DeviceIdentitiesCompanion(
      id: Value(id),
      deviceId: Value(deviceId),
      nextSequence: Value(nextSequence),
      createdAt: Value(createdAt),
    );
  }

  factory DeviceIdentityRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeviceIdentityRow(
      id: serializer.fromJson<int>(json['id']),
      deviceId: serializer.fromJson<String>(json['deviceId']),
      nextSequence: serializer.fromJson<int>(json['nextSequence']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'deviceId': serializer.toJson<String>(deviceId),
      'nextSequence': serializer.toJson<int>(nextSequence),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  DeviceIdentityRow copyWith({
    int? id,
    String? deviceId,
    int? nextSequence,
    DateTime? createdAt,
  }) => DeviceIdentityRow(
    id: id ?? this.id,
    deviceId: deviceId ?? this.deviceId,
    nextSequence: nextSequence ?? this.nextSequence,
    createdAt: createdAt ?? this.createdAt,
  );
  DeviceIdentityRow copyWithCompanion(DeviceIdentitiesCompanion data) {
    return DeviceIdentityRow(
      id: data.id.present ? data.id.value : this.id,
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      nextSequence: data.nextSequence.present
          ? data.nextSequence.value
          : this.nextSequence,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeviceIdentityRow(')
          ..write('id: $id, ')
          ..write('deviceId: $deviceId, ')
          ..write('nextSequence: $nextSequence, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, deviceId, nextSequence, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeviceIdentityRow &&
          other.id == this.id &&
          other.deviceId == this.deviceId &&
          other.nextSequence == this.nextSequence &&
          other.createdAt == this.createdAt);
}

class DeviceIdentitiesCompanion extends UpdateCompanion<DeviceIdentityRow> {
  final Value<int> id;
  final Value<String> deviceId;
  final Value<int> nextSequence;
  final Value<DateTime> createdAt;
  const DeviceIdentitiesCompanion({
    this.id = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.nextSequence = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  DeviceIdentitiesCompanion.insert({
    this.id = const Value.absent(),
    required String deviceId,
    this.nextSequence = const Value.absent(),
    required DateTime createdAt,
  }) : deviceId = Value(deviceId),
       createdAt = Value(createdAt);
  static Insertable<DeviceIdentityRow> custom({
    Expression<int>? id,
    Expression<String>? deviceId,
    Expression<int>? nextSequence,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (deviceId != null) 'device_id': deviceId,
      if (nextSequence != null) 'next_sequence': nextSequence,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  DeviceIdentitiesCompanion copyWith({
    Value<int>? id,
    Value<String>? deviceId,
    Value<int>? nextSequence,
    Value<DateTime>? createdAt,
  }) {
    return DeviceIdentitiesCompanion(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      nextSequence: nextSequence ?? this.nextSequence,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (nextSequence.present) {
      map['next_sequence'] = Variable<int>(nextSequence.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DeviceIdentitiesCompanion(')
          ..write('id: $id, ')
          ..write('deviceId: $deviceId, ')
          ..write('nextSequence: $nextSequence, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $OfflineSessionsTable extends OfflineSessions
    with TableInfo<$OfflineSessionsTable, OfflineSessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OfflineSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _firebaseUidMeta = const VerificationMeta(
    'firebaseUid',
  );
  @override
  late final GeneratedColumn<String> firebaseUid = GeneratedColumn<String>(
    'firebase_uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userJsonMeta = const VerificationMeta(
    'userJson',
  );
  @override
  late final GeneratedColumn<String> userJson = GeneratedColumn<String>(
    'user_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _membershipJsonMeta = const VerificationMeta(
    'membershipJson',
  );
  @override
  late final GeneratedColumn<String> membershipJson = GeneratedColumn<String>(
    'membership_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _permissionCodesJsonMeta =
      const VerificationMeta('permissionCodesJson');
  @override
  late final GeneratedColumn<String> permissionCodesJson =
      GeneratedColumn<String>(
        'permission_codes_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _validatedAtMeta = const VerificationMeta(
    'validatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> validatedAt = GeneratedColumn<DateTime>(
    'validated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _offlineValidUntilMeta = const VerificationMeta(
    'offlineValidUntil',
  );
  @override
  late final GeneratedColumn<DateTime> offlineValidUntil =
      GeneratedColumn<DateTime>(
        'offline_valid_until',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    firebaseUid,
    userId,
    storeId,
    userJson,
    membershipJson,
    permissionCodesJson,
    validatedAt,
    offlineValidUntil,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'offline_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<OfflineSessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('firebase_uid')) {
      context.handle(
        _firebaseUidMeta,
        firebaseUid.isAcceptableOrUnknown(
          data['firebase_uid']!,
          _firebaseUidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_firebaseUidMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storeIdMeta);
    }
    if (data.containsKey('user_json')) {
      context.handle(
        _userJsonMeta,
        userJson.isAcceptableOrUnknown(data['user_json']!, _userJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_userJsonMeta);
    }
    if (data.containsKey('membership_json')) {
      context.handle(
        _membershipJsonMeta,
        membershipJson.isAcceptableOrUnknown(
          data['membership_json']!,
          _membershipJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_membershipJsonMeta);
    }
    if (data.containsKey('permission_codes_json')) {
      context.handle(
        _permissionCodesJsonMeta,
        permissionCodesJson.isAcceptableOrUnknown(
          data['permission_codes_json']!,
          _permissionCodesJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_permissionCodesJsonMeta);
    }
    if (data.containsKey('validated_at')) {
      context.handle(
        _validatedAtMeta,
        validatedAt.isAcceptableOrUnknown(
          data['validated_at']!,
          _validatedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_validatedAtMeta);
    }
    if (data.containsKey('offline_valid_until')) {
      context.handle(
        _offlineValidUntilMeta,
        offlineValidUntil.isAcceptableOrUnknown(
          data['offline_valid_until']!,
          _offlineValidUntilMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_offlineValidUntilMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OfflineSessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OfflineSessionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      firebaseUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}firebase_uid'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      userJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_json'],
      )!,
      membershipJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}membership_json'],
      )!,
      permissionCodesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}permission_codes_json'],
      )!,
      validatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}validated_at'],
      )!,
      offlineValidUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}offline_valid_until'],
      )!,
    );
  }

  @override
  $OfflineSessionsTable createAlias(String alias) {
    return $OfflineSessionsTable(attachedDatabase, alias);
  }
}

class OfflineSessionRow extends DataClass
    implements Insertable<OfflineSessionRow> {
  final int id;
  final String firebaseUid;
  final String userId;
  final String storeId;
  final String userJson;
  final String membershipJson;
  final String permissionCodesJson;
  final DateTime validatedAt;
  final DateTime offlineValidUntil;
  const OfflineSessionRow({
    required this.id,
    required this.firebaseUid,
    required this.userId,
    required this.storeId,
    required this.userJson,
    required this.membershipJson,
    required this.permissionCodesJson,
    required this.validatedAt,
    required this.offlineValidUntil,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['firebase_uid'] = Variable<String>(firebaseUid);
    map['user_id'] = Variable<String>(userId);
    map['store_id'] = Variable<String>(storeId);
    map['user_json'] = Variable<String>(userJson);
    map['membership_json'] = Variable<String>(membershipJson);
    map['permission_codes_json'] = Variable<String>(permissionCodesJson);
    map['validated_at'] = Variable<DateTime>(validatedAt);
    map['offline_valid_until'] = Variable<DateTime>(offlineValidUntil);
    return map;
  }

  OfflineSessionsCompanion toCompanion(bool nullToAbsent) {
    return OfflineSessionsCompanion(
      id: Value(id),
      firebaseUid: Value(firebaseUid),
      userId: Value(userId),
      storeId: Value(storeId),
      userJson: Value(userJson),
      membershipJson: Value(membershipJson),
      permissionCodesJson: Value(permissionCodesJson),
      validatedAt: Value(validatedAt),
      offlineValidUntil: Value(offlineValidUntil),
    );
  }

  factory OfflineSessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OfflineSessionRow(
      id: serializer.fromJson<int>(json['id']),
      firebaseUid: serializer.fromJson<String>(json['firebaseUid']),
      userId: serializer.fromJson<String>(json['userId']),
      storeId: serializer.fromJson<String>(json['storeId']),
      userJson: serializer.fromJson<String>(json['userJson']),
      membershipJson: serializer.fromJson<String>(json['membershipJson']),
      permissionCodesJson: serializer.fromJson<String>(
        json['permissionCodesJson'],
      ),
      validatedAt: serializer.fromJson<DateTime>(json['validatedAt']),
      offlineValidUntil: serializer.fromJson<DateTime>(
        json['offlineValidUntil'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'firebaseUid': serializer.toJson<String>(firebaseUid),
      'userId': serializer.toJson<String>(userId),
      'storeId': serializer.toJson<String>(storeId),
      'userJson': serializer.toJson<String>(userJson),
      'membershipJson': serializer.toJson<String>(membershipJson),
      'permissionCodesJson': serializer.toJson<String>(permissionCodesJson),
      'validatedAt': serializer.toJson<DateTime>(validatedAt),
      'offlineValidUntil': serializer.toJson<DateTime>(offlineValidUntil),
    };
  }

  OfflineSessionRow copyWith({
    int? id,
    String? firebaseUid,
    String? userId,
    String? storeId,
    String? userJson,
    String? membershipJson,
    String? permissionCodesJson,
    DateTime? validatedAt,
    DateTime? offlineValidUntil,
  }) => OfflineSessionRow(
    id: id ?? this.id,
    firebaseUid: firebaseUid ?? this.firebaseUid,
    userId: userId ?? this.userId,
    storeId: storeId ?? this.storeId,
    userJson: userJson ?? this.userJson,
    membershipJson: membershipJson ?? this.membershipJson,
    permissionCodesJson: permissionCodesJson ?? this.permissionCodesJson,
    validatedAt: validatedAt ?? this.validatedAt,
    offlineValidUntil: offlineValidUntil ?? this.offlineValidUntil,
  );
  OfflineSessionRow copyWithCompanion(OfflineSessionsCompanion data) {
    return OfflineSessionRow(
      id: data.id.present ? data.id.value : this.id,
      firebaseUid: data.firebaseUid.present
          ? data.firebaseUid.value
          : this.firebaseUid,
      userId: data.userId.present ? data.userId.value : this.userId,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      userJson: data.userJson.present ? data.userJson.value : this.userJson,
      membershipJson: data.membershipJson.present
          ? data.membershipJson.value
          : this.membershipJson,
      permissionCodesJson: data.permissionCodesJson.present
          ? data.permissionCodesJson.value
          : this.permissionCodesJson,
      validatedAt: data.validatedAt.present
          ? data.validatedAt.value
          : this.validatedAt,
      offlineValidUntil: data.offlineValidUntil.present
          ? data.offlineValidUntil.value
          : this.offlineValidUntil,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OfflineSessionRow(')
          ..write('id: $id, ')
          ..write('firebaseUid: $firebaseUid, ')
          ..write('userId: $userId, ')
          ..write('storeId: $storeId, ')
          ..write('userJson: $userJson, ')
          ..write('membershipJson: $membershipJson, ')
          ..write('permissionCodesJson: $permissionCodesJson, ')
          ..write('validatedAt: $validatedAt, ')
          ..write('offlineValidUntil: $offlineValidUntil')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    firebaseUid,
    userId,
    storeId,
    userJson,
    membershipJson,
    permissionCodesJson,
    validatedAt,
    offlineValidUntil,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OfflineSessionRow &&
          other.id == this.id &&
          other.firebaseUid == this.firebaseUid &&
          other.userId == this.userId &&
          other.storeId == this.storeId &&
          other.userJson == this.userJson &&
          other.membershipJson == this.membershipJson &&
          other.permissionCodesJson == this.permissionCodesJson &&
          other.validatedAt == this.validatedAt &&
          other.offlineValidUntil == this.offlineValidUntil);
}

class OfflineSessionsCompanion extends UpdateCompanion<OfflineSessionRow> {
  final Value<int> id;
  final Value<String> firebaseUid;
  final Value<String> userId;
  final Value<String> storeId;
  final Value<String> userJson;
  final Value<String> membershipJson;
  final Value<String> permissionCodesJson;
  final Value<DateTime> validatedAt;
  final Value<DateTime> offlineValidUntil;
  const OfflineSessionsCompanion({
    this.id = const Value.absent(),
    this.firebaseUid = const Value.absent(),
    this.userId = const Value.absent(),
    this.storeId = const Value.absent(),
    this.userJson = const Value.absent(),
    this.membershipJson = const Value.absent(),
    this.permissionCodesJson = const Value.absent(),
    this.validatedAt = const Value.absent(),
    this.offlineValidUntil = const Value.absent(),
  });
  OfflineSessionsCompanion.insert({
    this.id = const Value.absent(),
    required String firebaseUid,
    required String userId,
    required String storeId,
    required String userJson,
    required String membershipJson,
    required String permissionCodesJson,
    required DateTime validatedAt,
    required DateTime offlineValidUntil,
  }) : firebaseUid = Value(firebaseUid),
       userId = Value(userId),
       storeId = Value(storeId),
       userJson = Value(userJson),
       membershipJson = Value(membershipJson),
       permissionCodesJson = Value(permissionCodesJson),
       validatedAt = Value(validatedAt),
       offlineValidUntil = Value(offlineValidUntil);
  static Insertable<OfflineSessionRow> custom({
    Expression<int>? id,
    Expression<String>? firebaseUid,
    Expression<String>? userId,
    Expression<String>? storeId,
    Expression<String>? userJson,
    Expression<String>? membershipJson,
    Expression<String>? permissionCodesJson,
    Expression<DateTime>? validatedAt,
    Expression<DateTime>? offlineValidUntil,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (firebaseUid != null) 'firebase_uid': firebaseUid,
      if (userId != null) 'user_id': userId,
      if (storeId != null) 'store_id': storeId,
      if (userJson != null) 'user_json': userJson,
      if (membershipJson != null) 'membership_json': membershipJson,
      if (permissionCodesJson != null)
        'permission_codes_json': permissionCodesJson,
      if (validatedAt != null) 'validated_at': validatedAt,
      if (offlineValidUntil != null) 'offline_valid_until': offlineValidUntil,
    });
  }

  OfflineSessionsCompanion copyWith({
    Value<int>? id,
    Value<String>? firebaseUid,
    Value<String>? userId,
    Value<String>? storeId,
    Value<String>? userJson,
    Value<String>? membershipJson,
    Value<String>? permissionCodesJson,
    Value<DateTime>? validatedAt,
    Value<DateTime>? offlineValidUntil,
  }) {
    return OfflineSessionsCompanion(
      id: id ?? this.id,
      firebaseUid: firebaseUid ?? this.firebaseUid,
      userId: userId ?? this.userId,
      storeId: storeId ?? this.storeId,
      userJson: userJson ?? this.userJson,
      membershipJson: membershipJson ?? this.membershipJson,
      permissionCodesJson: permissionCodesJson ?? this.permissionCodesJson,
      validatedAt: validatedAt ?? this.validatedAt,
      offlineValidUntil: offlineValidUntil ?? this.offlineValidUntil,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (firebaseUid.present) {
      map['firebase_uid'] = Variable<String>(firebaseUid.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (userJson.present) {
      map['user_json'] = Variable<String>(userJson.value);
    }
    if (membershipJson.present) {
      map['membership_json'] = Variable<String>(membershipJson.value);
    }
    if (permissionCodesJson.present) {
      map['permission_codes_json'] = Variable<String>(
        permissionCodesJson.value,
      );
    }
    if (validatedAt.present) {
      map['validated_at'] = Variable<DateTime>(validatedAt.value);
    }
    if (offlineValidUntil.present) {
      map['offline_valid_until'] = Variable<DateTime>(offlineValidUntil.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OfflineSessionsCompanion(')
          ..write('id: $id, ')
          ..write('firebaseUid: $firebaseUid, ')
          ..write('userId: $userId, ')
          ..write('storeId: $storeId, ')
          ..write('userJson: $userJson, ')
          ..write('membershipJson: $membershipJson, ')
          ..write('permissionCodesJson: $permissionCodesJson, ')
          ..write('validatedAt: $validatedAt, ')
          ..write('offlineValidUntil: $offlineValidUntil')
          ..write(')'))
        .toString();
  }
}

class $DraftOutboxOperationsTable extends DraftOutboxOperations
    with TableInfo<$DraftOutboxOperationsTable, DraftOutboxOperationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DraftOutboxOperationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  @override
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _billIdMeta = const VerificationMeta('billId');
  @override
  late final GeneratedColumn<String> billId = GeneratedColumn<String>(
    'bill_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deviceSequenceMeta = const VerificationMeta(
    'deviceSequence',
  );
  @override
  late final GeneratedColumn<int> deviceSequence = GeneratedColumn<int>(
    'device_sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operationTypeMeta = const VerificationMeta(
    'operationType',
  );
  @override
  late final GeneratedColumn<String> operationType = GeneratedColumn<String>(
    'operation_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseVersionMeta = const VerificationMeta(
    'baseVersion',
  );
  @override
  late final GeneratedColumn<int> baseVersion = GeneratedColumn<int>(
    'base_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _requestHashMeta = const VerificationMeta(
    'requestHash',
  );
  @override
  late final GeneratedColumn<String> requestHash = GeneratedColumn<String>(
    'request_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _retryStateMeta = const VerificationMeta(
    'retryState',
  );
  @override
  late final GeneratedColumn<String> retryState = GeneratedColumn<String>(
    'retry_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _attemptCountMeta = const VerificationMeta(
    'attemptCount',
  );
  @override
  late final GeneratedColumn<int> attemptCount = GeneratedColumn<int>(
    'attempt_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastAttemptAtMeta = const VerificationMeta(
    'lastAttemptAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastAttemptAt =
      GeneratedColumn<DateTime>(
        'last_attempt_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastErrorCodeMeta = const VerificationMeta(
    'lastErrorCode',
  );
  @override
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
    'last_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastErrorMessageMeta = const VerificationMeta(
    'lastErrorMessage',
  );
  @override
  late final GeneratedColumn<String> lastErrorMessage = GeneratedColumn<String>(
    'last_error_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<DateTime> occurredAt = GeneratedColumn<DateTime>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    operationId,
    storeId,
    billId,
    deviceId,
    deviceSequence,
    operationType,
    baseVersion,
    payloadJson,
    requestHash,
    retryState,
    attemptCount,
    lastAttemptAt,
    lastErrorCode,
    lastErrorMessage,
    occurredAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'draft_outbox_operations';
  @override
  VerificationContext validateIntegrity(
    Insertable<DraftOutboxOperationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationIdMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storeIdMeta);
    }
    if (data.containsKey('bill_id')) {
      context.handle(
        _billIdMeta,
        billId.isAcceptableOrUnknown(data['bill_id']!, _billIdMeta),
      );
    } else if (isInserting) {
      context.missing(_billIdMeta);
    }
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deviceIdMeta);
    }
    if (data.containsKey('device_sequence')) {
      context.handle(
        _deviceSequenceMeta,
        deviceSequence.isAcceptableOrUnknown(
          data['device_sequence']!,
          _deviceSequenceMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_deviceSequenceMeta);
    }
    if (data.containsKey('operation_type')) {
      context.handle(
        _operationTypeMeta,
        operationType.isAcceptableOrUnknown(
          data['operation_type']!,
          _operationTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationTypeMeta);
    }
    if (data.containsKey('base_version')) {
      context.handle(
        _baseVersionMeta,
        baseVersion.isAcceptableOrUnknown(
          data['base_version']!,
          _baseVersionMeta,
        ),
      );
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('request_hash')) {
      context.handle(
        _requestHashMeta,
        requestHash.isAcceptableOrUnknown(
          data['request_hash']!,
          _requestHashMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_requestHashMeta);
    }
    if (data.containsKey('retry_state')) {
      context.handle(
        _retryStateMeta,
        retryState.isAcceptableOrUnknown(data['retry_state']!, _retryStateMeta),
      );
    }
    if (data.containsKey('attempt_count')) {
      context.handle(
        _attemptCountMeta,
        attemptCount.isAcceptableOrUnknown(
          data['attempt_count']!,
          _attemptCountMeta,
        ),
      );
    }
    if (data.containsKey('last_attempt_at')) {
      context.handle(
        _lastAttemptAtMeta,
        lastAttemptAt.isAcceptableOrUnknown(
          data['last_attempt_at']!,
          _lastAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
        _lastErrorCodeMeta,
        lastErrorCode.isAcceptableOrUnknown(
          data['last_error_code']!,
          _lastErrorCodeMeta,
        ),
      );
    }
    if (data.containsKey('last_error_message')) {
      context.handle(
        _lastErrorMessageMeta,
        lastErrorMessage.isAcceptableOrUnknown(
          data['last_error_message']!,
          _lastErrorMessageMeta,
        ),
      );
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {operationId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {deviceId, deviceSequence},
  ];
  @override
  DraftOutboxOperationRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DraftOutboxOperationRow(
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      billId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bill_id'],
      )!,
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      )!,
      deviceSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}device_sequence'],
      )!,
      operationType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_type'],
      )!,
      baseVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_version'],
      ),
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      requestHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}request_hash'],
      )!,
      retryState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}retry_state'],
      )!,
      attemptCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempt_count'],
      )!,
      lastAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_attempt_at'],
      ),
      lastErrorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error_code'],
      ),
      lastErrorMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error_message'],
      ),
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}occurred_at'],
      )!,
    );
  }

  @override
  $DraftOutboxOperationsTable createAlias(String alias) {
    return $DraftOutboxOperationsTable(attachedDatabase, alias);
  }
}

class DraftOutboxOperationRow extends DataClass
    implements Insertable<DraftOutboxOperationRow> {
  final String operationId;
  final String storeId;
  final String billId;
  final String deviceId;
  final int deviceSequence;
  final String operationType;
  final int? baseVersion;
  final String payloadJson;
  final String requestHash;
  final String retryState;
  final int attemptCount;
  final DateTime? lastAttemptAt;
  final String? lastErrorCode;
  final String? lastErrorMessage;
  final DateTime occurredAt;
  const DraftOutboxOperationRow({
    required this.operationId,
    required this.storeId,
    required this.billId,
    required this.deviceId,
    required this.deviceSequence,
    required this.operationType,
    this.baseVersion,
    required this.payloadJson,
    required this.requestHash,
    required this.retryState,
    required this.attemptCount,
    this.lastAttemptAt,
    this.lastErrorCode,
    this.lastErrorMessage,
    required this.occurredAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['operation_id'] = Variable<String>(operationId);
    map['store_id'] = Variable<String>(storeId);
    map['bill_id'] = Variable<String>(billId);
    map['device_id'] = Variable<String>(deviceId);
    map['device_sequence'] = Variable<int>(deviceSequence);
    map['operation_type'] = Variable<String>(operationType);
    if (!nullToAbsent || baseVersion != null) {
      map['base_version'] = Variable<int>(baseVersion);
    }
    map['payload_json'] = Variable<String>(payloadJson);
    map['request_hash'] = Variable<String>(requestHash);
    map['retry_state'] = Variable<String>(retryState);
    map['attempt_count'] = Variable<int>(attemptCount);
    if (!nullToAbsent || lastAttemptAt != null) {
      map['last_attempt_at'] = Variable<DateTime>(lastAttemptAt);
    }
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    if (!nullToAbsent || lastErrorMessage != null) {
      map['last_error_message'] = Variable<String>(lastErrorMessage);
    }
    map['occurred_at'] = Variable<DateTime>(occurredAt);
    return map;
  }

  DraftOutboxOperationsCompanion toCompanion(bool nullToAbsent) {
    return DraftOutboxOperationsCompanion(
      operationId: Value(operationId),
      storeId: Value(storeId),
      billId: Value(billId),
      deviceId: Value(deviceId),
      deviceSequence: Value(deviceSequence),
      operationType: Value(operationType),
      baseVersion: baseVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(baseVersion),
      payloadJson: Value(payloadJson),
      requestHash: Value(requestHash),
      retryState: Value(retryState),
      attemptCount: Value(attemptCount),
      lastAttemptAt: lastAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastAttemptAt),
      lastErrorCode: lastErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorCode),
      lastErrorMessage: lastErrorMessage == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorMessage),
      occurredAt: Value(occurredAt),
    );
  }

  factory DraftOutboxOperationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DraftOutboxOperationRow(
      operationId: serializer.fromJson<String>(json['operationId']),
      storeId: serializer.fromJson<String>(json['storeId']),
      billId: serializer.fromJson<String>(json['billId']),
      deviceId: serializer.fromJson<String>(json['deviceId']),
      deviceSequence: serializer.fromJson<int>(json['deviceSequence']),
      operationType: serializer.fromJson<String>(json['operationType']),
      baseVersion: serializer.fromJson<int?>(json['baseVersion']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      requestHash: serializer.fromJson<String>(json['requestHash']),
      retryState: serializer.fromJson<String>(json['retryState']),
      attemptCount: serializer.fromJson<int>(json['attemptCount']),
      lastAttemptAt: serializer.fromJson<DateTime?>(json['lastAttemptAt']),
      lastErrorCode: serializer.fromJson<String?>(json['lastErrorCode']),
      lastErrorMessage: serializer.fromJson<String?>(json['lastErrorMessage']),
      occurredAt: serializer.fromJson<DateTime>(json['occurredAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'operationId': serializer.toJson<String>(operationId),
      'storeId': serializer.toJson<String>(storeId),
      'billId': serializer.toJson<String>(billId),
      'deviceId': serializer.toJson<String>(deviceId),
      'deviceSequence': serializer.toJson<int>(deviceSequence),
      'operationType': serializer.toJson<String>(operationType),
      'baseVersion': serializer.toJson<int?>(baseVersion),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'requestHash': serializer.toJson<String>(requestHash),
      'retryState': serializer.toJson<String>(retryState),
      'attemptCount': serializer.toJson<int>(attemptCount),
      'lastAttemptAt': serializer.toJson<DateTime?>(lastAttemptAt),
      'lastErrorCode': serializer.toJson<String?>(lastErrorCode),
      'lastErrorMessage': serializer.toJson<String?>(lastErrorMessage),
      'occurredAt': serializer.toJson<DateTime>(occurredAt),
    };
  }

  DraftOutboxOperationRow copyWith({
    String? operationId,
    String? storeId,
    String? billId,
    String? deviceId,
    int? deviceSequence,
    String? operationType,
    Value<int?> baseVersion = const Value.absent(),
    String? payloadJson,
    String? requestHash,
    String? retryState,
    int? attemptCount,
    Value<DateTime?> lastAttemptAt = const Value.absent(),
    Value<String?> lastErrorCode = const Value.absent(),
    Value<String?> lastErrorMessage = const Value.absent(),
    DateTime? occurredAt,
  }) => DraftOutboxOperationRow(
    operationId: operationId ?? this.operationId,
    storeId: storeId ?? this.storeId,
    billId: billId ?? this.billId,
    deviceId: deviceId ?? this.deviceId,
    deviceSequence: deviceSequence ?? this.deviceSequence,
    operationType: operationType ?? this.operationType,
    baseVersion: baseVersion.present ? baseVersion.value : this.baseVersion,
    payloadJson: payloadJson ?? this.payloadJson,
    requestHash: requestHash ?? this.requestHash,
    retryState: retryState ?? this.retryState,
    attemptCount: attemptCount ?? this.attemptCount,
    lastAttemptAt: lastAttemptAt.present
        ? lastAttemptAt.value
        : this.lastAttemptAt,
    lastErrorCode: lastErrorCode.present
        ? lastErrorCode.value
        : this.lastErrorCode,
    lastErrorMessage: lastErrorMessage.present
        ? lastErrorMessage.value
        : this.lastErrorMessage,
    occurredAt: occurredAt ?? this.occurredAt,
  );
  DraftOutboxOperationRow copyWithCompanion(
    DraftOutboxOperationsCompanion data,
  ) {
    return DraftOutboxOperationRow(
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      billId: data.billId.present ? data.billId.value : this.billId,
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      deviceSequence: data.deviceSequence.present
          ? data.deviceSequence.value
          : this.deviceSequence,
      operationType: data.operationType.present
          ? data.operationType.value
          : this.operationType,
      baseVersion: data.baseVersion.present
          ? data.baseVersion.value
          : this.baseVersion,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      requestHash: data.requestHash.present
          ? data.requestHash.value
          : this.requestHash,
      retryState: data.retryState.present
          ? data.retryState.value
          : this.retryState,
      attemptCount: data.attemptCount.present
          ? data.attemptCount.value
          : this.attemptCount,
      lastAttemptAt: data.lastAttemptAt.present
          ? data.lastAttemptAt.value
          : this.lastAttemptAt,
      lastErrorCode: data.lastErrorCode.present
          ? data.lastErrorCode.value
          : this.lastErrorCode,
      lastErrorMessage: data.lastErrorMessage.present
          ? data.lastErrorMessage.value
          : this.lastErrorMessage,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DraftOutboxOperationRow(')
          ..write('operationId: $operationId, ')
          ..write('storeId: $storeId, ')
          ..write('billId: $billId, ')
          ..write('deviceId: $deviceId, ')
          ..write('deviceSequence: $deviceSequence, ')
          ..write('operationType: $operationType, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('requestHash: $requestHash, ')
          ..write('retryState: $retryState, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('lastAttemptAt: $lastAttemptAt, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('lastErrorMessage: $lastErrorMessage, ')
          ..write('occurredAt: $occurredAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    operationId,
    storeId,
    billId,
    deviceId,
    deviceSequence,
    operationType,
    baseVersion,
    payloadJson,
    requestHash,
    retryState,
    attemptCount,
    lastAttemptAt,
    lastErrorCode,
    lastErrorMessage,
    occurredAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DraftOutboxOperationRow &&
          other.operationId == this.operationId &&
          other.storeId == this.storeId &&
          other.billId == this.billId &&
          other.deviceId == this.deviceId &&
          other.deviceSequence == this.deviceSequence &&
          other.operationType == this.operationType &&
          other.baseVersion == this.baseVersion &&
          other.payloadJson == this.payloadJson &&
          other.requestHash == this.requestHash &&
          other.retryState == this.retryState &&
          other.attemptCount == this.attemptCount &&
          other.lastAttemptAt == this.lastAttemptAt &&
          other.lastErrorCode == this.lastErrorCode &&
          other.lastErrorMessage == this.lastErrorMessage &&
          other.occurredAt == this.occurredAt);
}

class DraftOutboxOperationsCompanion
    extends UpdateCompanion<DraftOutboxOperationRow> {
  final Value<String> operationId;
  final Value<String> storeId;
  final Value<String> billId;
  final Value<String> deviceId;
  final Value<int> deviceSequence;
  final Value<String> operationType;
  final Value<int?> baseVersion;
  final Value<String> payloadJson;
  final Value<String> requestHash;
  final Value<String> retryState;
  final Value<int> attemptCount;
  final Value<DateTime?> lastAttemptAt;
  final Value<String?> lastErrorCode;
  final Value<String?> lastErrorMessage;
  final Value<DateTime> occurredAt;
  final Value<int> rowid;
  const DraftOutboxOperationsCompanion({
    this.operationId = const Value.absent(),
    this.storeId = const Value.absent(),
    this.billId = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.deviceSequence = const Value.absent(),
    this.operationType = const Value.absent(),
    this.baseVersion = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.requestHash = const Value.absent(),
    this.retryState = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.lastAttemptAt = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.lastErrorMessage = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DraftOutboxOperationsCompanion.insert({
    required String operationId,
    required String storeId,
    required String billId,
    required String deviceId,
    required int deviceSequence,
    required String operationType,
    this.baseVersion = const Value.absent(),
    required String payloadJson,
    required String requestHash,
    this.retryState = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.lastAttemptAt = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.lastErrorMessage = const Value.absent(),
    required DateTime occurredAt,
    this.rowid = const Value.absent(),
  }) : operationId = Value(operationId),
       storeId = Value(storeId),
       billId = Value(billId),
       deviceId = Value(deviceId),
       deviceSequence = Value(deviceSequence),
       operationType = Value(operationType),
       payloadJson = Value(payloadJson),
       requestHash = Value(requestHash),
       occurredAt = Value(occurredAt);
  static Insertable<DraftOutboxOperationRow> custom({
    Expression<String>? operationId,
    Expression<String>? storeId,
    Expression<String>? billId,
    Expression<String>? deviceId,
    Expression<int>? deviceSequence,
    Expression<String>? operationType,
    Expression<int>? baseVersion,
    Expression<String>? payloadJson,
    Expression<String>? requestHash,
    Expression<String>? retryState,
    Expression<int>? attemptCount,
    Expression<DateTime>? lastAttemptAt,
    Expression<String>? lastErrorCode,
    Expression<String>? lastErrorMessage,
    Expression<DateTime>? occurredAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (operationId != null) 'operation_id': operationId,
      if (storeId != null) 'store_id': storeId,
      if (billId != null) 'bill_id': billId,
      if (deviceId != null) 'device_id': deviceId,
      if (deviceSequence != null) 'device_sequence': deviceSequence,
      if (operationType != null) 'operation_type': operationType,
      if (baseVersion != null) 'base_version': baseVersion,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (requestHash != null) 'request_hash': requestHash,
      if (retryState != null) 'retry_state': retryState,
      if (attemptCount != null) 'attempt_count': attemptCount,
      if (lastAttemptAt != null) 'last_attempt_at': lastAttemptAt,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
      if (lastErrorMessage != null) 'last_error_message': lastErrorMessage,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DraftOutboxOperationsCompanion copyWith({
    Value<String>? operationId,
    Value<String>? storeId,
    Value<String>? billId,
    Value<String>? deviceId,
    Value<int>? deviceSequence,
    Value<String>? operationType,
    Value<int?>? baseVersion,
    Value<String>? payloadJson,
    Value<String>? requestHash,
    Value<String>? retryState,
    Value<int>? attemptCount,
    Value<DateTime?>? lastAttemptAt,
    Value<String?>? lastErrorCode,
    Value<String?>? lastErrorMessage,
    Value<DateTime>? occurredAt,
    Value<int>? rowid,
  }) {
    return DraftOutboxOperationsCompanion(
      operationId: operationId ?? this.operationId,
      storeId: storeId ?? this.storeId,
      billId: billId ?? this.billId,
      deviceId: deviceId ?? this.deviceId,
      deviceSequence: deviceSequence ?? this.deviceSequence,
      operationType: operationType ?? this.operationType,
      baseVersion: baseVersion ?? this.baseVersion,
      payloadJson: payloadJson ?? this.payloadJson,
      requestHash: requestHash ?? this.requestHash,
      retryState: retryState ?? this.retryState,
      attemptCount: attemptCount ?? this.attemptCount,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      lastErrorMessage: lastErrorMessage ?? this.lastErrorMessage,
      occurredAt: occurredAt ?? this.occurredAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (billId.present) {
      map['bill_id'] = Variable<String>(billId.value);
    }
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (deviceSequence.present) {
      map['device_sequence'] = Variable<int>(deviceSequence.value);
    }
    if (operationType.present) {
      map['operation_type'] = Variable<String>(operationType.value);
    }
    if (baseVersion.present) {
      map['base_version'] = Variable<int>(baseVersion.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (requestHash.present) {
      map['request_hash'] = Variable<String>(requestHash.value);
    }
    if (retryState.present) {
      map['retry_state'] = Variable<String>(retryState.value);
    }
    if (attemptCount.present) {
      map['attempt_count'] = Variable<int>(attemptCount.value);
    }
    if (lastAttemptAt.present) {
      map['last_attempt_at'] = Variable<DateTime>(lastAttemptAt.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    if (lastErrorMessage.present) {
      map['last_error_message'] = Variable<String>(lastErrorMessage.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<DateTime>(occurredAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DraftOutboxOperationsCompanion(')
          ..write('operationId: $operationId, ')
          ..write('storeId: $storeId, ')
          ..write('billId: $billId, ')
          ..write('deviceId: $deviceId, ')
          ..write('deviceSequence: $deviceSequence, ')
          ..write('operationType: $operationType, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('requestHash: $requestHash, ')
          ..write('retryState: $retryState, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('lastAttemptAt: $lastAttemptAt, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('lastErrorMessage: $lastErrorMessage, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ProductsTable products = $ProductsTable(this);
  late final $SellingOptionsTable sellingOptions = $SellingOptionsTable(this);
  late final $StockTransactionsTable stockTransactions =
      $StockTransactionsTable(this);
  late final $BillsTable bills = $BillsTable(this);
  late final $BillLinesTable billLines = $BillLinesTable(this);
  late final $CustomersTable customers = $CustomersTable(this);
  late final $BillSettlementsTable billSettlements = $BillSettlementsTable(
    this,
  );
  late final $StorePaymentProfilesTable storePaymentProfiles =
      $StorePaymentProfilesTable(this);
  late final $SyncMetadataTable syncMetadata = $SyncMetadataTable(this);
  late final $ProductEmbeddingsTable productEmbeddings =
      $ProductEmbeddingsTable(this);
  late final $DeviceIdentitiesTable deviceIdentities = $DeviceIdentitiesTable(
    this,
  );
  late final $OfflineSessionsTable offlineSessions = $OfflineSessionsTable(
    this,
  );
  late final $DraftOutboxOperationsTable draftOutboxOperations =
      $DraftOutboxOperationsTable(this);
  late final Index productsBarcodeIdx = Index(
    'products_barcode_idx',
    'CREATE INDEX products_barcode_idx ON products (barcode)',
  );
  late final Index productsActiveNameIdx = Index(
    'products_active_name_idx',
    'CREATE INDEX products_active_name_idx ON products (is_active, name)',
  );
  late final Index sellingOptionsProductActiveSortIdx = Index(
    'selling_options_product_active_sort_idx',
    'CREATE INDEX selling_options_product_active_sort_idx ON selling_options (product_id, is_active, sort_order)',
  );
  late final Index sellingOptionsBarcodeIdx = Index(
    'selling_options_barcode_idx',
    'CREATE INDEX selling_options_barcode_idx ON selling_options (barcode)',
  );
  late final Index billsStoreStatusUpdatedIdx = Index(
    'bills_store_status_updated_idx',
    'CREATE INDEX bills_store_status_updated_idx ON bills (store_id, status, updated_at)',
  );
  late final Index productEmbeddingsProductModelIdx = Index(
    'product_embeddings_product_model_idx',
    'CREATE INDEX product_embeddings_product_model_idx ON product_embeddings (product_id, model_id)',
  );
  late final Index draftOutboxStoreBillSeqIdx = Index(
    'draft_outbox_store_bill_seq_idx',
    'CREATE INDEX draft_outbox_store_bill_seq_idx ON draft_outbox_operations (store_id, bill_id, device_sequence)',
  );
  late final Index draftOutboxRetrySeqIdx = Index(
    'draft_outbox_retry_seq_idx',
    'CREATE INDEX draft_outbox_retry_seq_idx ON draft_outbox_operations (retry_state, device_sequence)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    products,
    sellingOptions,
    stockTransactions,
    bills,
    billLines,
    customers,
    billSettlements,
    storePaymentProfiles,
    syncMetadata,
    productEmbeddings,
    deviceIdentities,
    offlineSessions,
    draftOutboxOperations,
    productsBarcodeIdx,
    productsActiveNameIdx,
    sellingOptionsProductActiveSortIdx,
    sellingOptionsBarcodeIdx,
    billsStoreStatusUpdatedIdx,
    productEmbeddingsProductModelIdx,
    draftOutboxStoreBillSeqIdx,
    draftOutboxRetrySeqIdx,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'products',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('selling_options', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'bills',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('bill_lines', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'bills',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('bill_settlements', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ProductsTableCreateCompanionBuilder = ProductsCompanion Function({
  required String id,
  Value<String?> barcode,
  required String name,
  Value<String?> imagePath,
  Value<String?> category,
  Value<String?> hsnCode,
  required int costPricePaise,
  Value<int?> costBasisBaseQuantity,
  required int defaultSellingPricePaise,
  required String baseUnit,
  Value<int> stockBaseQuantity,
  Value<int> committedBaseQuantity,
  Value<int?> lowStockThresholdBaseQuantity,
  Value<bool> isActive,
  Value<DateTime?> deactivatedAt,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $$ProductsTableUpdateCompanionBuilder = ProductsCompanion Function({
  Value<String> id,
  Value<String?> barcode,
  Value<String> name,
  Value<String?> imagePath,
  Value<String?> category,
  Value<String?> hsnCode,
  Value<int> costPricePaise,
  Value<int?> costBasisBaseQuantity,
  Value<int> defaultSellingPricePaise,
  Value<String> baseUnit,
  Value<int> stockBaseQuantity,
  Value<int> committedBaseQuantity,
  Value<int?> lowStockThresholdBaseQuantity,
  Value<bool> isActive,
  Value<DateTime?> deactivatedAt,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> version,
  Value<int> rowid,
});

final class $$ProductsTableReferences
    extends BaseReferences<_$AppDatabase, $ProductsTable, ProductRow> {
  $$ProductsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$SellingOptionsTable, List<SellingOptionRow>>
  _sellingOptionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.sellingOptions,
    aliasName: 'products__id__selling_options__product_id',
  );

  $$SellingOptionsTableProcessedTableManager get sellingOptionsRefs {
    final manager = $$SellingOptionsTableTableManager(
      $_db,
      $_db.sellingOptions,
    ).filter((f) => f.productId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sellingOptionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StockTransactionsTable, List<StockTransactionRow>>
  _stockTransactionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.stockTransactions,
        aliasName: 'products__id__stock_transactions__product_id',
      );

  $$StockTransactionsTableProcessedTableManager get stockTransactionsRefs {
    final manager = $$StockTransactionsTableTableManager(
      $_db,
      $_db.stockTransactions,
    ).filter((f) => f.productId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _stockTransactionsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BillLinesTable, List<BillLineRow>>
  _billLinesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.billLines,
    aliasName: 'products__id__bill_lines__product_id',
  );

  $$BillLinesTableProcessedTableManager get billLinesRefs {
    final manager = $$BillLinesTableTableManager(
      $_db,
      $_db.billLines,
    ).filter((f) => f.productId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_billLinesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ProductsTableFilterComposer
    extends Composer<_$AppDatabase, $ProductsTable> {
  $$ProductsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get imagePath => $composableBuilder(
    column: $table.imagePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hsnCode => $composableBuilder(
    column: $table.hsnCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get costPricePaise => $composableBuilder(
    column: $table.costPricePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get costBasisBaseQuantity => $composableBuilder(
    column: $table.costBasisBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get defaultSellingPricePaise => $composableBuilder(
    column: $table.defaultSellingPricePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseUnit => $composableBuilder(
    column: $table.baseUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stockBaseQuantity => $composableBuilder(
    column: $table.stockBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get committedBaseQuantity => $composableBuilder(
    column: $table.committedBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lowStockThresholdBaseQuantity => $composableBuilder(
    column: $table.lowStockThresholdBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get deactivatedAt => $composableBuilder(
    column: $table.deactivatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> sellingOptionsRefs(
    Expression<bool> Function($$SellingOptionsTableFilterComposer f) f,
  ) {
    final $$SellingOptionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sellingOptions,
      getReferencedColumn: (t) => t.productId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SellingOptionsTableFilterComposer(
            $db: $db,
            $table: $db.sellingOptions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> stockTransactionsRefs(
    Expression<bool> Function($$StockTransactionsTableFilterComposer f) f,
  ) {
    final $$StockTransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.stockTransactions,
      getReferencedColumn: (t) => t.productId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StockTransactionsTableFilterComposer(
            $db: $db,
            $table: $db.stockTransactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> billLinesRefs(
    Expression<bool> Function($$BillLinesTableFilterComposer f) f,
  ) {
    final $$BillLinesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billLines,
      getReferencedColumn: (t) => t.productId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillLinesTableFilterComposer(
            $db: $db,
            $table: $db.billLines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProductsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProductsTable> {
  $$ProductsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get imagePath => $composableBuilder(
    column: $table.imagePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hsnCode => $composableBuilder(
    column: $table.hsnCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get costPricePaise => $composableBuilder(
    column: $table.costPricePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get costBasisBaseQuantity => $composableBuilder(
    column: $table.costBasisBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get defaultSellingPricePaise => $composableBuilder(
    column: $table.defaultSellingPricePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseUnit => $composableBuilder(
    column: $table.baseUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stockBaseQuantity => $composableBuilder(
    column: $table.stockBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get committedBaseQuantity => $composableBuilder(
    column: $table.committedBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lowStockThresholdBaseQuantity => $composableBuilder(
    column: $table.lowStockThresholdBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get deactivatedAt => $composableBuilder(
    column: $table.deactivatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProductsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProductsTable> {
  $$ProductsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get barcode =>
      $composableBuilder(column: $table.barcode, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get imagePath =>
      $composableBuilder(column: $table.imagePath, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get hsnCode =>
      $composableBuilder(column: $table.hsnCode, builder: (column) => column);

  GeneratedColumn<int> get costPricePaise => $composableBuilder(
    column: $table.costPricePaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get costBasisBaseQuantity => $composableBuilder(
    column: $table.costBasisBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get defaultSellingPricePaise => $composableBuilder(
    column: $table.defaultSellingPricePaise,
    builder: (column) => column,
  );

  GeneratedColumn<String> get baseUnit =>
      $composableBuilder(column: $table.baseUnit, builder: (column) => column);

  GeneratedColumn<int> get stockBaseQuantity => $composableBuilder(
    column: $table.stockBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get committedBaseQuantity => $composableBuilder(
    column: $table.committedBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lowStockThresholdBaseQuantity => $composableBuilder(
    column: $table.lowStockThresholdBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<DateTime> get deactivatedAt => $composableBuilder(
    column: $table.deactivatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  Expression<T> sellingOptionsRefs<T extends Object>(
    Expression<T> Function($$SellingOptionsTableAnnotationComposer a) f,
  ) {
    final $$SellingOptionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sellingOptions,
      getReferencedColumn: (t) => t.productId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SellingOptionsTableAnnotationComposer(
            $db: $db,
            $table: $db.sellingOptions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> stockTransactionsRefs<T extends Object>(
    Expression<T> Function($$StockTransactionsTableAnnotationComposer a) f,
  ) {
    final $$StockTransactionsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.stockTransactions,
          getReferencedColumn: (t) => t.productId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$StockTransactionsTableAnnotationComposer(
                $db: $db,
                $table: $db.stockTransactions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> billLinesRefs<T extends Object>(
    Expression<T> Function($$BillLinesTableAnnotationComposer a) f,
  ) {
    final $$BillLinesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billLines,
      getReferencedColumn: (t) => t.productId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillLinesTableAnnotationComposer(
            $db: $db,
            $table: $db.billLines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProductsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProductsTable,
          ProductRow,
          $$ProductsTableFilterComposer,
          $$ProductsTableOrderingComposer,
          $$ProductsTableAnnotationComposer,
          $$ProductsTableCreateCompanionBuilder,
          $$ProductsTableUpdateCompanionBuilder,
          (ProductRow, $$ProductsTableReferences),
          ProductRow,
          PrefetchHooks Function({
            bool sellingOptionsRefs,
            bool stockTransactionsRefs,
            bool billLinesRefs,
          })
        > {
  $$ProductsTableTableManager(_$AppDatabase db, $ProductsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProductsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProductsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProductsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> barcode = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> imagePath = const Value.absent(),
                Value<String?> category = const Value.absent(),
                Value<String?> hsnCode = const Value.absent(),
                Value<int> costPricePaise = const Value.absent(),
                Value<int?> costBasisBaseQuantity = const Value.absent(),
                Value<int> defaultSellingPricePaise = const Value.absent(),
                Value<String> baseUnit = const Value.absent(),
                Value<int> stockBaseQuantity = const Value.absent(),
                Value<int> committedBaseQuantity = const Value.absent(),
                Value<int?> lowStockThresholdBaseQuantity =
                    const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<DateTime?> deactivatedAt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProductsCompanion(
                id: id,
                barcode: barcode,
                name: name,
                imagePath: imagePath,
                category: category,
                hsnCode: hsnCode,
                costPricePaise: costPricePaise,
                costBasisBaseQuantity: costBasisBaseQuantity,
                defaultSellingPricePaise: defaultSellingPricePaise,
                baseUnit: baseUnit,
                stockBaseQuantity: stockBaseQuantity,
                committedBaseQuantity: committedBaseQuantity,
                lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity,
                isActive: isActive,
                deactivatedAt: deactivatedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> barcode = const Value.absent(),
                required String name,
                Value<String?> imagePath = const Value.absent(),
                Value<String?> category = const Value.absent(),
                Value<String?> hsnCode = const Value.absent(),
                required int costPricePaise,
                Value<int?> costBasisBaseQuantity = const Value.absent(),
                required int defaultSellingPricePaise,
                required String baseUnit,
                Value<int> stockBaseQuantity = const Value.absent(),
                Value<int> committedBaseQuantity = const Value.absent(),
                Value<int?> lowStockThresholdBaseQuantity =
                    const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<DateTime?> deactivatedAt = const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProductsCompanion.insert(
                id: id,
                barcode: barcode,
                name: name,
                imagePath: imagePath,
                category: category,
                hsnCode: hsnCode,
                costPricePaise: costPricePaise,
                costBasisBaseQuantity: costBasisBaseQuantity,
                defaultSellingPricePaise: defaultSellingPricePaise,
                baseUnit: baseUnit,
                stockBaseQuantity: stockBaseQuantity,
                committedBaseQuantity: committedBaseQuantity,
                lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity,
                isActive: isActive,
                deactivatedAt: deactivatedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProductsTable, ProductRow>(table),
                  $$ProductsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                sellingOptionsRefs = false,
                stockTransactionsRefs = false,
                billLinesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sellingOptionsRefs) db.sellingOptions,
                    if (stockTransactionsRefs) db.stockTransactions,
                    if (billLinesRefs) db.billLines,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sellingOptionsRefs)
                        await $_getPrefetchedData<
                          ProductRow,
                          $ProductsTable,
                          SellingOptionRow
                        >(
                          currentTable: table,
                          referencedTable: $$ProductsTableReferences
                              ._sellingOptionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProductsTableReferences(
                                db,
                                table,
                                p0,
                              ).sellingOptionsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.productId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (stockTransactionsRefs)
                        await $_getPrefetchedData<
                          ProductRow,
                          $ProductsTable,
                          StockTransactionRow
                        >(
                          currentTable: table,
                          referencedTable: $$ProductsTableReferences
                              ._stockTransactionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProductsTableReferences(
                                db,
                                table,
                                p0,
                              ).stockTransactionsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.productId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (billLinesRefs)
                        await $_getPrefetchedData<
                          ProductRow,
                          $ProductsTable,
                          BillLineRow
                        >(
                          currentTable: table,
                          referencedTable: $$ProductsTableReferences
                              ._billLinesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProductsTableReferences(
                                db,
                                table,
                                p0,
                              ).billLinesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.productId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ProductsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProductsTable,
      ProductRow,
      $$ProductsTableFilterComposer,
      $$ProductsTableOrderingComposer,
      $$ProductsTableAnnotationComposer,
      $$ProductsTableCreateCompanionBuilder,
      $$ProductsTableUpdateCompanionBuilder,
      (ProductRow, $$ProductsTableReferences),
      ProductRow,
      PrefetchHooks Function({
        bool sellingOptionsRefs,
        bool stockTransactionsRefs,
        bool billLinesRefs,
      })
    >;
typedef $$SellingOptionsTableCreateCompanionBuilder =
    SellingOptionsCompanion Function({
      required String id,
      required String productId,
      required String label,
      required int baseUnitsPerInputUnit,
      required int pricePaise,
      required int pricedBaseQuantity,
      required int sortOrder,
      Value<String> kind,
      Value<bool> isActive,
      Value<String?> barcode,
      Value<int> version,
      Value<DateTime?> createdAt,
      Value<DateTime?> updatedAt,
      Value<int> rowid,
    });
typedef $$SellingOptionsTableUpdateCompanionBuilder =
    SellingOptionsCompanion Function({
      Value<String> id,
      Value<String> productId,
      Value<String> label,
      Value<int> baseUnitsPerInputUnit,
      Value<int> pricePaise,
      Value<int> pricedBaseQuantity,
      Value<int> sortOrder,
      Value<String> kind,
      Value<bool> isActive,
      Value<String?> barcode,
      Value<int> version,
      Value<DateTime?> createdAt,
      Value<DateTime?> updatedAt,
      Value<int> rowid,
    });

final class $$SellingOptionsTableReferences
    extends
        BaseReferences<_$AppDatabase, $SellingOptionsTable, SellingOptionRow> {
  $$SellingOptionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ProductsTable _productIdTable(_$AppDatabase db) =>
      db.products.createAlias('selling_options__product_id__products__id');

  $$ProductsTableProcessedTableManager get productId {
    final $_column = $_itemColumn<String>('product_id')!;

    final manager = $$ProductsTableTableManager(
      $_db,
      $_db.products,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_productIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SellingOptionsTableFilterComposer
    extends Composer<_$AppDatabase, $SellingOptionsTable> {
  $$SellingOptionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseUnitsPerInputUnit => $composableBuilder(
    column: $table.baseUnitsPerInputUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pricePaise => $composableBuilder(
    column: $table.pricePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pricedBaseQuantity => $composableBuilder(
    column: $table.pricedBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ProductsTableFilterComposer get productId {
    final $$ProductsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableFilterComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SellingOptionsTableOrderingComposer
    extends Composer<_$AppDatabase, $SellingOptionsTable> {
  $$SellingOptionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseUnitsPerInputUnit => $composableBuilder(
    column: $table.baseUnitsPerInputUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pricePaise => $composableBuilder(
    column: $table.pricePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pricedBaseQuantity => $composableBuilder(
    column: $table.pricedBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ProductsTableOrderingComposer get productId {
    final $$ProductsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableOrderingComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SellingOptionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SellingOptionsTable> {
  $$SellingOptionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<int> get baseUnitsPerInputUnit => $composableBuilder(
    column: $table.baseUnitsPerInputUnit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pricePaise => $composableBuilder(
    column: $table.pricePaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pricedBaseQuantity => $composableBuilder(
    column: $table.pricedBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<String> get barcode =>
      $composableBuilder(column: $table.barcode, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ProductsTableAnnotationComposer get productId {
    final $$ProductsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableAnnotationComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SellingOptionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SellingOptionsTable,
          SellingOptionRow,
          $$SellingOptionsTableFilterComposer,
          $$SellingOptionsTableOrderingComposer,
          $$SellingOptionsTableAnnotationComposer,
          $$SellingOptionsTableCreateCompanionBuilder,
          $$SellingOptionsTableUpdateCompanionBuilder,
          (SellingOptionRow, $$SellingOptionsTableReferences),
          SellingOptionRow,
          PrefetchHooks Function({bool productId})
        > {
  $$SellingOptionsTableTableManager(
    _$AppDatabase db,
    $SellingOptionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SellingOptionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SellingOptionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SellingOptionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> productId = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<int> baseUnitsPerInputUnit = const Value.absent(),
                Value<int> pricePaise = const Value.absent(),
                Value<int> pricedBaseQuantity = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<String?> barcode = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<DateTime?> createdAt = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SellingOptionsCompanion(
                id: id,
                productId: productId,
                label: label,
                baseUnitsPerInputUnit: baseUnitsPerInputUnit,
                pricePaise: pricePaise,
                pricedBaseQuantity: pricedBaseQuantity,
                sortOrder: sortOrder,
                kind: kind,
                isActive: isActive,
                barcode: barcode,
                version: version,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String productId,
                required String label,
                required int baseUnitsPerInputUnit,
                required int pricePaise,
                required int pricedBaseQuantity,
                required int sortOrder,
                Value<String> kind = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<String?> barcode = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<DateTime?> createdAt = const Value.absent(),
                Value<DateTime?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SellingOptionsCompanion.insert(
                id: id,
                productId: productId,
                label: label,
                baseUnitsPerInputUnit: baseUnitsPerInputUnit,
                pricePaise: pricePaise,
                pricedBaseQuantity: pricedBaseQuantity,
                sortOrder: sortOrder,
                kind: kind,
                isActive: isActive,
                barcode: barcode,
                version: version,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SellingOptionsTable, SellingOptionRow>(table),
                  $$SellingOptionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({productId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (productId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.productId,
                        referencedTable: $$SellingOptionsTableReferences
                            ._productIdTable(db),
                        referencedColumn: $$SellingOptionsTableReferences
                            ._productIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$SellingOptionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SellingOptionsTable,
      SellingOptionRow,
      $$SellingOptionsTableFilterComposer,
      $$SellingOptionsTableOrderingComposer,
      $$SellingOptionsTableAnnotationComposer,
      $$SellingOptionsTableCreateCompanionBuilder,
      $$SellingOptionsTableUpdateCompanionBuilder,
      (SellingOptionRow, $$SellingOptionsTableReferences),
      SellingOptionRow,
      PrefetchHooks Function({bool productId})
    >;
typedef $$StockTransactionsTableCreateCompanionBuilder =
    StockTransactionsCompanion Function({
      required String id,
      required String productId,
      required int deltaBaseQuantity,
      required String type,
      Value<String?> reason,
      required DateTime createdAt,
      Value<String?> receiptKind,
      Value<String?> receiptSellingOptionId,
      Value<String?> receiptInputQuantity,
      Value<String?> receiptInputUnit,
      Value<String?> receiptUnitLabel,
      Value<int?> receiptUnitBaseQuantity,
      Value<int?> receiptTotalCostPaise,
      Value<int?> receiptSellingPricePaise,
      Value<int?> receiptSellingPriceBasisBaseQuantity,
      Value<String?> receiptPrimarySellingOptionId,
      Value<int> rowid,
    });
typedef $$StockTransactionsTableUpdateCompanionBuilder =
    StockTransactionsCompanion Function({
      Value<String> id,
      Value<String> productId,
      Value<int> deltaBaseQuantity,
      Value<String> type,
      Value<String?> reason,
      Value<DateTime> createdAt,
      Value<String?> receiptKind,
      Value<String?> receiptSellingOptionId,
      Value<String?> receiptInputQuantity,
      Value<String?> receiptInputUnit,
      Value<String?> receiptUnitLabel,
      Value<int?> receiptUnitBaseQuantity,
      Value<int?> receiptTotalCostPaise,
      Value<int?> receiptSellingPricePaise,
      Value<int?> receiptSellingPriceBasisBaseQuantity,
      Value<String?> receiptPrimarySellingOptionId,
      Value<int> rowid,
    });

final class $$StockTransactionsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $StockTransactionsTable,
          StockTransactionRow
        > {
  $$StockTransactionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ProductsTable _productIdTable(_$AppDatabase db) =>
      db.products.createAlias('stock_transactions__product_id__products__id');

  $$ProductsTableProcessedTableManager get productId {
    final $_column = $_itemColumn<String>('product_id')!;

    final manager = $$ProductsTableTableManager(
      $_db,
      $_db.products,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_productIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$StockTransactionsTableFilterComposer
    extends Composer<_$AppDatabase, $StockTransactionsTable> {
  $$StockTransactionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deltaBaseQuantity => $composableBuilder(
    column: $table.deltaBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receiptKind => $composableBuilder(
    column: $table.receiptKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receiptSellingOptionId => $composableBuilder(
    column: $table.receiptSellingOptionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receiptInputQuantity => $composableBuilder(
    column: $table.receiptInputQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receiptInputUnit => $composableBuilder(
    column: $table.receiptInputUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get receiptUnitLabel => $composableBuilder(
    column: $table.receiptUnitLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receiptUnitBaseQuantity => $composableBuilder(
    column: $table.receiptUnitBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receiptTotalCostPaise => $composableBuilder(
    column: $table.receiptTotalCostPaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receiptSellingPricePaise => $composableBuilder(
    column: $table.receiptSellingPricePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receiptSellingPriceBasisBaseQuantity =>
      $composableBuilder(
        column: $table.receiptSellingPriceBasisBaseQuantity,
        builder: (column) => ColumnFilters(column),
      );

  ColumnFilters<String> get receiptPrimarySellingOptionId => $composableBuilder(
    column: $table.receiptPrimarySellingOptionId,
    builder: (column) => ColumnFilters(column),
  );

  $$ProductsTableFilterComposer get productId {
    final $$ProductsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableFilterComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StockTransactionsTableOrderingComposer
    extends Composer<_$AppDatabase, $StockTransactionsTable> {
  $$StockTransactionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deltaBaseQuantity => $composableBuilder(
    column: $table.deltaBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receiptKind => $composableBuilder(
    column: $table.receiptKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receiptSellingOptionId => $composableBuilder(
    column: $table.receiptSellingOptionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receiptInputQuantity => $composableBuilder(
    column: $table.receiptInputQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receiptInputUnit => $composableBuilder(
    column: $table.receiptInputUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get receiptUnitLabel => $composableBuilder(
    column: $table.receiptUnitLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receiptUnitBaseQuantity => $composableBuilder(
    column: $table.receiptUnitBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receiptTotalCostPaise => $composableBuilder(
    column: $table.receiptTotalCostPaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receiptSellingPricePaise => $composableBuilder(
    column: $table.receiptSellingPricePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receiptSellingPriceBasisBaseQuantity =>
      $composableBuilder(
        column: $table.receiptSellingPriceBasisBaseQuantity,
        builder: (column) => ColumnOrderings(column),
      );

  ColumnOrderings<String> get receiptPrimarySellingOptionId =>
      $composableBuilder(
        column: $table.receiptPrimarySellingOptionId,
        builder: (column) => ColumnOrderings(column),
      );

  $$ProductsTableOrderingComposer get productId {
    final $$ProductsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableOrderingComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StockTransactionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $StockTransactionsTable> {
  $$StockTransactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get deltaBaseQuantity => $composableBuilder(
    column: $table.deltaBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get receiptKind => $composableBuilder(
    column: $table.receiptKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get receiptSellingOptionId => $composableBuilder(
    column: $table.receiptSellingOptionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get receiptInputQuantity => $composableBuilder(
    column: $table.receiptInputQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<String> get receiptInputUnit => $composableBuilder(
    column: $table.receiptInputUnit,
    builder: (column) => column,
  );

  GeneratedColumn<String> get receiptUnitLabel => $composableBuilder(
    column: $table.receiptUnitLabel,
    builder: (column) => column,
  );

  GeneratedColumn<int> get receiptUnitBaseQuantity => $composableBuilder(
    column: $table.receiptUnitBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get receiptTotalCostPaise => $composableBuilder(
    column: $table.receiptTotalCostPaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get receiptSellingPricePaise => $composableBuilder(
    column: $table.receiptSellingPricePaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get receiptSellingPriceBasisBaseQuantity =>
      $composableBuilder(
        column: $table.receiptSellingPriceBasisBaseQuantity,
        builder: (column) => column,
      );

  GeneratedColumn<String> get receiptPrimarySellingOptionId =>
      $composableBuilder(
        column: $table.receiptPrimarySellingOptionId,
        builder: (column) => column,
      );

  $$ProductsTableAnnotationComposer get productId {
    final $$ProductsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableAnnotationComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StockTransactionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StockTransactionsTable,
          StockTransactionRow,
          $$StockTransactionsTableFilterComposer,
          $$StockTransactionsTableOrderingComposer,
          $$StockTransactionsTableAnnotationComposer,
          $$StockTransactionsTableCreateCompanionBuilder,
          $$StockTransactionsTableUpdateCompanionBuilder,
          (StockTransactionRow, $$StockTransactionsTableReferences),
          StockTransactionRow,
          PrefetchHooks Function({bool productId})
        > {
  $$StockTransactionsTableTableManager(
    _$AppDatabase db,
    $StockTransactionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StockTransactionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StockTransactionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StockTransactionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> productId = const Value.absent(),
                Value<int> deltaBaseQuantity = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String?> reason = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> receiptKind = const Value.absent(),
                Value<String?> receiptSellingOptionId = const Value.absent(),
                Value<String?> receiptInputQuantity = const Value.absent(),
                Value<String?> receiptInputUnit = const Value.absent(),
                Value<String?> receiptUnitLabel = const Value.absent(),
                Value<int?> receiptUnitBaseQuantity = const Value.absent(),
                Value<int?> receiptTotalCostPaise = const Value.absent(),
                Value<int?> receiptSellingPricePaise = const Value.absent(),
                Value<int?> receiptSellingPriceBasisBaseQuantity =
                    const Value.absent(),
                Value<String?> receiptPrimarySellingOptionId =
                    const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StockTransactionsCompanion(
                id: id,
                productId: productId,
                deltaBaseQuantity: deltaBaseQuantity,
                type: type,
                reason: reason,
                createdAt: createdAt,
                receiptKind: receiptKind,
                receiptSellingOptionId: receiptSellingOptionId,
                receiptInputQuantity: receiptInputQuantity,
                receiptInputUnit: receiptInputUnit,
                receiptUnitLabel: receiptUnitLabel,
                receiptUnitBaseQuantity: receiptUnitBaseQuantity,
                receiptTotalCostPaise: receiptTotalCostPaise,
                receiptSellingPricePaise: receiptSellingPricePaise,
                receiptSellingPriceBasisBaseQuantity:
                    receiptSellingPriceBasisBaseQuantity,
                receiptPrimarySellingOptionId: receiptPrimarySellingOptionId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String productId,
                required int deltaBaseQuantity,
                required String type,
                Value<String?> reason = const Value.absent(),
                required DateTime createdAt,
                Value<String?> receiptKind = const Value.absent(),
                Value<String?> receiptSellingOptionId = const Value.absent(),
                Value<String?> receiptInputQuantity = const Value.absent(),
                Value<String?> receiptInputUnit = const Value.absent(),
                Value<String?> receiptUnitLabel = const Value.absent(),
                Value<int?> receiptUnitBaseQuantity = const Value.absent(),
                Value<int?> receiptTotalCostPaise = const Value.absent(),
                Value<int?> receiptSellingPricePaise = const Value.absent(),
                Value<int?> receiptSellingPriceBasisBaseQuantity =
                    const Value.absent(),
                Value<String?> receiptPrimarySellingOptionId =
                    const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StockTransactionsCompanion.insert(
                id: id,
                productId: productId,
                deltaBaseQuantity: deltaBaseQuantity,
                type: type,
                reason: reason,
                createdAt: createdAt,
                receiptKind: receiptKind,
                receiptSellingOptionId: receiptSellingOptionId,
                receiptInputQuantity: receiptInputQuantity,
                receiptInputUnit: receiptInputUnit,
                receiptUnitLabel: receiptUnitLabel,
                receiptUnitBaseQuantity: receiptUnitBaseQuantity,
                receiptTotalCostPaise: receiptTotalCostPaise,
                receiptSellingPricePaise: receiptSellingPricePaise,
                receiptSellingPriceBasisBaseQuantity:
                    receiptSellingPriceBasisBaseQuantity,
                receiptPrimarySellingOptionId: receiptPrimarySellingOptionId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StockTransactionsTable, StockTransactionRow>(
                    table,
                  ),
                  $$StockTransactionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({productId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (productId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.productId,
                        referencedTable: $$StockTransactionsTableReferences
                            ._productIdTable(db),
                        referencedColumn: $$StockTransactionsTableReferences
                            ._productIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$StockTransactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StockTransactionsTable,
      StockTransactionRow,
      $$StockTransactionsTableFilterComposer,
      $$StockTransactionsTableOrderingComposer,
      $$StockTransactionsTableAnnotationComposer,
      $$StockTransactionsTableCreateCompanionBuilder,
      $$StockTransactionsTableUpdateCompanionBuilder,
      (StockTransactionRow, $$StockTransactionsTableReferences),
      StockTransactionRow,
      PrefetchHooks Function({bool productId})
    >;
typedef $$BillsTableCreateCompanionBuilder = BillsCompanion Function({
  required String id,
  Value<String> storeId,
  Value<int?> number,
  Value<int?> localOrdinal,
  required String status,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> completedAt,
  Value<String?> displayName,
  Value<int> serverVersion,
  Value<int> projectedServerVersion,
  Value<String?> creatorUserId,
  Value<String?> ownerDeviceId,
  Value<int?> lastDeviceSequence,
  Value<String> syncState,
  Value<String?> syncErrorCode,
  Value<DateTime?> lastLocalAt,
  Value<DateTime?> lastServerAt,
  Value<int> rowid,
});
typedef $$BillsTableUpdateCompanionBuilder = BillsCompanion Function({
  Value<String> id,
  Value<String> storeId,
  Value<int?> number,
  Value<int?> localOrdinal,
  Value<String> status,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> completedAt,
  Value<String?> displayName,
  Value<int> serverVersion,
  Value<int> projectedServerVersion,
  Value<String?> creatorUserId,
  Value<String?> ownerDeviceId,
  Value<int?> lastDeviceSequence,
  Value<String> syncState,
  Value<String?> syncErrorCode,
  Value<DateTime?> lastLocalAt,
  Value<DateTime?> lastServerAt,
  Value<int> rowid,
});

final class $$BillsTableReferences
    extends BaseReferences<_$AppDatabase, $BillsTable, BillRow> {
  $$BillsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$BillLinesTable, List<BillLineRow>>
  _billLinesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.billLines,
    aliasName: 'bills__id__bill_lines__bill_id',
  );

  $$BillLinesTableProcessedTableManager get billLinesRefs {
    final manager = $$BillLinesTableTableManager(
      $_db,
      $_db.billLines,
    ).filter((f) => f.billId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_billLinesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BillSettlementsTable, List<BillSettlementRow>>
  _billSettlementsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.billSettlements,
    aliasName: 'bills__id__bill_settlements__bill_id',
  );

  $$BillSettlementsTableProcessedTableManager get billSettlementsRefs {
    final manager = $$BillSettlementsTableTableManager(
      $_db,
      $_db.billSettlements,
    ).filter((f) => f.billId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _billSettlementsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$BillsTableFilterComposer extends Composer<_$AppDatabase, $BillsTable> {
  $$BillsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get number => $composableBuilder(
    column: $table.number,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get localOrdinal => $composableBuilder(
    column: $table.localOrdinal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get projectedServerVersion => $composableBuilder(
    column: $table.projectedServerVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creatorUserId => $composableBuilder(
    column: $table.creatorUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerDeviceId => $composableBuilder(
    column: $table.ownerDeviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastDeviceSequence => $composableBuilder(
    column: $table.lastDeviceSequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncState => $composableBuilder(
    column: $table.syncState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncErrorCode => $composableBuilder(
    column: $table.syncErrorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastLocalAt => $composableBuilder(
    column: $table.lastLocalAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastServerAt => $composableBuilder(
    column: $table.lastServerAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> billLinesRefs(
    Expression<bool> Function($$BillLinesTableFilterComposer f) f,
  ) {
    final $$BillLinesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billLines,
      getReferencedColumn: (t) => t.billId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillLinesTableFilterComposer(
            $db: $db,
            $table: $db.billLines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> billSettlementsRefs(
    Expression<bool> Function($$BillSettlementsTableFilterComposer f) f,
  ) {
    final $$BillSettlementsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billSettlements,
      getReferencedColumn: (t) => t.billId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillSettlementsTableFilterComposer(
            $db: $db,
            $table: $db.billSettlements,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$BillsTableOrderingComposer
    extends Composer<_$AppDatabase, $BillsTable> {
  $$BillsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get number => $composableBuilder(
    column: $table.number,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localOrdinal => $composableBuilder(
    column: $table.localOrdinal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get projectedServerVersion => $composableBuilder(
    column: $table.projectedServerVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creatorUserId => $composableBuilder(
    column: $table.creatorUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerDeviceId => $composableBuilder(
    column: $table.ownerDeviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastDeviceSequence => $composableBuilder(
    column: $table.lastDeviceSequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncState => $composableBuilder(
    column: $table.syncState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncErrorCode => $composableBuilder(
    column: $table.syncErrorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastLocalAt => $composableBuilder(
    column: $table.lastLocalAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastServerAt => $composableBuilder(
    column: $table.lastServerAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BillsTableAnnotationComposer
    extends Composer<_$AppDatabase, $BillsTable> {
  $$BillsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<int> get number =>
      $composableBuilder(column: $table.number, builder: (column) => column);

  GeneratedColumn<int> get localOrdinal => $composableBuilder(
    column: $table.localOrdinal,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get projectedServerVersion => $composableBuilder(
    column: $table.projectedServerVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creatorUserId => $composableBuilder(
    column: $table.creatorUserId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ownerDeviceId => $composableBuilder(
    column: $table.ownerDeviceId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastDeviceSequence => $composableBuilder(
    column: $table.lastDeviceSequence,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncState =>
      $composableBuilder(column: $table.syncState, builder: (column) => column);

  GeneratedColumn<String> get syncErrorCode => $composableBuilder(
    column: $table.syncErrorCode,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastLocalAt => $composableBuilder(
    column: $table.lastLocalAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastServerAt => $composableBuilder(
    column: $table.lastServerAt,
    builder: (column) => column,
  );

  Expression<T> billLinesRefs<T extends Object>(
    Expression<T> Function($$BillLinesTableAnnotationComposer a) f,
  ) {
    final $$BillLinesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billLines,
      getReferencedColumn: (t) => t.billId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillLinesTableAnnotationComposer(
            $db: $db,
            $table: $db.billLines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> billSettlementsRefs<T extends Object>(
    Expression<T> Function($$BillSettlementsTableAnnotationComposer a) f,
  ) {
    final $$BillSettlementsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billSettlements,
      getReferencedColumn: (t) => t.billId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillSettlementsTableAnnotationComposer(
            $db: $db,
            $table: $db.billSettlements,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$BillsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BillsTable,
          BillRow,
          $$BillsTableFilterComposer,
          $$BillsTableOrderingComposer,
          $$BillsTableAnnotationComposer,
          $$BillsTableCreateCompanionBuilder,
          $$BillsTableUpdateCompanionBuilder,
          (BillRow, $$BillsTableReferences),
          BillRow,
          PrefetchHooks Function({bool billLinesRefs, bool billSettlementsRefs})
        > {
  $$BillsTableTableManager(_$AppDatabase db, $BillsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BillsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BillsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BillsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<int?> number = const Value.absent(),
                Value<int?> localOrdinal = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> completedAt = const Value.absent(),
                Value<String?> displayName = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<int> projectedServerVersion = const Value.absent(),
                Value<String?> creatorUserId = const Value.absent(),
                Value<String?> ownerDeviceId = const Value.absent(),
                Value<int?> lastDeviceSequence = const Value.absent(),
                Value<String> syncState = const Value.absent(),
                Value<String?> syncErrorCode = const Value.absent(),
                Value<DateTime?> lastLocalAt = const Value.absent(),
                Value<DateTime?> lastServerAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillsCompanion(
                id: id,
                storeId: storeId,
                number: number,
                localOrdinal: localOrdinal,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                displayName: displayName,
                serverVersion: serverVersion,
                projectedServerVersion: projectedServerVersion,
                creatorUserId: creatorUserId,
                ownerDeviceId: ownerDeviceId,
                lastDeviceSequence: lastDeviceSequence,
                syncState: syncState,
                syncErrorCode: syncErrorCode,
                lastLocalAt: lastLocalAt,
                lastServerAt: lastServerAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> storeId = const Value.absent(),
                Value<int?> number = const Value.absent(),
                Value<int?> localOrdinal = const Value.absent(),
                required String status,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> completedAt = const Value.absent(),
                Value<String?> displayName = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<int> projectedServerVersion = const Value.absent(),
                Value<String?> creatorUserId = const Value.absent(),
                Value<String?> ownerDeviceId = const Value.absent(),
                Value<int?> lastDeviceSequence = const Value.absent(),
                Value<String> syncState = const Value.absent(),
                Value<String?> syncErrorCode = const Value.absent(),
                Value<DateTime?> lastLocalAt = const Value.absent(),
                Value<DateTime?> lastServerAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillsCompanion.insert(
                id: id,
                storeId: storeId,
                number: number,
                localOrdinal: localOrdinal,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                displayName: displayName,
                serverVersion: serverVersion,
                projectedServerVersion: projectedServerVersion,
                creatorUserId: creatorUserId,
                ownerDeviceId: ownerDeviceId,
                lastDeviceSequence: lastDeviceSequence,
                syncState: syncState,
                syncErrorCode: syncErrorCode,
                lastLocalAt: lastLocalAt,
                lastServerAt: lastServerAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BillsTable, BillRow>(table),
                  $$BillsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({billLinesRefs = false, billSettlementsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (billLinesRefs) db.billLines,
                    if (billSettlementsRefs) db.billSettlements,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (billLinesRefs)
                        await $_getPrefetchedData<
                          BillRow,
                          $BillsTable,
                          BillLineRow
                        >(
                          currentTable: table,
                          referencedTable: $$BillsTableReferences
                              ._billLinesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BillsTableReferences(
                                db,
                                table,
                                p0,
                              ).billLinesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.billId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (billSettlementsRefs)
                        await $_getPrefetchedData<
                          BillRow,
                          $BillsTable,
                          BillSettlementRow
                        >(
                          currentTable: table,
                          referencedTable: $$BillsTableReferences
                              ._billSettlementsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BillsTableReferences(
                                db,
                                table,
                                p0,
                              ).billSettlementsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.billId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$BillsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BillsTable,
      BillRow,
      $$BillsTableFilterComposer,
      $$BillsTableOrderingComposer,
      $$BillsTableAnnotationComposer,
      $$BillsTableCreateCompanionBuilder,
      $$BillsTableUpdateCompanionBuilder,
      (BillRow, $$BillsTableReferences),
      BillRow,
      PrefetchHooks Function({bool billLinesRefs, bool billSettlementsRefs})
    >;
typedef $$BillLinesTableCreateCompanionBuilder = BillLinesCompanion Function({
  required String id,
  Value<String> storeId,
  required String billId,
  required String productId,
  required String productName,
  required String sellingOptionId,
  required String sellingOptionLabel,
  required int baseUnitsPerInputUnit,
  required int baseQuantity,
  required int unitPricePaise,
  required int pricedBaseQuantity,
  required int lineTotalPaise,
  required DateTime createdAt,
  Value<String> sellingOptionKind,
  Value<String> productBaseUnit,
  Value<int> rowid,
});
typedef $$BillLinesTableUpdateCompanionBuilder = BillLinesCompanion Function({
  Value<String> id,
  Value<String> storeId,
  Value<String> billId,
  Value<String> productId,
  Value<String> productName,
  Value<String> sellingOptionId,
  Value<String> sellingOptionLabel,
  Value<int> baseUnitsPerInputUnit,
  Value<int> baseQuantity,
  Value<int> unitPricePaise,
  Value<int> pricedBaseQuantity,
  Value<int> lineTotalPaise,
  Value<DateTime> createdAt,
  Value<String> sellingOptionKind,
  Value<String> productBaseUnit,
  Value<int> rowid,
});

final class $$BillLinesTableReferences
    extends BaseReferences<_$AppDatabase, $BillLinesTable, BillLineRow> {
  $$BillLinesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BillsTable _billIdTable(_$AppDatabase db) =>
      db.bills.createAlias('bill_lines__bill_id__bills__id');

  $$BillsTableProcessedTableManager get billId {
    final $_column = $_itemColumn<String>('bill_id')!;

    final manager = $$BillsTableTableManager(
      $_db,
      $_db.bills,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_billIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ProductsTable _productIdTable(_$AppDatabase db) =>
      db.products.createAlias('bill_lines__product_id__products__id');

  $$ProductsTableProcessedTableManager get productId {
    final $_column = $_itemColumn<String>('product_id')!;

    final manager = $$ProductsTableTableManager(
      $_db,
      $_db.products,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_productIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$BillLinesTableFilterComposer
    extends Composer<_$AppDatabase, $BillLinesTable> {
  $$BillLinesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get productName => $composableBuilder(
    column: $table.productName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sellingOptionId => $composableBuilder(
    column: $table.sellingOptionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sellingOptionLabel => $composableBuilder(
    column: $table.sellingOptionLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseUnitsPerInputUnit => $composableBuilder(
    column: $table.baseUnitsPerInputUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseQuantity => $composableBuilder(
    column: $table.baseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unitPricePaise => $composableBuilder(
    column: $table.unitPricePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pricedBaseQuantity => $composableBuilder(
    column: $table.pricedBaseQuantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lineTotalPaise => $composableBuilder(
    column: $table.lineTotalPaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sellingOptionKind => $composableBuilder(
    column: $table.sellingOptionKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get productBaseUnit => $composableBuilder(
    column: $table.productBaseUnit,
    builder: (column) => ColumnFilters(column),
  );

  $$BillsTableFilterComposer get billId {
    final $$BillsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.billId,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableFilterComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProductsTableFilterComposer get productId {
    final $$ProductsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableFilterComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillLinesTableOrderingComposer
    extends Composer<_$AppDatabase, $BillLinesTable> {
  $$BillLinesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get productName => $composableBuilder(
    column: $table.productName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sellingOptionId => $composableBuilder(
    column: $table.sellingOptionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sellingOptionLabel => $composableBuilder(
    column: $table.sellingOptionLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseUnitsPerInputUnit => $composableBuilder(
    column: $table.baseUnitsPerInputUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseQuantity => $composableBuilder(
    column: $table.baseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unitPricePaise => $composableBuilder(
    column: $table.unitPricePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pricedBaseQuantity => $composableBuilder(
    column: $table.pricedBaseQuantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lineTotalPaise => $composableBuilder(
    column: $table.lineTotalPaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sellingOptionKind => $composableBuilder(
    column: $table.sellingOptionKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get productBaseUnit => $composableBuilder(
    column: $table.productBaseUnit,
    builder: (column) => ColumnOrderings(column),
  );

  $$BillsTableOrderingComposer get billId {
    final $$BillsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.billId,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableOrderingComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProductsTableOrderingComposer get productId {
    final $$ProductsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableOrderingComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillLinesTableAnnotationComposer
    extends Composer<_$AppDatabase, $BillLinesTable> {
  $$BillLinesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get productName => $composableBuilder(
    column: $table.productName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sellingOptionId => $composableBuilder(
    column: $table.sellingOptionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sellingOptionLabel => $composableBuilder(
    column: $table.sellingOptionLabel,
    builder: (column) => column,
  );

  GeneratedColumn<int> get baseUnitsPerInputUnit => $composableBuilder(
    column: $table.baseUnitsPerInputUnit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get baseQuantity => $composableBuilder(
    column: $table.baseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get unitPricePaise => $composableBuilder(
    column: $table.unitPricePaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pricedBaseQuantity => $composableBuilder(
    column: $table.pricedBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lineTotalPaise => $composableBuilder(
    column: $table.lineTotalPaise,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get sellingOptionKind => $composableBuilder(
    column: $table.sellingOptionKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get productBaseUnit => $composableBuilder(
    column: $table.productBaseUnit,
    builder: (column) => column,
  );

  $$BillsTableAnnotationComposer get billId {
    final $$BillsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.billId,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableAnnotationComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProductsTableAnnotationComposer get productId {
    final $$ProductsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.productId,
      referencedTable: $db.products,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProductsTableAnnotationComposer(
            $db: $db,
            $table: $db.products,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillLinesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BillLinesTable,
          BillLineRow,
          $$BillLinesTableFilterComposer,
          $$BillLinesTableOrderingComposer,
          $$BillLinesTableAnnotationComposer,
          $$BillLinesTableCreateCompanionBuilder,
          $$BillLinesTableUpdateCompanionBuilder,
          (BillLineRow, $$BillLinesTableReferences),
          BillLineRow,
          PrefetchHooks Function({bool billId, bool productId})
        > {
  $$BillLinesTableTableManager(_$AppDatabase db, $BillLinesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BillLinesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BillLinesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BillLinesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> billId = const Value.absent(),
                Value<String> productId = const Value.absent(),
                Value<String> productName = const Value.absent(),
                Value<String> sellingOptionId = const Value.absent(),
                Value<String> sellingOptionLabel = const Value.absent(),
                Value<int> baseUnitsPerInputUnit = const Value.absent(),
                Value<int> baseQuantity = const Value.absent(),
                Value<int> unitPricePaise = const Value.absent(),
                Value<int> pricedBaseQuantity = const Value.absent(),
                Value<int> lineTotalPaise = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> sellingOptionKind = const Value.absent(),
                Value<String> productBaseUnit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillLinesCompanion(
                id: id,
                storeId: storeId,
                billId: billId,
                productId: productId,
                productName: productName,
                sellingOptionId: sellingOptionId,
                sellingOptionLabel: sellingOptionLabel,
                baseUnitsPerInputUnit: baseUnitsPerInputUnit,
                baseQuantity: baseQuantity,
                unitPricePaise: unitPricePaise,
                pricedBaseQuantity: pricedBaseQuantity,
                lineTotalPaise: lineTotalPaise,
                createdAt: createdAt,
                sellingOptionKind: sellingOptionKind,
                productBaseUnit: productBaseUnit,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> storeId = const Value.absent(),
                required String billId,
                required String productId,
                required String productName,
                required String sellingOptionId,
                required String sellingOptionLabel,
                required int baseUnitsPerInputUnit,
                required int baseQuantity,
                required int unitPricePaise,
                required int pricedBaseQuantity,
                required int lineTotalPaise,
                required DateTime createdAt,
                Value<String> sellingOptionKind = const Value.absent(),
                Value<String> productBaseUnit = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillLinesCompanion.insert(
                id: id,
                storeId: storeId,
                billId: billId,
                productId: productId,
                productName: productName,
                sellingOptionId: sellingOptionId,
                sellingOptionLabel: sellingOptionLabel,
                baseUnitsPerInputUnit: baseUnitsPerInputUnit,
                baseQuantity: baseQuantity,
                unitPricePaise: unitPricePaise,
                pricedBaseQuantity: pricedBaseQuantity,
                lineTotalPaise: lineTotalPaise,
                createdAt: createdAt,
                sellingOptionKind: sellingOptionKind,
                productBaseUnit: productBaseUnit,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BillLinesTable, BillLineRow>(table),
                  $$BillLinesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({billId = false, productId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (billId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.billId,
                        referencedTable: $$BillLinesTableReferences
                            ._billIdTable(db),
                        referencedColumn: $$BillLinesTableReferences
                            ._billIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (productId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.productId,
                        referencedTable: $$BillLinesTableReferences
                            ._productIdTable(db),
                        referencedColumn: $$BillLinesTableReferences
                            ._productIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$BillLinesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BillLinesTable,
      BillLineRow,
      $$BillLinesTableFilterComposer,
      $$BillLinesTableOrderingComposer,
      $$BillLinesTableAnnotationComposer,
      $$BillLinesTableCreateCompanionBuilder,
      $$BillLinesTableUpdateCompanionBuilder,
      (BillLineRow, $$BillLinesTableReferences),
      BillLineRow,
      PrefetchHooks Function({bool billId, bool productId})
    >;
typedef $$CustomersTableCreateCompanionBuilder = CustomersCompanion Function({
  required String id,
  Value<String> storeId,
  required String phoneNumber,
  required String displayName,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$CustomersTableUpdateCompanionBuilder = CustomersCompanion Function({
  Value<String> id,
  Value<String> storeId,
  Value<String> phoneNumber,
  Value<String> displayName,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<int> rowid,
});

final class $$CustomersTableReferences
    extends BaseReferences<_$AppDatabase, $CustomersTable, CustomerRow> {
  $$CustomersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$BillSettlementsTable, List<BillSettlementRow>>
  _billSettlementsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.billSettlements,
    aliasName: 'customers__id__bill_settlements__customer_id',
  );

  $$BillSettlementsTableProcessedTableManager get billSettlementsRefs {
    final manager = $$BillSettlementsTableTableManager(
      $_db,
      $_db.billSettlements,
    ).filter((f) => f.customerId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _billSettlementsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CustomersTableFilterComposer
    extends Composer<_$AppDatabase, $CustomersTable> {
  $$CustomersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phoneNumber => $composableBuilder(
    column: $table.phoneNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> billSettlementsRefs(
    Expression<bool> Function($$BillSettlementsTableFilterComposer f) f,
  ) {
    final $$BillSettlementsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billSettlements,
      getReferencedColumn: (t) => t.customerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillSettlementsTableFilterComposer(
            $db: $db,
            $table: $db.billSettlements,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CustomersTableOrderingComposer
    extends Composer<_$AppDatabase, $CustomersTable> {
  $$CustomersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phoneNumber => $composableBuilder(
    column: $table.phoneNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CustomersTableAnnotationComposer
    extends Composer<_$AppDatabase, $CustomersTable> {
  $$CustomersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get phoneNumber => $composableBuilder(
    column: $table.phoneNumber,
    builder: (column) => column,
  );

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> billSettlementsRefs<T extends Object>(
    Expression<T> Function($$BillSettlementsTableAnnotationComposer a) f,
  ) {
    final $$BillSettlementsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.billSettlements,
      getReferencedColumn: (t) => t.customerId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillSettlementsTableAnnotationComposer(
            $db: $db,
            $table: $db.billSettlements,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CustomersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CustomersTable,
          CustomerRow,
          $$CustomersTableFilterComposer,
          $$CustomersTableOrderingComposer,
          $$CustomersTableAnnotationComposer,
          $$CustomersTableCreateCompanionBuilder,
          $$CustomersTableUpdateCompanionBuilder,
          (CustomerRow, $$CustomersTableReferences),
          CustomerRow,
          PrefetchHooks Function({bool billSettlementsRefs})
        > {
  $$CustomersTableTableManager(_$AppDatabase db, $CustomersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CustomersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CustomersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CustomersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> phoneNumber = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CustomersCompanion(
                id: id,
                storeId: storeId,
                phoneNumber: phoneNumber,
                displayName: displayName,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> storeId = const Value.absent(),
                required String phoneNumber,
                required String displayName,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => CustomersCompanion.insert(
                id: id,
                storeId: storeId,
                phoneNumber: phoneNumber,
                displayName: displayName,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CustomersTable, CustomerRow>(table),
                  $$CustomersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({billSettlementsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (billSettlementsRefs) db.billSettlements,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (billSettlementsRefs)
                    await $_getPrefetchedData<
                      CustomerRow,
                      $CustomersTable,
                      BillSettlementRow
                    >(
                      currentTable: table,
                      referencedTable: $$CustomersTableReferences
                          ._billSettlementsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$CustomersTableReferences(
                            db,
                            table,
                            p0,
                          ).billSettlementsRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.customerId == item.id),
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CustomersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CustomersTable,
      CustomerRow,
      $$CustomersTableFilterComposer,
      $$CustomersTableOrderingComposer,
      $$CustomersTableAnnotationComposer,
      $$CustomersTableCreateCompanionBuilder,
      $$CustomersTableUpdateCompanionBuilder,
      (CustomerRow, $$CustomersTableReferences),
      CustomerRow,
      PrefetchHooks Function({bool billSettlementsRefs})
    >;
typedef $$BillSettlementsTableCreateCompanionBuilder =
    BillSettlementsCompanion Function({
      required String id,
      Value<String> storeId,
      required String billId,
      required String method,
      required String status,
      required int amountDuePaise,
      required int amountTenderedPaise,
      required int changeDuePaise,
      required String recordedByUserId,
      required DateTime createdAt,
      Value<String?> customerId,
      Value<String?> upiConfirmation,
      Value<String?> upiReference,
      Value<DateTime?> creditDueDate,
      Value<String?> note,
      Value<int> rowid,
    });
typedef $$BillSettlementsTableUpdateCompanionBuilder =
    BillSettlementsCompanion Function({
      Value<String> id,
      Value<String> storeId,
      Value<String> billId,
      Value<String> method,
      Value<String> status,
      Value<int> amountDuePaise,
      Value<int> amountTenderedPaise,
      Value<int> changeDuePaise,
      Value<String> recordedByUserId,
      Value<DateTime> createdAt,
      Value<String?> customerId,
      Value<String?> upiConfirmation,
      Value<String?> upiReference,
      Value<DateTime?> creditDueDate,
      Value<String?> note,
      Value<int> rowid,
    });

final class $$BillSettlementsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $BillSettlementsTable,
          BillSettlementRow
        > {
  $$BillSettlementsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $BillsTable _billIdTable(_$AppDatabase db) =>
      db.bills.createAlias('bill_settlements__bill_id__bills__id');

  $$BillsTableProcessedTableManager get billId {
    final $_column = $_itemColumn<String>('bill_id')!;

    final manager = $$BillsTableTableManager(
      $_db,
      $_db.bills,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_billIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CustomersTable _customerIdTable(_$AppDatabase db) =>
      db.customers.createAlias('bill_settlements__customer_id__customers__id');

  $$CustomersTableProcessedTableManager? get customerId {
    final $_column = $_itemColumn<String>('customer_id');
    if ($_column == null) return null;
    final manager = $$CustomersTableTableManager(
      $_db,
      $_db.customers,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_customerIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$BillSettlementsTableFilterComposer
    extends Composer<_$AppDatabase, $BillSettlementsTable> {
  $$BillSettlementsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get method => $composableBuilder(
    column: $table.method,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountDuePaise => $composableBuilder(
    column: $table.amountDuePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountTenderedPaise => $composableBuilder(
    column: $table.amountTenderedPaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get changeDuePaise => $composableBuilder(
    column: $table.changeDuePaise,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordedByUserId => $composableBuilder(
    column: $table.recordedByUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get upiConfirmation => $composableBuilder(
    column: $table.upiConfirmation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get upiReference => $composableBuilder(
    column: $table.upiReference,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get creditDueDate => $composableBuilder(
    column: $table.creditDueDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  $$BillsTableFilterComposer get billId {
    final $$BillsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.billId,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableFilterComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomersTableFilterComposer get customerId {
    final $$CustomersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customerId,
      referencedTable: $db.customers,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomersTableFilterComposer(
            $db: $db,
            $table: $db.customers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillSettlementsTableOrderingComposer
    extends Composer<_$AppDatabase, $BillSettlementsTable> {
  $$BillSettlementsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get method => $composableBuilder(
    column: $table.method,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountDuePaise => $composableBuilder(
    column: $table.amountDuePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountTenderedPaise => $composableBuilder(
    column: $table.amountTenderedPaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get changeDuePaise => $composableBuilder(
    column: $table.changeDuePaise,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordedByUserId => $composableBuilder(
    column: $table.recordedByUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get upiConfirmation => $composableBuilder(
    column: $table.upiConfirmation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get upiReference => $composableBuilder(
    column: $table.upiReference,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get creditDueDate => $composableBuilder(
    column: $table.creditDueDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  $$BillsTableOrderingComposer get billId {
    final $$BillsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.billId,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableOrderingComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomersTableOrderingComposer get customerId {
    final $$CustomersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customerId,
      referencedTable: $db.customers,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomersTableOrderingComposer(
            $db: $db,
            $table: $db.customers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillSettlementsTableAnnotationComposer
    extends Composer<_$AppDatabase, $BillSettlementsTable> {
  $$BillSettlementsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get method =>
      $composableBuilder(column: $table.method, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get amountDuePaise => $composableBuilder(
    column: $table.amountDuePaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountTenderedPaise => $composableBuilder(
    column: $table.amountTenderedPaise,
    builder: (column) => column,
  );

  GeneratedColumn<int> get changeDuePaise => $composableBuilder(
    column: $table.changeDuePaise,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordedByUserId => $composableBuilder(
    column: $table.recordedByUserId,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get upiConfirmation => $composableBuilder(
    column: $table.upiConfirmation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get upiReference => $composableBuilder(
    column: $table.upiReference,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get creditDueDate => $composableBuilder(
    column: $table.creditDueDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  $$BillsTableAnnotationComposer get billId {
    final $$BillsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.billId,
      referencedTable: $db.bills,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BillsTableAnnotationComposer(
            $db: $db,
            $table: $db.bills,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomersTableAnnotationComposer get customerId {
    final $$CustomersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customerId,
      referencedTable: $db.customers,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomersTableAnnotationComposer(
            $db: $db,
            $table: $db.customers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BillSettlementsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BillSettlementsTable,
          BillSettlementRow,
          $$BillSettlementsTableFilterComposer,
          $$BillSettlementsTableOrderingComposer,
          $$BillSettlementsTableAnnotationComposer,
          $$BillSettlementsTableCreateCompanionBuilder,
          $$BillSettlementsTableUpdateCompanionBuilder,
          (BillSettlementRow, $$BillSettlementsTableReferences),
          BillSettlementRow,
          PrefetchHooks Function({bool billId, bool customerId})
        > {
  $$BillSettlementsTableTableManager(
    _$AppDatabase db,
    $BillSettlementsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BillSettlementsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BillSettlementsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BillSettlementsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> billId = const Value.absent(),
                Value<String> method = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> amountDuePaise = const Value.absent(),
                Value<int> amountTenderedPaise = const Value.absent(),
                Value<int> changeDuePaise = const Value.absent(),
                Value<String> recordedByUserId = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> customerId = const Value.absent(),
                Value<String?> upiConfirmation = const Value.absent(),
                Value<String?> upiReference = const Value.absent(),
                Value<DateTime?> creditDueDate = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillSettlementsCompanion(
                id: id,
                storeId: storeId,
                billId: billId,
                method: method,
                status: status,
                amountDuePaise: amountDuePaise,
                amountTenderedPaise: amountTenderedPaise,
                changeDuePaise: changeDuePaise,
                recordedByUserId: recordedByUserId,
                createdAt: createdAt,
                customerId: customerId,
                upiConfirmation: upiConfirmation,
                upiReference: upiReference,
                creditDueDate: creditDueDate,
                note: note,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> storeId = const Value.absent(),
                required String billId,
                required String method,
                required String status,
                required int amountDuePaise,
                required int amountTenderedPaise,
                required int changeDuePaise,
                required String recordedByUserId,
                required DateTime createdAt,
                Value<String?> customerId = const Value.absent(),
                Value<String?> upiConfirmation = const Value.absent(),
                Value<String?> upiReference = const Value.absent(),
                Value<DateTime?> creditDueDate = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillSettlementsCompanion.insert(
                id: id,
                storeId: storeId,
                billId: billId,
                method: method,
                status: status,
                amountDuePaise: amountDuePaise,
                amountTenderedPaise: amountTenderedPaise,
                changeDuePaise: changeDuePaise,
                recordedByUserId: recordedByUserId,
                createdAt: createdAt,
                customerId: customerId,
                upiConfirmation: upiConfirmation,
                upiReference: upiReference,
                creditDueDate: creditDueDate,
                note: note,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BillSettlementsTable, BillSettlementRow>(table),
                  $$BillSettlementsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({billId = false, customerId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (billId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.billId,
                        referencedTable: $$BillSettlementsTableReferences
                            ._billIdTable(db),
                        referencedColumn: $$BillSettlementsTableReferences
                            ._billIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (customerId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.customerId,
                        referencedTable: $$BillSettlementsTableReferences
                            ._customerIdTable(db),
                        referencedColumn: $$BillSettlementsTableReferences
                            ._customerIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$BillSettlementsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BillSettlementsTable,
      BillSettlementRow,
      $$BillSettlementsTableFilterComposer,
      $$BillSettlementsTableOrderingComposer,
      $$BillSettlementsTableAnnotationComposer,
      $$BillSettlementsTableCreateCompanionBuilder,
      $$BillSettlementsTableUpdateCompanionBuilder,
      (BillSettlementRow, $$BillSettlementsTableReferences),
      BillSettlementRow,
      PrefetchHooks Function({bool billId, bool customerId})
    >;
typedef $$StorePaymentProfilesTableCreateCompanionBuilder =
    StorePaymentProfilesCompanion Function({
      required String storeId,
      Value<int> version,
      Value<String?> upiVpa,
      Value<String?> upiPayeeName,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$StorePaymentProfilesTableUpdateCompanionBuilder =
    StorePaymentProfilesCompanion Function({
      Value<String> storeId,
      Value<int> version,
      Value<String?> upiVpa,
      Value<String?> upiPayeeName,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$StorePaymentProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $StorePaymentProfilesTable> {
  $$StorePaymentProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get upiVpa => $composableBuilder(
    column: $table.upiVpa,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get upiPayeeName => $composableBuilder(
    column: $table.upiPayeeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StorePaymentProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $StorePaymentProfilesTable> {
  $$StorePaymentProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get upiVpa => $composableBuilder(
    column: $table.upiVpa,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get upiPayeeName => $composableBuilder(
    column: $table.upiPayeeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StorePaymentProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $StorePaymentProfilesTable> {
  $$StorePaymentProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get upiVpa =>
      $composableBuilder(column: $table.upiVpa, builder: (column) => column);

  GeneratedColumn<String> get upiPayeeName => $composableBuilder(
    column: $table.upiPayeeName,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$StorePaymentProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StorePaymentProfilesTable,
          StorePaymentProfileRow,
          $$StorePaymentProfilesTableFilterComposer,
          $$StorePaymentProfilesTableOrderingComposer,
          $$StorePaymentProfilesTableAnnotationComposer,
          $$StorePaymentProfilesTableCreateCompanionBuilder,
          $$StorePaymentProfilesTableUpdateCompanionBuilder,
          (
            StorePaymentProfileRow,
            BaseReferences<
              _$AppDatabase,
              $StorePaymentProfilesTable,
              StorePaymentProfileRow
            >,
          ),
          StorePaymentProfileRow,
          PrefetchHooks Function()
        > {
  $$StorePaymentProfilesTableTableManager(
    _$AppDatabase db,
    $StorePaymentProfilesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StorePaymentProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StorePaymentProfilesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$StorePaymentProfilesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> storeId = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<String?> upiVpa = const Value.absent(),
                Value<String?> upiPayeeName = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StorePaymentProfilesCompanion(
                storeId: storeId,
                version: version,
                upiVpa: upiVpa,
                upiPayeeName: upiPayeeName,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String storeId,
                Value<int> version = const Value.absent(),
                Value<String?> upiVpa = const Value.absent(),
                Value<String?> upiPayeeName = const Value.absent(),
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => StorePaymentProfilesCompanion.insert(
                storeId: storeId,
                version: version,
                upiVpa: upiVpa,
                upiPayeeName: upiPayeeName,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $StorePaymentProfilesTable,
                    StorePaymentProfileRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $StorePaymentProfilesTable,
                    StorePaymentProfileRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StorePaymentProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StorePaymentProfilesTable,
      StorePaymentProfileRow,
      $$StorePaymentProfilesTableFilterComposer,
      $$StorePaymentProfilesTableOrderingComposer,
      $$StorePaymentProfilesTableAnnotationComposer,
      $$StorePaymentProfilesTableCreateCompanionBuilder,
      $$StorePaymentProfilesTableUpdateCompanionBuilder,
      (
        StorePaymentProfileRow,
        BaseReferences<
          _$AppDatabase,
          $StorePaymentProfilesTable,
          StorePaymentProfileRow
        >,
      ),
      StorePaymentProfileRow,
      PrefetchHooks Function()
    >;
typedef $$SyncMetadataTableCreateCompanionBuilder =
    SyncMetadataCompanion Function({
      Value<int> id,
      required String storeId,
      Value<int?> catalogRevision,
      Value<int?> stockRevision,
      Value<int?> embeddingRevision,
      Value<String?> embeddingModelId,
      Value<int?> embeddingDimension,
      Value<DateTime?> catalogSyncedAt,
      Value<DateTime?> stockSyncedAt,
      Value<DateTime?> embeddingsSyncedAt,
    });
typedef $$SyncMetadataTableUpdateCompanionBuilder =
    SyncMetadataCompanion Function({
      Value<int> id,
      Value<String> storeId,
      Value<int?> catalogRevision,
      Value<int?> stockRevision,
      Value<int?> embeddingRevision,
      Value<String?> embeddingModelId,
      Value<int?> embeddingDimension,
      Value<DateTime?> catalogSyncedAt,
      Value<DateTime?> stockSyncedAt,
      Value<DateTime?> embeddingsSyncedAt,
    });

class $$SyncMetadataTableFilterComposer
    extends Composer<_$AppDatabase, $SyncMetadataTable> {
  $$SyncMetadataTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get catalogRevision => $composableBuilder(
    column: $table.catalogRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stockRevision => $composableBuilder(
    column: $table.stockRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get embeddingRevision => $composableBuilder(
    column: $table.embeddingRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get embeddingModelId => $composableBuilder(
    column: $table.embeddingModelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get embeddingDimension => $composableBuilder(
    column: $table.embeddingDimension,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get catalogSyncedAt => $composableBuilder(
    column: $table.catalogSyncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get stockSyncedAt => $composableBuilder(
    column: $table.stockSyncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get embeddingsSyncedAt => $composableBuilder(
    column: $table.embeddingsSyncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncMetadataTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncMetadataTable> {
  $$SyncMetadataTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get catalogRevision => $composableBuilder(
    column: $table.catalogRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stockRevision => $composableBuilder(
    column: $table.stockRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get embeddingRevision => $composableBuilder(
    column: $table.embeddingRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get embeddingModelId => $composableBuilder(
    column: $table.embeddingModelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get embeddingDimension => $composableBuilder(
    column: $table.embeddingDimension,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get catalogSyncedAt => $composableBuilder(
    column: $table.catalogSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get stockSyncedAt => $composableBuilder(
    column: $table.stockSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get embeddingsSyncedAt => $composableBuilder(
    column: $table.embeddingsSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncMetadataTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncMetadataTable> {
  $$SyncMetadataTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<int> get catalogRevision => $composableBuilder(
    column: $table.catalogRevision,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stockRevision => $composableBuilder(
    column: $table.stockRevision,
    builder: (column) => column,
  );

  GeneratedColumn<int> get embeddingRevision => $composableBuilder(
    column: $table.embeddingRevision,
    builder: (column) => column,
  );

  GeneratedColumn<String> get embeddingModelId => $composableBuilder(
    column: $table.embeddingModelId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get embeddingDimension => $composableBuilder(
    column: $table.embeddingDimension,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get catalogSyncedAt => $composableBuilder(
    column: $table.catalogSyncedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get stockSyncedAt => $composableBuilder(
    column: $table.stockSyncedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get embeddingsSyncedAt => $composableBuilder(
    column: $table.embeddingsSyncedAt,
    builder: (column) => column,
  );
}

class $$SyncMetadataTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncMetadataTable,
          SyncMetadataRow,
          $$SyncMetadataTableFilterComposer,
          $$SyncMetadataTableOrderingComposer,
          $$SyncMetadataTableAnnotationComposer,
          $$SyncMetadataTableCreateCompanionBuilder,
          $$SyncMetadataTableUpdateCompanionBuilder,
          (
            SyncMetadataRow,
            BaseReferences<_$AppDatabase, $SyncMetadataTable, SyncMetadataRow>,
          ),
          SyncMetadataRow,
          PrefetchHooks Function()
        > {
  $$SyncMetadataTableTableManager(_$AppDatabase db, $SyncMetadataTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncMetadataTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncMetadataTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncMetadataTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<int?> catalogRevision = const Value.absent(),
                Value<int?> stockRevision = const Value.absent(),
                Value<int?> embeddingRevision = const Value.absent(),
                Value<String?> embeddingModelId = const Value.absent(),
                Value<int?> embeddingDimension = const Value.absent(),
                Value<DateTime?> catalogSyncedAt = const Value.absent(),
                Value<DateTime?> stockSyncedAt = const Value.absent(),
                Value<DateTime?> embeddingsSyncedAt = const Value.absent(),
              }) => SyncMetadataCompanion(
                id: id,
                storeId: storeId,
                catalogRevision: catalogRevision,
                stockRevision: stockRevision,
                embeddingRevision: embeddingRevision,
                embeddingModelId: embeddingModelId,
                embeddingDimension: embeddingDimension,
                catalogSyncedAt: catalogSyncedAt,
                stockSyncedAt: stockSyncedAt,
                embeddingsSyncedAt: embeddingsSyncedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String storeId,
                Value<int?> catalogRevision = const Value.absent(),
                Value<int?> stockRevision = const Value.absent(),
                Value<int?> embeddingRevision = const Value.absent(),
                Value<String?> embeddingModelId = const Value.absent(),
                Value<int?> embeddingDimension = const Value.absent(),
                Value<DateTime?> catalogSyncedAt = const Value.absent(),
                Value<DateTime?> stockSyncedAt = const Value.absent(),
                Value<DateTime?> embeddingsSyncedAt = const Value.absent(),
              }) => SyncMetadataCompanion.insert(
                id: id,
                storeId: storeId,
                catalogRevision: catalogRevision,
                stockRevision: stockRevision,
                embeddingRevision: embeddingRevision,
                embeddingModelId: embeddingModelId,
                embeddingDimension: embeddingDimension,
                catalogSyncedAt: catalogSyncedAt,
                stockSyncedAt: stockSyncedAt,
                embeddingsSyncedAt: embeddingsSyncedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncMetadataTable, SyncMetadataRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SyncMetadataTable,
                    SyncMetadataRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncMetadataTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncMetadataTable,
      SyncMetadataRow,
      $$SyncMetadataTableFilterComposer,
      $$SyncMetadataTableOrderingComposer,
      $$SyncMetadataTableAnnotationComposer,
      $$SyncMetadataTableCreateCompanionBuilder,
      $$SyncMetadataTableUpdateCompanionBuilder,
      (
        SyncMetadataRow,
        BaseReferences<_$AppDatabase, $SyncMetadataTable, SyncMetadataRow>,
      ),
      SyncMetadataRow,
      PrefetchHooks Function()
    >;
typedef $$ProductEmbeddingsTableCreateCompanionBuilder =
    ProductEmbeddingsCompanion Function({
      required String imageId,
      required String productId,
      required String modelId,
      required int dimension,
      required Uint8List vector,
      Value<int> rowid,
    });
typedef $$ProductEmbeddingsTableUpdateCompanionBuilder =
    ProductEmbeddingsCompanion Function({
      Value<String> imageId,
      Value<String> productId,
      Value<String> modelId,
      Value<int> dimension,
      Value<Uint8List> vector,
      Value<int> rowid,
    });

class $$ProductEmbeddingsTableFilterComposer
    extends Composer<_$AppDatabase, $ProductEmbeddingsTable> {
  $$ProductEmbeddingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get imageId => $composableBuilder(
    column: $table.imageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get productId => $composableBuilder(
    column: $table.productId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dimension => $composableBuilder(
    column: $table.dimension,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get vector => $composableBuilder(
    column: $table.vector,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ProductEmbeddingsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProductEmbeddingsTable> {
  $$ProductEmbeddingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get imageId => $composableBuilder(
    column: $table.imageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get productId => $composableBuilder(
    column: $table.productId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dimension => $composableBuilder(
    column: $table.dimension,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get vector => $composableBuilder(
    column: $table.vector,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProductEmbeddingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProductEmbeddingsTable> {
  $$ProductEmbeddingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get imageId =>
      $composableBuilder(column: $table.imageId, builder: (column) => column);

  GeneratedColumn<String> get productId =>
      $composableBuilder(column: $table.productId, builder: (column) => column);

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<int> get dimension =>
      $composableBuilder(column: $table.dimension, builder: (column) => column);

  GeneratedColumn<Uint8List> get vector =>
      $composableBuilder(column: $table.vector, builder: (column) => column);
}

class $$ProductEmbeddingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProductEmbeddingsTable,
          ProductEmbeddingRow,
          $$ProductEmbeddingsTableFilterComposer,
          $$ProductEmbeddingsTableOrderingComposer,
          $$ProductEmbeddingsTableAnnotationComposer,
          $$ProductEmbeddingsTableCreateCompanionBuilder,
          $$ProductEmbeddingsTableUpdateCompanionBuilder,
          (
            ProductEmbeddingRow,
            BaseReferences<
              _$AppDatabase,
              $ProductEmbeddingsTable,
              ProductEmbeddingRow
            >,
          ),
          ProductEmbeddingRow,
          PrefetchHooks Function()
        > {
  $$ProductEmbeddingsTableTableManager(
    _$AppDatabase db,
    $ProductEmbeddingsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProductEmbeddingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProductEmbeddingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProductEmbeddingsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> imageId = const Value.absent(),
                Value<String> productId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<int> dimension = const Value.absent(),
                Value<Uint8List> vector = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProductEmbeddingsCompanion(
                imageId: imageId,
                productId: productId,
                modelId: modelId,
                dimension: dimension,
                vector: vector,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String imageId,
                required String productId,
                required String modelId,
                required int dimension,
                required Uint8List vector,
                Value<int> rowid = const Value.absent(),
              }) => ProductEmbeddingsCompanion.insert(
                imageId: imageId,
                productId: productId,
                modelId: modelId,
                dimension: dimension,
                vector: vector,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProductEmbeddingsTable, ProductEmbeddingRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ProductEmbeddingsTable,
                    ProductEmbeddingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProductEmbeddingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProductEmbeddingsTable,
      ProductEmbeddingRow,
      $$ProductEmbeddingsTableFilterComposer,
      $$ProductEmbeddingsTableOrderingComposer,
      $$ProductEmbeddingsTableAnnotationComposer,
      $$ProductEmbeddingsTableCreateCompanionBuilder,
      $$ProductEmbeddingsTableUpdateCompanionBuilder,
      (
        ProductEmbeddingRow,
        BaseReferences<
          _$AppDatabase,
          $ProductEmbeddingsTable,
          ProductEmbeddingRow
        >,
      ),
      ProductEmbeddingRow,
      PrefetchHooks Function()
    >;
typedef $$DeviceIdentitiesTableCreateCompanionBuilder =
    DeviceIdentitiesCompanion Function({
      Value<int> id,
      required String deviceId,
      Value<int> nextSequence,
      required DateTime createdAt,
    });
typedef $$DeviceIdentitiesTableUpdateCompanionBuilder =
    DeviceIdentitiesCompanion Function({
      Value<int> id,
      Value<String> deviceId,
      Value<int> nextSequence,
      Value<DateTime> createdAt,
    });

class $$DeviceIdentitiesTableFilterComposer
    extends Composer<_$AppDatabase, $DeviceIdentitiesTable> {
  $$DeviceIdentitiesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get nextSequence => $composableBuilder(
    column: $table.nextSequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DeviceIdentitiesTableOrderingComposer
    extends Composer<_$AppDatabase, $DeviceIdentitiesTable> {
  $$DeviceIdentitiesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get nextSequence => $composableBuilder(
    column: $table.nextSequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DeviceIdentitiesTableAnnotationComposer
    extends Composer<_$AppDatabase, $DeviceIdentitiesTable> {
  $$DeviceIdentitiesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<int> get nextSequence => $composableBuilder(
    column: $table.nextSequence,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$DeviceIdentitiesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DeviceIdentitiesTable,
          DeviceIdentityRow,
          $$DeviceIdentitiesTableFilterComposer,
          $$DeviceIdentitiesTableOrderingComposer,
          $$DeviceIdentitiesTableAnnotationComposer,
          $$DeviceIdentitiesTableCreateCompanionBuilder,
          $$DeviceIdentitiesTableUpdateCompanionBuilder,
          (
            DeviceIdentityRow,
            BaseReferences<
              _$AppDatabase,
              $DeviceIdentitiesTable,
              DeviceIdentityRow
            >,
          ),
          DeviceIdentityRow,
          PrefetchHooks Function()
        > {
  $$DeviceIdentitiesTableTableManager(
    _$AppDatabase db,
    $DeviceIdentitiesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DeviceIdentitiesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DeviceIdentitiesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DeviceIdentitiesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> deviceId = const Value.absent(),
                Value<int> nextSequence = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => DeviceIdentitiesCompanion(
                id: id,
                deviceId: deviceId,
                nextSequence: nextSequence,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String deviceId,
                Value<int> nextSequence = const Value.absent(),
                required DateTime createdAt,
              }) => DeviceIdentitiesCompanion.insert(
                id: id,
                deviceId: deviceId,
                nextSequence: nextSequence,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DeviceIdentitiesTable, DeviceIdentityRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $DeviceIdentitiesTable,
                    DeviceIdentityRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DeviceIdentitiesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DeviceIdentitiesTable,
      DeviceIdentityRow,
      $$DeviceIdentitiesTableFilterComposer,
      $$DeviceIdentitiesTableOrderingComposer,
      $$DeviceIdentitiesTableAnnotationComposer,
      $$DeviceIdentitiesTableCreateCompanionBuilder,
      $$DeviceIdentitiesTableUpdateCompanionBuilder,
      (
        DeviceIdentityRow,
        BaseReferences<
          _$AppDatabase,
          $DeviceIdentitiesTable,
          DeviceIdentityRow
        >,
      ),
      DeviceIdentityRow,
      PrefetchHooks Function()
    >;
typedef $$OfflineSessionsTableCreateCompanionBuilder =
    OfflineSessionsCompanion Function({
      Value<int> id,
      required String firebaseUid,
      required String userId,
      required String storeId,
      required String userJson,
      required String membershipJson,
      required String permissionCodesJson,
      required DateTime validatedAt,
      required DateTime offlineValidUntil,
    });
typedef $$OfflineSessionsTableUpdateCompanionBuilder =
    OfflineSessionsCompanion Function({
      Value<int> id,
      Value<String> firebaseUid,
      Value<String> userId,
      Value<String> storeId,
      Value<String> userJson,
      Value<String> membershipJson,
      Value<String> permissionCodesJson,
      Value<DateTime> validatedAt,
      Value<DateTime> offlineValidUntil,
    });

class $$OfflineSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $OfflineSessionsTable> {
  $$OfflineSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get firebaseUid => $composableBuilder(
    column: $table.firebaseUid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userJson => $composableBuilder(
    column: $table.userJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get membershipJson => $composableBuilder(
    column: $table.membershipJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get permissionCodesJson => $composableBuilder(
    column: $table.permissionCodesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get validatedAt => $composableBuilder(
    column: $table.validatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get offlineValidUntil => $composableBuilder(
    column: $table.offlineValidUntil,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OfflineSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $OfflineSessionsTable> {
  $$OfflineSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get firebaseUid => $composableBuilder(
    column: $table.firebaseUid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userJson => $composableBuilder(
    column: $table.userJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get membershipJson => $composableBuilder(
    column: $table.membershipJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get permissionCodesJson => $composableBuilder(
    column: $table.permissionCodesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get validatedAt => $composableBuilder(
    column: $table.validatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get offlineValidUntil => $composableBuilder(
    column: $table.offlineValidUntil,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OfflineSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $OfflineSessionsTable> {
  $$OfflineSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get firebaseUid => $composableBuilder(
    column: $table.firebaseUid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get userJson =>
      $composableBuilder(column: $table.userJson, builder: (column) => column);

  GeneratedColumn<String> get membershipJson => $composableBuilder(
    column: $table.membershipJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get permissionCodesJson => $composableBuilder(
    column: $table.permissionCodesJson,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get validatedAt => $composableBuilder(
    column: $table.validatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get offlineValidUntil => $composableBuilder(
    column: $table.offlineValidUntil,
    builder: (column) => column,
  );
}

class $$OfflineSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OfflineSessionsTable,
          OfflineSessionRow,
          $$OfflineSessionsTableFilterComposer,
          $$OfflineSessionsTableOrderingComposer,
          $$OfflineSessionsTableAnnotationComposer,
          $$OfflineSessionsTableCreateCompanionBuilder,
          $$OfflineSessionsTableUpdateCompanionBuilder,
          (
            OfflineSessionRow,
            BaseReferences<
              _$AppDatabase,
              $OfflineSessionsTable,
              OfflineSessionRow
            >,
          ),
          OfflineSessionRow,
          PrefetchHooks Function()
        > {
  $$OfflineSessionsTableTableManager(
    _$AppDatabase db,
    $OfflineSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OfflineSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OfflineSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OfflineSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> firebaseUid = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> userJson = const Value.absent(),
                Value<String> membershipJson = const Value.absent(),
                Value<String> permissionCodesJson = const Value.absent(),
                Value<DateTime> validatedAt = const Value.absent(),
                Value<DateTime> offlineValidUntil = const Value.absent(),
              }) => OfflineSessionsCompanion(
                id: id,
                firebaseUid: firebaseUid,
                userId: userId,
                storeId: storeId,
                userJson: userJson,
                membershipJson: membershipJson,
                permissionCodesJson: permissionCodesJson,
                validatedAt: validatedAt,
                offlineValidUntil: offlineValidUntil,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String firebaseUid,
                required String userId,
                required String storeId,
                required String userJson,
                required String membershipJson,
                required String permissionCodesJson,
                required DateTime validatedAt,
                required DateTime offlineValidUntil,
              }) => OfflineSessionsCompanion.insert(
                id: id,
                firebaseUid: firebaseUid,
                userId: userId,
                storeId: storeId,
                userJson: userJson,
                membershipJson: membershipJson,
                permissionCodesJson: permissionCodesJson,
                validatedAt: validatedAt,
                offlineValidUntil: offlineValidUntil,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OfflineSessionsTable, OfflineSessionRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $OfflineSessionsTable,
                    OfflineSessionRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OfflineSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OfflineSessionsTable,
      OfflineSessionRow,
      $$OfflineSessionsTableFilterComposer,
      $$OfflineSessionsTableOrderingComposer,
      $$OfflineSessionsTableAnnotationComposer,
      $$OfflineSessionsTableCreateCompanionBuilder,
      $$OfflineSessionsTableUpdateCompanionBuilder,
      (
        OfflineSessionRow,
        BaseReferences<_$AppDatabase, $OfflineSessionsTable, OfflineSessionRow>,
      ),
      OfflineSessionRow,
      PrefetchHooks Function()
    >;
typedef $$DraftOutboxOperationsTableCreateCompanionBuilder =
    DraftOutboxOperationsCompanion Function({
      required String operationId,
      required String storeId,
      required String billId,
      required String deviceId,
      required int deviceSequence,
      required String operationType,
      Value<int?> baseVersion,
      required String payloadJson,
      required String requestHash,
      Value<String> retryState,
      Value<int> attemptCount,
      Value<DateTime?> lastAttemptAt,
      Value<String?> lastErrorCode,
      Value<String?> lastErrorMessage,
      required DateTime occurredAt,
      Value<int> rowid,
    });
typedef $$DraftOutboxOperationsTableUpdateCompanionBuilder =
    DraftOutboxOperationsCompanion Function({
      Value<String> operationId,
      Value<String> storeId,
      Value<String> billId,
      Value<String> deviceId,
      Value<int> deviceSequence,
      Value<String> operationType,
      Value<int?> baseVersion,
      Value<String> payloadJson,
      Value<String> requestHash,
      Value<String> retryState,
      Value<int> attemptCount,
      Value<DateTime?> lastAttemptAt,
      Value<String?> lastErrorCode,
      Value<String?> lastErrorMessage,
      Value<DateTime> occurredAt,
      Value<int> rowid,
    });

class $$DraftOutboxOperationsTableFilterComposer
    extends Composer<_$AppDatabase, $DraftOutboxOperationsTable> {
  $$DraftOutboxOperationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get billId => $composableBuilder(
    column: $table.billId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deviceSequence => $composableBuilder(
    column: $table.deviceSequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operationType => $composableBuilder(
    column: $table.operationType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get requestHash => $composableBuilder(
    column: $table.requestHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get retryState => $composableBuilder(
    column: $table.retryState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastErrorMessage => $composableBuilder(
    column: $table.lastErrorMessage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DraftOutboxOperationsTableOrderingComposer
    extends Composer<_$AppDatabase, $DraftOutboxOperationsTable> {
  $$DraftOutboxOperationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get billId => $composableBuilder(
    column: $table.billId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deviceSequence => $composableBuilder(
    column: $table.deviceSequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operationType => $composableBuilder(
    column: $table.operationType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get requestHash => $composableBuilder(
    column: $table.requestHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get retryState => $composableBuilder(
    column: $table.retryState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastErrorMessage => $composableBuilder(
    column: $table.lastErrorMessage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DraftOutboxOperationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DraftOutboxOperationsTable> {
  $$DraftOutboxOperationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get billId =>
      $composableBuilder(column: $table.billId, builder: (column) => column);

  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<int> get deviceSequence => $composableBuilder(
    column: $table.deviceSequence,
    builder: (column) => column,
  );

  GeneratedColumn<String> get operationType => $composableBuilder(
    column: $table.operationType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get requestHash => $composableBuilder(
    column: $table.requestHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get retryState => $composableBuilder(
    column: $table.retryState,
    builder: (column) => column,
  );

  GeneratedColumn<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastErrorMessage => $composableBuilder(
    column: $table.lastErrorMessage,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );
}

class $$DraftOutboxOperationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DraftOutboxOperationsTable,
          DraftOutboxOperationRow,
          $$DraftOutboxOperationsTableFilterComposer,
          $$DraftOutboxOperationsTableOrderingComposer,
          $$DraftOutboxOperationsTableAnnotationComposer,
          $$DraftOutboxOperationsTableCreateCompanionBuilder,
          $$DraftOutboxOperationsTableUpdateCompanionBuilder,
          (
            DraftOutboxOperationRow,
            BaseReferences<
              _$AppDatabase,
              $DraftOutboxOperationsTable,
              DraftOutboxOperationRow
            >,
          ),
          DraftOutboxOperationRow,
          PrefetchHooks Function()
        > {
  $$DraftOutboxOperationsTableTableManager(
    _$AppDatabase db,
    $DraftOutboxOperationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DraftOutboxOperationsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$DraftOutboxOperationsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$DraftOutboxOperationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> operationId = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> billId = const Value.absent(),
                Value<String> deviceId = const Value.absent(),
                Value<int> deviceSequence = const Value.absent(),
                Value<String> operationType = const Value.absent(),
                Value<int?> baseVersion = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> requestHash = const Value.absent(),
                Value<String> retryState = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<DateTime?> lastAttemptAt = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<String?> lastErrorMessage = const Value.absent(),
                Value<DateTime> occurredAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DraftOutboxOperationsCompanion(
                operationId: operationId,
                storeId: storeId,
                billId: billId,
                deviceId: deviceId,
                deviceSequence: deviceSequence,
                operationType: operationType,
                baseVersion: baseVersion,
                payloadJson: payloadJson,
                requestHash: requestHash,
                retryState: retryState,
                attemptCount: attemptCount,
                lastAttemptAt: lastAttemptAt,
                lastErrorCode: lastErrorCode,
                lastErrorMessage: lastErrorMessage,
                occurredAt: occurredAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String operationId,
                required String storeId,
                required String billId,
                required String deviceId,
                required int deviceSequence,
                required String operationType,
                Value<int?> baseVersion = const Value.absent(),
                required String payloadJson,
                required String requestHash,
                Value<String> retryState = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<DateTime?> lastAttemptAt = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<String?> lastErrorMessage = const Value.absent(),
                required DateTime occurredAt,
                Value<int> rowid = const Value.absent(),
              }) => DraftOutboxOperationsCompanion.insert(
                operationId: operationId,
                storeId: storeId,
                billId: billId,
                deviceId: deviceId,
                deviceSequence: deviceSequence,
                operationType: operationType,
                baseVersion: baseVersion,
                payloadJson: payloadJson,
                requestHash: requestHash,
                retryState: retryState,
                attemptCount: attemptCount,
                lastAttemptAt: lastAttemptAt,
                lastErrorCode: lastErrorCode,
                lastErrorMessage: lastErrorMessage,
                occurredAt: occurredAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $DraftOutboxOperationsTable,
                    DraftOutboxOperationRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $DraftOutboxOperationsTable,
                    DraftOutboxOperationRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DraftOutboxOperationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DraftOutboxOperationsTable,
      DraftOutboxOperationRow,
      $$DraftOutboxOperationsTableFilterComposer,
      $$DraftOutboxOperationsTableOrderingComposer,
      $$DraftOutboxOperationsTableAnnotationComposer,
      $$DraftOutboxOperationsTableCreateCompanionBuilder,
      $$DraftOutboxOperationsTableUpdateCompanionBuilder,
      (
        DraftOutboxOperationRow,
        BaseReferences<
          _$AppDatabase,
          $DraftOutboxOperationsTable,
          DraftOutboxOperationRow
        >,
      ),
      DraftOutboxOperationRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ProductsTableTableManager get products =>
      $$ProductsTableTableManager(_db, _db.products);
  $$SellingOptionsTableTableManager get sellingOptions =>
      $$SellingOptionsTableTableManager(_db, _db.sellingOptions);
  $$StockTransactionsTableTableManager get stockTransactions =>
      $$StockTransactionsTableTableManager(_db, _db.stockTransactions);
  $$BillsTableTableManager get bills =>
      $$BillsTableTableManager(_db, _db.bills);
  $$BillLinesTableTableManager get billLines =>
      $$BillLinesTableTableManager(_db, _db.billLines);
  $$CustomersTableTableManager get customers =>
      $$CustomersTableTableManager(_db, _db.customers);
  $$BillSettlementsTableTableManager get billSettlements =>
      $$BillSettlementsTableTableManager(_db, _db.billSettlements);
  $$StorePaymentProfilesTableTableManager get storePaymentProfiles =>
      $$StorePaymentProfilesTableTableManager(_db, _db.storePaymentProfiles);
  $$SyncMetadataTableTableManager get syncMetadata =>
      $$SyncMetadataTableTableManager(_db, _db.syncMetadata);
  $$ProductEmbeddingsTableTableManager get productEmbeddings =>
      $$ProductEmbeddingsTableTableManager(_db, _db.productEmbeddings);
  $$DeviceIdentitiesTableTableManager get deviceIdentities =>
      $$DeviceIdentitiesTableTableManager(_db, _db.deviceIdentities);
  $$OfflineSessionsTableTableManager get offlineSessions =>
      $$OfflineSessionsTableTableManager(_db, _db.offlineSessions);
  $$DraftOutboxOperationsTableTableManager get draftOutboxOperations =>
      $$DraftOutboxOperationsTableTableManager(_db, _db.draftOutboxOperations);
}
