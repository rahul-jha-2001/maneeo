enum BaseUnit {
  piece,
  gram,
  millilitre;

  static BaseUnit fromWire(String value) => switch (value) {
    'piece' => BaseUnit.piece,
    'gram' => BaseUnit.gram,
    'millilitre' => BaseUnit.millilitre,
    _ => throw FormatException('Unknown base unit: $value'),
  };
}

final class SaleUnit {
  SaleUnit({
    required String label,
    required this.baseUnit,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
  }) : label = label.trim() {
    if (this.label.isEmpty) {
      throw ArgumentError.value(label, 'label', 'must not be blank');
    }
    if (baseUnitsPerInputUnit <= 0) {
      throw ArgumentError.value(
        baseUnitsPerInputUnit,
        'baseUnitsPerInputUnit',
        'must be positive',
      );
    }
    if (pricePaise < 0) {
      throw ArgumentError.value(
        pricePaise,
        'pricePaise',
        'must not be negative',
      );
    }
    if (pricedBaseQuantity <= 0) {
      throw ArgumentError.value(
        pricedBaseQuantity,
        'pricedBaseQuantity',
        'must be positive',
      );
    }
  }

  final String label;
  final BaseUnit baseUnit;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
}

int parseBaseQuantity({
  required String input,
  required int baseUnitsPerInputUnit,
}) {
  if (baseUnitsPerInputUnit <= 0) {
    throw ArgumentError.value(
      baseUnitsPerInputUnit,
      'baseUnitsPerInputUnit',
      'must be positive',
    );
  }

  final normalized = input.trim();
  if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(normalized)) {
    throw ArgumentError.value(input, 'input', 'must be a positive number');
  }

  final parts = normalized.split('.');
  final fractionalDigits = parts.length == 2 ? parts[1].length : 0;
  final scale = _powerOfTen(fractionalDigits);
  final numerator =
      int.parse(parts[0]) * scale +
      (parts.length == 2 ? int.parse(parts[1]) : 0);
  final scaledQuantity = numerator * baseUnitsPerInputUnit;

  if (numerator <= 0) {
    throw ArgumentError.value(input, 'input', 'must be greater than zero');
  }
  if (scaledQuantity % scale != 0) {
    throw ArgumentError.value(
      input,
      'input',
      'cannot be represented in the product base unit',
    );
  }

  return scaledQuantity ~/ scale;
}

String formatQuantity({
  required int baseQuantity,
  required int baseUnitsPerInputUnit,
}) {
  if (baseUnitsPerInputUnit <= 0) return baseQuantity.toString();
  if (baseQuantity % baseUnitsPerInputUnit == 0) {
    return (baseQuantity ~/ baseUnitsPerInputUnit).toString();
  }
  final value = baseQuantity / baseUnitsPerInputUnit;
  return value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

int priceForBaseQuantity({
  required int baseQuantity,
  required int pricePaise,
  required int pricedBaseQuantity,
}) {
  if (baseQuantity <= 0) {
    throw ArgumentError.value(baseQuantity, 'baseQuantity', 'must be positive');
  }
  if (pricePaise < 0) {
    throw ArgumentError.value(pricePaise, 'pricePaise', 'must not be negative');
  }
  if (pricedBaseQuantity <= 0) {
    throw ArgumentError.value(
      pricedBaseQuantity,
      'pricedBaseQuantity',
      'must be positive',
    );
  }

  final numerator = baseQuantity * pricePaise;
  final wholePaise = numerator ~/ pricedBaseQuantity;
  final remainder = numerator % pricedBaseQuantity;
  return wholePaise + (remainder * 2 >= pricedBaseQuantity ? 1 : 0);
}

int _powerOfTen(int exponent) {
  var result = 1;
  for (var i = 0; i < exponent; i++) {
    result *= 10;
  }
  return result;
}
