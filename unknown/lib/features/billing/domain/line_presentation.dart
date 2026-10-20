import 'package:unknown/l10n/app_localizations_en.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/quantity_preview.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';

/// How a bill line reads in the cart, derived only from the line's own
/// snapshot fields. A later rename or retirement of the live selling option
/// never changes this output.
final class LinePresentation {
  const LinePresentation({
    required this.title,
    required this.detail,
    required this.quantityLabel,
    required this.usesStepper,
  });

  final String title;
  final String detail;
  final String quantityLabel;

  /// Fixed packs and fixed single items step by whole input units.
  /// Measured lines are edited through the quantity sheet instead.
  final bool usesStepper;
}

/// [l10n] defaults to English for callers without a [BuildContext].
LinePresentation presentLine(BillLine line, [AppLocalizations? l10n]) {
  final strings = l10n ?? AppLocalizationsEn();
  switch (line.sellingOptionKind) {
    case SellingOptionKind.measured:
      final quantity = formatBaseQuantity(
        line.productBaseUnit,
        line.baseQuantity,
      );
      final price = formatOptionPrice(
        _snapshotOption(line),
        line.productBaseUnit,
        strings,
      );
      return LinePresentation(
        title: line.productName,
        detail: strings.billingLineMeasuredDetail(quantity, price),
        quantityLabel: quantity,
        usesStepper: false,
      );
    case SellingOptionKind.fixed:
      final count = line.baseQuantity ~/ line.baseUnitsPerInputUnit;
      final isSingleItem =
          line.productBaseUnit == BaseUnit.piece &&
          line.baseUnitsPerInputUnit == 1;
      if (isSingleItem) {
        return LinePresentation(
          title: line.productName,
          detail: '$count × ${_cleanMoney(line.unitPricePaise)}',
          quantityLabel: '$count',
          usesStepper: true,
        );
      }
      final label = line.sellingOptionLabel;
      final packs = count == 1 && !_startsWithDigit(label)
          ? '1 $label'
          : '$count × $label';
      final stock = formatBaseQuantity(line.productBaseUnit, line.baseQuantity);
      return LinePresentation(
        title: line.productName,
        detail: strings.billingLinePackDetail(packs, stock),
        quantityLabel: '$count',
        usesStepper: true,
      );
  }
}

SellingOption _snapshotOption(BillLine line) => SellingOption(
  id: line.sellingOptionId,
  productId: line.productId,
  label: line.sellingOptionLabel,
  baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
  pricePaise: line.unitPricePaise,
  pricedBaseQuantity: line.pricedBaseQuantity,
  sortOrder: 0,
  kind: line.sellingOptionKind,
  isActive: true,
);

bool _startsWithDigit(String value) =>
    value.isNotEmpty &&
    value.codeUnitAt(0) >= 0x30 &&
    value.codeUnitAt(0) <= 0x39;

String _cleanMoney(int paise) {
  final text = Money.fromPaise(paise).format();
  return text.endsWith('.00') ? text.substring(0, text.length - 3) : text;
}
