import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/l10n/app_localizations.dart';

extension BillLabels on Bill {
  /// The user-facing label: server number, then device-local ordinal, then
  /// "Draft".
  String numberLabelFor(AppLocalizations l10n) {
    final serverNumber = number;
    if (serverNumber != null) return l10n.billingBillNumber(serverNumber);
    final ordinal = localOrdinal;
    if (ordinal != null) return l10n.billingBillNewOrdinal(ordinal);
    return l10n.billingBillDraft;
  }
}
