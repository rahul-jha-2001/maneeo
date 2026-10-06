import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/money.dart';

void main() {
  group('Money', () {
    test('formats integer paise as Indian rupees', () {
      expect(const Money.fromPaise(1234).format(), '₹12.34');
    });

    test('adds values without losing paise', () {
      final total = const Money.fromPaise(105) + const Money.fromPaise(210);

      expect(total, const Money.fromPaise(315));
    });

    test('multiplies by an integer quantity', () {
      expect(
        const Money.fromPaise(199).multiply(3),
        const Money.fromPaise(597),
      );
    });

    test('rejects a negative multiplier', () {
      expect(
        () => const Money.fromPaise(100).multiply(-1),
        throwsArgumentError,
      );
    });
  });
}
