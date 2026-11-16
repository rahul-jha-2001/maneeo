import 'package:flutter/widgets.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/l10n/app_localizations.dart';

String orderStatusLabel(BuildContext context, OrderStatus status) {
  final l10n = context.l10n;
  return switch (status) {
    OrderStatus.placed => l10n.ordersStatusPlaced,
    OrderStatus.accepted => l10n.ordersStatusAccepted,
    OrderStatus.declined => l10n.ordersStatusDeclined,
    OrderStatus.cancelled => l10n.ordersStatusCancelled,
    OrderStatus.packed => l10n.ordersStatusPacked,
    OrderStatus.outForDelivery => l10n.ordersStatusOutForDelivery,
    OrderStatus.readyForPickup => l10n.ordersStatusReadyForPickup,
    OrderStatus.completed => l10n.ordersStatusCompleted,
    OrderStatus.returned => l10n.ordersStatusReturned,
  };
}

String fulfilmentLabel(BuildContext context, String fulfilment) {
  final l10n = context.l10n;
  return fulfilment == 'delivery'
      ? l10n.ordersFulfilmentDelivery
      : l10n.ordersFulfilmentPickup;
}

/// How long ago an order was placed, e.g. "Just now", "12 min", "3 hrs", "2 days".
///
/// Takes [AppLocalizations] rather than a [BuildContext] so it stays a pure
/// function of its inputs.
String orderAge(AppLocalizations l10n, DateTime createdAt, DateTime now) {
  final age = now.difference(createdAt);
  if (age.inMinutes < 1) return l10n.ordersAgeNow;
  if (age.inHours < 1) return l10n.ordersAgeMinutes(age.inMinutes);
  if (age.inDays < 1) return l10n.ordersAgeHours(age.inHours);
  return l10n.ordersAgeDays(age.inDays);
}

/// The message for a failed order action; the server's pack refusals get
/// their own text, anything else the generic one.
String orderActionErrorText(AppLocalizations l10n, Object error) {
  if (error is AppException) {
    switch (error.code) {
      case 'nothing_packed':
        return l10n.ordersPackNothingPacked;
      case 'invalid_packed_quantity':
        return l10n.ordersPackInvalidQuantity;
    }
  }
  return l10n.ordersActionFailed;
}

/// An Indian mobile number as people read it aloud: "+919800000123" becomes
/// "98000 00123". Anything else is shown as it came.
String displayPhone(String phone) {
  final match = RegExp(r'^\+91([6-9]\d{9})$').firstMatch(phone.trim());
  if (match == null) return phone;
  final digits = match.group(1)!;
  return '${digits.substring(0, 5)} ${digits.substring(5)}';
}

/// The customer's name, or their formatted number when the shop has no name.
String orderCustomerLabel(OrderSummary order) =>
    order.customerName == order.customerPhone
    ? displayPhone(order.customerPhone)
    : order.customerName;
