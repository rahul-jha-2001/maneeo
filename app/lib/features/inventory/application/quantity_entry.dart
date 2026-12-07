import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/l10n/app_localizations.dart';

extension BaseUnitNames on BaseUnit {
  /// The singular unit word shown after a stock quantity, for example `piece`.
  String singularName(AppLocalizations l10n) => switch (this) {
    BaseUnit.piece => l10n.inventoryBaseUnitPiece,
    BaseUnit.gram => l10n.inventoryBaseUnitGram,
    BaseUnit.millilitre => l10n.inventoryBaseUnitMillilitre,
  };
}

enum QuantityUnit { item, gram, kilogram, millilitre, litre }

extension QuantityUnitRules on QuantityUnit {
  BaseUnit get baseUnit => switch (this) {
    QuantityUnit.item => BaseUnit.piece,
    QuantityUnit.gram || QuantityUnit.kilogram => BaseUnit.gram,
    QuantityUnit.millilitre || QuantityUnit.litre => BaseUnit.millilitre,
  };

  int get baseUnitsPerInputUnit => switch (this) {
    QuantityUnit.kilogram || QuantityUnit.litre => 1000,
    QuantityUnit.item || QuantityUnit.gram || QuantityUnit.millilitre => 1,
  };

  ReceiptInputUnit get receiptInputUnit => switch (this) {
    QuantityUnit.item => ReceiptInputUnit.piece,
    QuantityUnit.gram => ReceiptInputUnit.gram,
    QuantityUnit.kilogram => ReceiptInputUnit.kilogram,
    QuantityUnit.millilitre => ReceiptInputUnit.millilitre,
    QuantityUnit.litre => ReceiptInputUnit.litre,
  };

  String get symbol => switch (this) {
    QuantityUnit.item => 'item',
    QuantityUnit.gram => 'g',
    QuantityUnit.kilogram => 'kg',
    QuantityUnit.millilitre => 'ml',
    QuantityUnit.litre => 'L',
  };

  /// [symbol] for screens: only the word for an item needs translating, the
  /// metric symbols are the same in every language.
  String localizedSymbol(AppLocalizations l10n) =>
      this == QuantityUnit.item ? l10n.inventoryUnitItem : symbol;

  /// The unit as a word where one exists (litre), otherwise [localizedSymbol].
  String localizedName(AppLocalizations l10n) => switch (this) {
    QuantityUnit.litre => l10n.inventoryUnitLitre,
    _ => localizedSymbol(l10n),
  };
}

final class QuantityEntry {
  const QuantityEntry({required this.amount, required this.unit});

  final String amount;
  final QuantityUnit unit;

  QuantityEntry copyWith({String? amount, QuantityUnit? unit}) {
    return QuantityEntry(
      amount: amount ?? this.amount,
      unit: unit ?? this.unit,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuantityEntry &&
          runtimeType == other.runtimeType &&
          amount == other.amount &&
          unit == other.unit;

  @override
  int get hashCode => Object.hash(amount, unit);

  @override
  String toString() => 'QuantityEntry(amount: $amount, unit: $unit)';
}

int? quantityEntryToBaseQuantity(
  QuantityEntry entry, {
  required BaseUnit expectedBaseUnit,
  bool emptyIsNull = true,
}) {
  final trimmed = entry.amount.trim();
  if (trimmed.isEmpty) {
    if (emptyIsNull) return null;
    throw const ValidationException('Quantity amount cannot be empty');
  }

  if (entry.unit.baseUnit != expectedBaseUnit) {
    throw const ValidationException(
      'Quantity unit is not compatible with product base unit',
    );
  }

  try {
    final result = parseBaseQuantity(
      input: trimmed,
      baseUnitsPerInputUnit: entry.unit.baseUnitsPerInputUnit,
    );
    if (result <= 0) {
      throw const ValidationException('Quantity must be greater than zero');
    }
    return result;
  } on ArgumentError catch (e) {
    throw ValidationException(
      e.message?.toString() ?? 'Invalid quantity value',
    );
  }
}

/// Formats a stock quantity. Pass [l10n] on screens so the word for an item
/// follows the app language; without it the English text is returned.
String formatBaseQuantity(
  BaseUnit baseUnit,
  int baseQuantity, {
  AppLocalizations? l10n,
}) {
  switch (baseUnit) {
    case BaseUnit.piece:
      final sign = baseQuantity < 0 ? '-' : '';
      final absQty = baseQuantity.abs();
      if (l10n != null) return '$sign${l10n.inventoryItemCount(absQty)}';
      return absQty == 1 ? '${sign}1 item' : '$sign$absQty items';
    case BaseUnit.gram:
      return _formatQuotientRemainder(
        baseQuantity: baseQuantity,
        divisor: 1000,
        largeUnit: 'kg',
        smallUnit: 'g',
      );
    case BaseUnit.millilitre:
      return _formatQuotientRemainder(
        baseQuantity: baseQuantity,
        divisor: 1000,
        largeUnit: 'L',
        smallUnit: 'ml',
      );
  }
}

String _formatQuotientRemainder({
  required int baseQuantity,
  required int divisor,
  required String largeUnit,
  required String smallUnit,
}) {
  final sign = baseQuantity < 0 ? '-' : '';
  final absQty = baseQuantity.abs();
  if (absQty >= divisor) {
    final quotient = absQty ~/ divisor;
    final remainder = absQty % divisor;
    if (remainder == 0) {
      return '$sign$quotient $largeUnit';
    }
    final remainderStr = remainder
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '$sign$quotient.$remainderStr $largeUnit';
  }
  return '$sign$absQty $smallUnit';
}
