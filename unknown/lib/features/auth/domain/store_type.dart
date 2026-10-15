enum StoreType {
  kiranaGrocery,
  pharmacy,
  stationery,
  hardware,
  clothing,
  electronicsMobile,
  foodBeverage,
  generalRetail;

  String get apiValue => switch (this) {
    StoreType.kiranaGrocery => 'kirana_grocery',
    StoreType.pharmacy => 'pharmacy',
    StoreType.stationery => 'stationery',
    StoreType.hardware => 'hardware',
    StoreType.clothing => 'clothing',
    StoreType.electronicsMobile => 'electronics_mobile',
    StoreType.foodBeverage => 'food_beverage',
    StoreType.generalRetail => 'general_retail',
  };

  String get label => switch (this) {
    StoreType.kiranaGrocery => 'Kirana & grocery',
    StoreType.pharmacy => 'Pharmacy',
    StoreType.stationery => 'Stationery',
    StoreType.hardware => 'Hardware',
    StoreType.clothing => 'Clothing',
    StoreType.electronicsMobile => 'Electronics & mobile',
    StoreType.foodBeverage => 'Food & beverage',
    StoreType.generalRetail => 'General retail',
  };

  static StoreType fromApi(String value) {
    for (final type in StoreType.values) {
      if (type.apiValue == value) return type;
    }
    throw FormatException('Unknown store type: $value');
  }
}
