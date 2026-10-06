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
    barcode,
    name,
    imagePath,
    category,
    costPricePaise,
    defaultSellingPricePaise,
    baseUnit,
    stockBaseQuantity,
    lowStockThresholdBaseQuantity,
    createdAt,
    updatedAt,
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
    if (data.containsKey('low_stock_threshold_base_quantity')) {
      context.handle(
        _lowStockThresholdBaseQuantityMeta,
        lowStockThresholdBaseQuantity.isAcceptableOrUnknown(
          data['low_stock_threshold_base_quantity']!,
          _lowStockThresholdBaseQuantityMeta,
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
      costPricePaise: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost_price_paise'],
      )!,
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
      lowStockThresholdBaseQuantity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}low_stock_threshold_base_quantity'],
      ),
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
  final int costPricePaise;
  final int defaultSellingPricePaise;
  final String baseUnit;
  final int stockBaseQuantity;
  final int? lowStockThresholdBaseQuantity;
  final DateTime createdAt;
  final DateTime updatedAt;
  const ProductRow({
    required this.id,
    this.barcode,
    required this.name,
    this.imagePath,
    this.category,
    required this.costPricePaise,
    required this.defaultSellingPricePaise,
    required this.baseUnit,
    required this.stockBaseQuantity,
    this.lowStockThresholdBaseQuantity,
    required this.createdAt,
    required this.updatedAt,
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
    map['cost_price_paise'] = Variable<int>(costPricePaise);
    map['default_selling_price_paise'] = Variable<int>(
      defaultSellingPricePaise,
    );
    map['base_unit'] = Variable<String>(baseUnit);
    map['stock_base_quantity'] = Variable<int>(stockBaseQuantity);
    if (!nullToAbsent || lowStockThresholdBaseQuantity != null) {
      map['low_stock_threshold_base_quantity'] = Variable<int>(
        lowStockThresholdBaseQuantity,
      );
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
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
      costPricePaise: Value(costPricePaise),
      defaultSellingPricePaise: Value(defaultSellingPricePaise),
      baseUnit: Value(baseUnit),
      stockBaseQuantity: Value(stockBaseQuantity),
      lowStockThresholdBaseQuantity:
          lowStockThresholdBaseQuantity == null && nullToAbsent
          ? const Value.absent()
          : Value(lowStockThresholdBaseQuantity),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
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
      costPricePaise: serializer.fromJson<int>(json['costPricePaise']),
      defaultSellingPricePaise: serializer.fromJson<int>(
        json['defaultSellingPricePaise'],
      ),
      baseUnit: serializer.fromJson<String>(json['baseUnit']),
      stockBaseQuantity: serializer.fromJson<int>(json['stockBaseQuantity']),
      lowStockThresholdBaseQuantity: serializer.fromJson<int?>(
        json['lowStockThresholdBaseQuantity'],
      ),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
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
      'costPricePaise': serializer.toJson<int>(costPricePaise),
      'defaultSellingPricePaise': serializer.toJson<int>(
        defaultSellingPricePaise,
      ),
      'baseUnit': serializer.toJson<String>(baseUnit),
      'stockBaseQuantity': serializer.toJson<int>(stockBaseQuantity),
      'lowStockThresholdBaseQuantity': serializer.toJson<int?>(
        lowStockThresholdBaseQuantity,
      ),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ProductRow copyWith({
    String? id,
    Value<String?> barcode = const Value.absent(),
    String? name,
    Value<String?> imagePath = const Value.absent(),
    Value<String?> category = const Value.absent(),
    int? costPricePaise,
    int? defaultSellingPricePaise,
    String? baseUnit,
    int? stockBaseQuantity,
    Value<int?> lowStockThresholdBaseQuantity = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ProductRow(
    id: id ?? this.id,
    barcode: barcode.present ? barcode.value : this.barcode,
    name: name ?? this.name,
    imagePath: imagePath.present ? imagePath.value : this.imagePath,
    category: category.present ? category.value : this.category,
    costPricePaise: costPricePaise ?? this.costPricePaise,
    defaultSellingPricePaise:
        defaultSellingPricePaise ?? this.defaultSellingPricePaise,
    baseUnit: baseUnit ?? this.baseUnit,
    stockBaseQuantity: stockBaseQuantity ?? this.stockBaseQuantity,
    lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity.present
        ? lowStockThresholdBaseQuantity.value
        : this.lowStockThresholdBaseQuantity,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ProductRow copyWithCompanion(ProductsCompanion data) {
    return ProductRow(
      id: data.id.present ? data.id.value : this.id,
      barcode: data.barcode.present ? data.barcode.value : this.barcode,
      name: data.name.present ? data.name.value : this.name,
      imagePath: data.imagePath.present ? data.imagePath.value : this.imagePath,
      category: data.category.present ? data.category.value : this.category,
      costPricePaise: data.costPricePaise.present
          ? data.costPricePaise.value
          : this.costPricePaise,
      defaultSellingPricePaise: data.defaultSellingPricePaise.present
          ? data.defaultSellingPricePaise.value
          : this.defaultSellingPricePaise,
      baseUnit: data.baseUnit.present ? data.baseUnit.value : this.baseUnit,
      stockBaseQuantity: data.stockBaseQuantity.present
          ? data.stockBaseQuantity.value
          : this.stockBaseQuantity,
      lowStockThresholdBaseQuantity: data.lowStockThresholdBaseQuantity.present
          ? data.lowStockThresholdBaseQuantity.value
          : this.lowStockThresholdBaseQuantity,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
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
          ..write('costPricePaise: $costPricePaise, ')
          ..write('defaultSellingPricePaise: $defaultSellingPricePaise, ')
          ..write('baseUnit: $baseUnit, ')
          ..write('stockBaseQuantity: $stockBaseQuantity, ')
          ..write(
            'lowStockThresholdBaseQuantity: $lowStockThresholdBaseQuantity, ',
          )
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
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
    costPricePaise,
    defaultSellingPricePaise,
    baseUnit,
    stockBaseQuantity,
    lowStockThresholdBaseQuantity,
    createdAt,
    updatedAt,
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
          other.costPricePaise == this.costPricePaise &&
          other.defaultSellingPricePaise == this.defaultSellingPricePaise &&
          other.baseUnit == this.baseUnit &&
          other.stockBaseQuantity == this.stockBaseQuantity &&
          other.lowStockThresholdBaseQuantity ==
              this.lowStockThresholdBaseQuantity &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ProductsCompanion extends UpdateCompanion<ProductRow> {
  final Value<String> id;
  final Value<String?> barcode;
  final Value<String> name;
  final Value<String?> imagePath;
  final Value<String?> category;
  final Value<int> costPricePaise;
  final Value<int> defaultSellingPricePaise;
  final Value<String> baseUnit;
  final Value<int> stockBaseQuantity;
  final Value<int?> lowStockThresholdBaseQuantity;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ProductsCompanion({
    this.id = const Value.absent(),
    this.barcode = const Value.absent(),
    this.name = const Value.absent(),
    this.imagePath = const Value.absent(),
    this.category = const Value.absent(),
    this.costPricePaise = const Value.absent(),
    this.defaultSellingPricePaise = const Value.absent(),
    this.baseUnit = const Value.absent(),
    this.stockBaseQuantity = const Value.absent(),
    this.lowStockThresholdBaseQuantity = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProductsCompanion.insert({
    required String id,
    this.barcode = const Value.absent(),
    required String name,
    this.imagePath = const Value.absent(),
    this.category = const Value.absent(),
    required int costPricePaise,
    required int defaultSellingPricePaise,
    required String baseUnit,
    this.stockBaseQuantity = const Value.absent(),
    this.lowStockThresholdBaseQuantity = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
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
    Expression<int>? costPricePaise,
    Expression<int>? defaultSellingPricePaise,
    Expression<String>? baseUnit,
    Expression<int>? stockBaseQuantity,
    Expression<int>? lowStockThresholdBaseQuantity,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (barcode != null) 'barcode': barcode,
      if (name != null) 'name': name,
      if (imagePath != null) 'image_path': imagePath,
      if (category != null) 'category': category,
      if (costPricePaise != null) 'cost_price_paise': costPricePaise,
      if (defaultSellingPricePaise != null)
        'default_selling_price_paise': defaultSellingPricePaise,
      if (baseUnit != null) 'base_unit': baseUnit,
      if (stockBaseQuantity != null) 'stock_base_quantity': stockBaseQuantity,
      if (lowStockThresholdBaseQuantity != null)
        'low_stock_threshold_base_quantity': lowStockThresholdBaseQuantity,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProductsCompanion copyWith({
    Value<String>? id,
    Value<String?>? barcode,
    Value<String>? name,
    Value<String?>? imagePath,
    Value<String?>? category,
    Value<int>? costPricePaise,
    Value<int>? defaultSellingPricePaise,
    Value<String>? baseUnit,
    Value<int>? stockBaseQuantity,
    Value<int?>? lowStockThresholdBaseQuantity,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ProductsCompanion(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      imagePath: imagePath ?? this.imagePath,
      category: category ?? this.category,
      costPricePaise: costPricePaise ?? this.costPricePaise,
      defaultSellingPricePaise:
          defaultSellingPricePaise ?? this.defaultSellingPricePaise,
      baseUnit: baseUnit ?? this.baseUnit,
      stockBaseQuantity: stockBaseQuantity ?? this.stockBaseQuantity,
      lowStockThresholdBaseQuantity:
          lowStockThresholdBaseQuantity ?? this.lowStockThresholdBaseQuantity,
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
    if (costPricePaise.present) {
      map['cost_price_paise'] = Variable<int>(costPricePaise.value);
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
    if (lowStockThresholdBaseQuantity.present) {
      map['low_stock_threshold_base_quantity'] = Variable<int>(
        lowStockThresholdBaseQuantity.value,
      );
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
    return (StringBuffer('ProductsCompanion(')
          ..write('id: $id, ')
          ..write('barcode: $barcode, ')
          ..write('name: $name, ')
          ..write('imagePath: $imagePath, ')
          ..write('category: $category, ')
          ..write('costPricePaise: $costPricePaise, ')
          ..write('defaultSellingPricePaise: $defaultSellingPricePaise, ')
          ..write('baseUnit: $baseUnit, ')
          ..write('stockBaseQuantity: $stockBaseQuantity, ')
          ..write(
            'lowStockThresholdBaseQuantity: $lowStockThresholdBaseQuantity, ',
          )
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    productId,
    label,
    baseUnitsPerInputUnit,
    pricePaise,
    pricedBaseQuantity,
    sortOrder,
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
  const SellingOptionRow({
    required this.id,
    required this.productId,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.sortOrder,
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
  }) => SellingOptionRow(
    id: id ?? this.id,
    productId: productId ?? this.productId,
    label: label ?? this.label,
    baseUnitsPerInputUnit: baseUnitsPerInputUnit ?? this.baseUnitsPerInputUnit,
    pricePaise: pricePaise ?? this.pricePaise,
    pricedBaseQuantity: pricedBaseQuantity ?? this.pricedBaseQuantity,
    sortOrder: sortOrder ?? this.sortOrder,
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
          ..write('sortOrder: $sortOrder')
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
          other.sortOrder == this.sortOrder);
}

class SellingOptionsCompanion extends UpdateCompanion<SellingOptionRow> {
  final Value<String> id;
  final Value<String> productId;
  final Value<String> label;
  final Value<int> baseUnitsPerInputUnit;
  final Value<int> pricePaise;
  final Value<int> pricedBaseQuantity;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const SellingOptionsCompanion({
    this.id = const Value.absent(),
    this.productId = const Value.absent(),
    this.label = const Value.absent(),
    this.baseUnitsPerInputUnit = const Value.absent(),
    this.pricePaise = const Value.absent(),
    this.pricedBaseQuantity = const Value.absent(),
    this.sortOrder = const Value.absent(),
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    productId,
    deltaBaseQuantity,
    type,
    reason,
    createdAt,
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
  const StockTransactionRow({
    required this.id,
    required this.productId,
    required this.deltaBaseQuantity,
    required this.type,
    this.reason,
    required this.createdAt,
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
    };
  }

  StockTransactionRow copyWith({
    String? id,
    String? productId,
    int? deltaBaseQuantity,
    String? type,
    Value<String?> reason = const Value.absent(),
    DateTime? createdAt,
  }) => StockTransactionRow(
    id: id ?? this.id,
    productId: productId ?? this.productId,
    deltaBaseQuantity: deltaBaseQuantity ?? this.deltaBaseQuantity,
    type: type ?? this.type,
    reason: reason.present ? reason.value : this.reason,
    createdAt: createdAt ?? this.createdAt,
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
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, productId, deltaBaseQuantity, type, reason, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StockTransactionRow &&
          other.id == this.id &&
          other.productId == this.productId &&
          other.deltaBaseQuantity == this.deltaBaseQuantity &&
          other.type == this.type &&
          other.reason == this.reason &&
          other.createdAt == this.createdAt);
}

class StockTransactionsCompanion extends UpdateCompanion<StockTransactionRow> {
  final Value<String> id;
  final Value<String> productId;
  final Value<int> deltaBaseQuantity;
  final Value<String> type;
  final Value<String?> reason;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const StockTransactionsCompanion({
    this.id = const Value.absent(),
    this.productId = const Value.absent(),
    this.deltaBaseQuantity = const Value.absent(),
    this.type = const Value.absent(),
    this.reason = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StockTransactionsCompanion.insert({
    required String id,
    required String productId,
    required int deltaBaseQuantity,
    required String type,
    this.reason = const Value.absent(),
    required DateTime createdAt,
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
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (productId != null) 'product_id': productId,
      if (deltaBaseQuantity != null) 'delta_base_quantity': deltaBaseQuantity,
      if (type != null) 'type': type,
      if (reason != null) 'reason': reason,
      if (createdAt != null) 'created_at': createdAt,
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
    Value<int>? rowid,
  }) {
    return StockTransactionsCompanion(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      deltaBaseQuantity: deltaBaseQuantity ?? this.deltaBaseQuantity,
      type: type ?? this.type,
      reason: reason ?? this.reason,
      createdAt: createdAt ?? this.createdAt,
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
  static const VerificationMeta _numberMeta = const VerificationMeta('number');
  @override
  late final GeneratedColumn<int> number = GeneratedColumn<int>(
    'number',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    number,
    status,
    createdAt,
    updatedAt,
    completedAt,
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
    if (data.containsKey('number')) {
      context.handle(
        _numberMeta,
        number.isAcceptableOrUnknown(data['number']!, _numberMeta),
      );
    } else if (isInserting) {
      context.missing(_numberMeta);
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BillRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BillRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      number: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}number'],
      )!,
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
    );
  }

  @override
  $BillsTable createAlias(String alias) {
    return $BillsTable(attachedDatabase, alias);
  }
}

class BillRow extends DataClass implements Insertable<BillRow> {
  final String id;
  final int number;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  const BillRow({
    required this.id,
    required this.number,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['number'] = Variable<int>(number);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<DateTime>(completedAt);
    }
    return map;
  }

  BillsCompanion toCompanion(bool nullToAbsent) {
    return BillsCompanion(
      id: Value(id),
      number: Value(number),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
    );
  }

  factory BillRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BillRow(
      id: serializer.fromJson<String>(json['id']),
      number: serializer.fromJson<int>(json['number']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      completedAt: serializer.fromJson<DateTime?>(json['completedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'number': serializer.toJson<int>(number),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'completedAt': serializer.toJson<DateTime?>(completedAt),
    };
  }

  BillRow copyWith({
    String? id,
    int? number,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<DateTime?> completedAt = const Value.absent(),
  }) => BillRow(
    id: id ?? this.id,
    number: number ?? this.number,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
  );
  BillRow copyWithCompanion(BillsCompanion data) {
    return BillRow(
      id: data.id.present ? data.id.value : this.id,
      number: data.number.present ? data.number.value : this.number,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BillRow(')
          ..write('id: $id, ')
          ..write('number: $number, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, number, status, createdAt, updatedAt, completedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BillRow &&
          other.id == this.id &&
          other.number == this.number &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.completedAt == this.completedAt);
}

class BillsCompanion extends UpdateCompanion<BillRow> {
  final Value<String> id;
  final Value<int> number;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<DateTime?> completedAt;
  final Value<int> rowid;
  const BillsCompanion({
    this.id = const Value.absent(),
    this.number = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BillsCompanion.insert({
    required String id,
    required int number,
    required String status,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.completedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       number = Value(number),
       status = Value(status),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<BillRow> custom({
    Expression<String>? id,
    Expression<int>? number,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<DateTime>? completedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (number != null) 'number': number,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BillsCompanion copyWith({
    Value<String>? id,
    Value<int>? number,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<DateTime?>? completedAt,
    Value<int>? rowid,
  }) {
    return BillsCompanion(
      id: id ?? this.id,
      number: number ?? this.number,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (number.present) {
      map['number'] = Variable<int>(number.value);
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
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BillsCompanion(')
          ..write('id: $id, ')
          ..write('number: $number, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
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
    );
  }

  @override
  $BillLinesTable createAlias(String alias) {
    return $BillLinesTable(attachedDatabase, alias);
  }
}

class BillLineRow extends DataClass implements Insertable<BillLineRow> {
  final String id;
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
  const BillLineRow({
    required this.id,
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
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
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
    return map;
  }

  BillLinesCompanion toCompanion(bool nullToAbsent) {
    return BillLinesCompanion(
      id: Value(id),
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
    );
  }

  factory BillLineRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BillLineRow(
      id: serializer.fromJson<String>(json['id']),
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
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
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
    };
  }

  BillLineRow copyWith({
    String? id,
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
  }) => BillLineRow(
    id: id ?? this.id,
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
  );
  BillLineRow copyWithCompanion(BillLinesCompanion data) {
    return BillLineRow(
      id: data.id.present ? data.id.value : this.id,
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
    );
  }

  @override
  String toString() {
    return (StringBuffer('BillLineRow(')
          ..write('id: $id, ')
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
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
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
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BillLineRow &&
          other.id == this.id &&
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
          other.createdAt == this.createdAt);
}

class BillLinesCompanion extends UpdateCompanion<BillLineRow> {
  final Value<String> id;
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
  final Value<int> rowid;
  const BillLinesCompanion({
    this.id = const Value.absent(),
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
    this.rowid = const Value.absent(),
  });
  BillLinesCompanion.insert({
    required String id,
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
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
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
      if (rowid != null) 'rowid': rowid,
    });
  }

  BillLinesCompanion copyWith({
    Value<String>? id,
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
    Value<int>? rowid,
  }) {
    return BillLinesCompanion(
      id: id ?? this.id,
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
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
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
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BillLinesCompanion(')
          ..write('id: $id, ')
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
  ]);
}

typedef $$ProductsTableCreateCompanionBuilder = ProductsCompanion Function({
  required String id,
  Value<String?> barcode,
  required String name,
  Value<String?> imagePath,
  Value<String?> category,
  required int costPricePaise,
  required int defaultSellingPricePaise,
  required String baseUnit,
  Value<int> stockBaseQuantity,
  Value<int?> lowStockThresholdBaseQuantity,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<int> rowid,
});
typedef $$ProductsTableUpdateCompanionBuilder = ProductsCompanion Function({
  Value<String> id,
  Value<String?> barcode,
  Value<String> name,
  Value<String?> imagePath,
  Value<String?> category,
  Value<int> costPricePaise,
  Value<int> defaultSellingPricePaise,
  Value<String> baseUnit,
  Value<int> stockBaseQuantity,
  Value<int?> lowStockThresholdBaseQuantity,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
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

  ColumnFilters<int> get costPricePaise => $composableBuilder(
    column: $table.costPricePaise,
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

  ColumnFilters<int> get lowStockThresholdBaseQuantity => $composableBuilder(
    column: $table.lowStockThresholdBaseQuantity,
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

  ColumnOrderings<int> get costPricePaise => $composableBuilder(
    column: $table.costPricePaise,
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

  ColumnOrderings<int> get lowStockThresholdBaseQuantity => $composableBuilder(
    column: $table.lowStockThresholdBaseQuantity,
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

  GeneratedColumn<int> get costPricePaise => $composableBuilder(
    column: $table.costPricePaise,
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

  GeneratedColumn<int> get lowStockThresholdBaseQuantity => $composableBuilder(
    column: $table.lowStockThresholdBaseQuantity,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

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
                Value<int> costPricePaise = const Value.absent(),
                Value<int> defaultSellingPricePaise = const Value.absent(),
                Value<String> baseUnit = const Value.absent(),
                Value<int> stockBaseQuantity = const Value.absent(),
                Value<int?> lowStockThresholdBaseQuantity =
                    const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProductsCompanion(
                id: id,
                barcode: barcode,
                name: name,
                imagePath: imagePath,
                category: category,
                costPricePaise: costPricePaise,
                defaultSellingPricePaise: defaultSellingPricePaise,
                baseUnit: baseUnit,
                stockBaseQuantity: stockBaseQuantity,
                lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> barcode = const Value.absent(),
                required String name,
                Value<String?> imagePath = const Value.absent(),
                Value<String?> category = const Value.absent(),
                required int costPricePaise,
                required int defaultSellingPricePaise,
                required String baseUnit,
                Value<int> stockBaseQuantity = const Value.absent(),
                Value<int?> lowStockThresholdBaseQuantity =
                    const Value.absent(),
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ProductsCompanion.insert(
                id: id,
                barcode: barcode,
                name: name,
                imagePath: imagePath,
                category: category,
                costPricePaise: costPricePaise,
                defaultSellingPricePaise: defaultSellingPricePaise,
                baseUnit: baseUnit,
                stockBaseQuantity: stockBaseQuantity,
                lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity,
                createdAt: createdAt,
                updatedAt: updatedAt,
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
                Value<int> rowid = const Value.absent(),
              }) => SellingOptionsCompanion(
                id: id,
                productId: productId,
                label: label,
                baseUnitsPerInputUnit: baseUnitsPerInputUnit,
                pricePaise: pricePaise,
                pricedBaseQuantity: pricedBaseQuantity,
                sortOrder: sortOrder,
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
                Value<int> rowid = const Value.absent(),
              }) => SellingOptionsCompanion.insert(
                id: id,
                productId: productId,
                label: label,
                baseUnitsPerInputUnit: baseUnitsPerInputUnit,
                pricePaise: pricePaise,
                pricedBaseQuantity: pricedBaseQuantity,
                sortOrder: sortOrder,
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
                Value<int> rowid = const Value.absent(),
              }) => StockTransactionsCompanion(
                id: id,
                productId: productId,
                deltaBaseQuantity: deltaBaseQuantity,
                type: type,
                reason: reason,
                createdAt: createdAt,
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
                Value<int> rowid = const Value.absent(),
              }) => StockTransactionsCompanion.insert(
                id: id,
                productId: productId,
                deltaBaseQuantity: deltaBaseQuantity,
                type: type,
                reason: reason,
                createdAt: createdAt,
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
  required int number,
  required String status,
  required DateTime createdAt,
  required DateTime updatedAt,
  Value<DateTime?> completedAt,
  Value<int> rowid,
});
typedef $$BillsTableUpdateCompanionBuilder = BillsCompanion Function({
  Value<String> id,
  Value<int> number,
  Value<String> status,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
  Value<DateTime?> completedAt,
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

  ColumnFilters<int> get number => $composableBuilder(
    column: $table.number,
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

  ColumnOrderings<int> get number => $composableBuilder(
    column: $table.number,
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

  GeneratedColumn<int> get number =>
      $composableBuilder(column: $table.number, builder: (column) => column);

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
          PrefetchHooks Function({bool billLinesRefs})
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
                Value<int> number = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<DateTime?> completedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillsCompanion(
                id: id,
                number: number,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int number,
                required String status,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<DateTime?> completedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BillsCompanion.insert(
                id: id,
                number: number,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                completedAt: completedAt,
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
          prefetchHooksCallback: ({billLinesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (billLinesRefs) db.billLines],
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
                          $$BillsTableReferences(db, table, p0).billLinesRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.billId == item.id),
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
      PrefetchHooks Function({bool billLinesRefs})
    >;
typedef $$BillLinesTableCreateCompanionBuilder = BillLinesCompanion Function({
  required String id,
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
  Value<int> rowid,
});
typedef $$BillLinesTableUpdateCompanionBuilder = BillLinesCompanion Function({
  Value<String> id,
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
                Value<int> rowid = const Value.absent(),
              }) => BillLinesCompanion(
                id: id,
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
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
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
                Value<int> rowid = const Value.absent(),
              }) => BillLinesCompanion.insert(
                id: id,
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
}
