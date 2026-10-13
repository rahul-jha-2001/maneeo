import 'package:unknown/features/inventory/domain/product.dart';

sealed class SaleDecision {
  const SaleDecision();
}

final class DirectAdd extends SaleDecision {
  const DirectAdd(this.option, this.baseQuantity);

  final SellingOption option;
  final int baseQuantity;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DirectAdd &&
          runtimeType == other.runtimeType &&
          option == other.option &&
          baseQuantity == other.baseQuantity;

  @override
  int get hashCode => Object.hash(option, baseQuantity);

  @override
  String toString() =>
      'DirectAdd(option: ${option.id}, baseQuantity: $baseQuantity)';
}

final class NeedsSheet extends SaleDecision {
  const NeedsSheet(this.preselected);

  final SellingOption preselected;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NeedsSheet &&
          runtimeType == other.runtimeType &&
          preselected == other.preselected;

  @override
  int get hashCode => preselected.hashCode;

  @override
  String toString() => 'NeedsSheet(preselected: ${preselected.id})';
}

final class NoActiveOption extends SaleDecision {
  const NoActiveOption();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NoActiveOption && runtimeType == other.runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() => 'NoActiveOption()';
}

final class InvalidScannedOption extends SaleDecision {
  const InvalidScannedOption(this.scannedOptionId);

  final String scannedOptionId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InvalidScannedOption &&
          runtimeType == other.runtimeType &&
          scannedOptionId == other.scannedOptionId;

  @override
  int get hashCode => scannedOptionId.hashCode;

  @override
  String toString() => 'InvalidScannedOption($scannedOptionId)';
}

SaleDecision decideSale(Product product, {String? scannedOptionId}) {
  final active = product.activeSellingOptions;

  if (scannedOptionId != null) {
    final match = active.where((o) => o.id == scannedOptionId).firstOrNull;
    if (match == null || match.kind != SellingOptionKind.fixed) {
      return InvalidScannedOption(scannedOptionId);
    }
    return DirectAdd(match, match.baseUnitsPerInputUnit);
  }

  if (active.isEmpty) {
    return const NoActiveOption();
  }

  // One active fixed option: add one selling unit (one item, one sack, one
  // pack) without asking. Only a measured option needs an amount.
  if (active.length == 1 && active.first.kind == SellingOptionKind.fixed) {
    return DirectAdd(active.first, active.first.baseUnitsPerInputUnit);
  }

  return NeedsSheet(active.first);
}
