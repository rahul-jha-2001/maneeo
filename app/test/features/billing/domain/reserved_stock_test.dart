import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/billing/domain/reserved_stock.dart';

void main() {
  group('reservedForOrders', () {
    test('billing into stock kept for orders is flagged', () {
      expect(reservedForOrders(1000, 800, 300), isTrue);
    });

    test('nothing committed never warns, even when over stock', () {
      expect(reservedForOrders(1000, 0, 300), isFalse);
      expect(reservedForOrders(1000, 0, 5000), isFalse);
    });

    test('billing only the free stock does not warn', () {
      expect(reservedForOrders(1000, 800, 200), isFalse);
    });
  });
}
