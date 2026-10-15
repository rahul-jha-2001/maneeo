import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/domain/store_type.dart';

void main() {
  test('StoreType maps every supported API value and label', () {
    const expected = <StoreType, (String, String)>{
      StoreType.kiranaGrocery: ('kirana_grocery', 'Kirana & grocery'),
      StoreType.pharmacy: ('pharmacy', 'Pharmacy'),
      StoreType.stationery: ('stationery', 'Stationery'),
      StoreType.hardware: ('hardware', 'Hardware'),
      StoreType.clothing: ('clothing', 'Clothing'),
      StoreType.electronicsMobile: (
        'electronics_mobile',
        'Electronics & mobile',
      ),
      StoreType.foodBeverage: ('food_beverage', 'Food & beverage'),
      StoreType.generalRetail: ('general_retail', 'General retail'),
    };

    for (final entry in expected.entries) {
      expect(entry.key.apiValue, entry.value.$1);
      expect(entry.key.label, entry.value.$2);
      expect(StoreType.fromApi(entry.value.$1), entry.key);
    }
  });

  test('StoreType rejects unknown API values', () {
    expect(() => StoreType.fromApi('warehouse'), throwsFormatException);
  });

  test('membership parses and serializes store type', () {
    final json = <String, dynamic>{
      'store_id': 'store-1',
      'store_name': 'Rahul Store',
      'store_type': 'kirana_grocery',
      'is_owner': true,
      'roles': <String>[],
      'permissions': <String>['store.read'],
      'membership_status': 'active',
      'membership_version': 1,
      'created_at': '2026-10-15T10:00:00.000Z',
    };

    final membership = StoreMembershipSummary.fromJson(json);

    expect(membership.storeType, StoreType.kiranaGrocery);
    expect(membership.toJson()['store_type'], 'kirana_grocery');
  });
}
