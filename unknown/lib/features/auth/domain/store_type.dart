import 'package:unknown/l10n/app_localizations.dart';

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
    StoreType.kiranaGrocery => 'Kirana / Grocery',
    StoreType.pharmacy => 'Pharmacy',
    StoreType.stationery => 'Stationery',
    StoreType.hardware => 'Hardware',
    StoreType.clothing => 'Clothing',
    StoreType.electronicsMobile => 'Electronics / Mobile',
    StoreType.foodBeverage => 'Food & Beverage',
    StoreType.generalRetail => 'Other retail',
  };

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    StoreType.kiranaGrocery => l10n.authStoreTypeKirana,
    StoreType.pharmacy => l10n.authStoreTypePharmacy,
    StoreType.stationery => l10n.authStoreTypeStationery,
    StoreType.hardware => l10n.authStoreTypeHardware,
    StoreType.clothing => l10n.authStoreTypeClothing,
    StoreType.electronicsMobile => l10n.authStoreTypeElectronics,
    StoreType.foodBeverage => l10n.authStoreTypeFood,
    StoreType.generalRetail => l10n.authStoreTypeOther,
  };

  static StoreType fromApi(String value) {
    for (final type in StoreType.values) {
      if (type.apiValue == value) return type;
    }
    throw FormatException('Unknown store type: $value');
  }
}
