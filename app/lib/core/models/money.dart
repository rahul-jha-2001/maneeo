import 'package:intl/intl.dart';

final class Money {
  const Money.fromPaise(this.paise);

  final int paise;

  Money operator +(Money other) => Money.fromPaise(paise + other.paise);

  Money multiply(int quantity) {
    if (quantity < 0) {
      throw ArgumentError.value(quantity, 'quantity', 'must not be negative');
    }
    return Money.fromPaise(paise * quantity);
  }

  String format() {
    return NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(paise / 100);
  }

  @override
  bool operator ==(Object other) => other is Money && other.paise == paise;

  @override
  int get hashCode => paise.hashCode;

  @override
  String toString() => 'Money.fromPaise($paise)';
}
