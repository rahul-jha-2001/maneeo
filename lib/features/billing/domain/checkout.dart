import 'package:unknown/features/billing/domain/phone_number.dart';

final class CustomerInput {
  const CustomerInput({
    required this.phoneNumber,
    required this.displayName,
  });

  final String phoneNumber;
  final String displayName;

  String get normalizedPhoneNumber => normalizeIndianMobile(phoneNumber);
  String get trimmedDisplayName => displayName.trim();

  Map<String, dynamic> toJson() => {
        'phone_number': normalizedPhoneNumber,
        'display_name': trimmedDisplayName,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerInput &&
          runtimeType == other.runtimeType &&
          phoneNumber == other.phoneNumber &&
          displayName == other.displayName;

  @override
  int get hashCode => Object.hash(phoneNumber, displayName);
}

sealed class CheckoutRequest {
  const CheckoutRequest();

  Map<String, dynamic> toJson();
  String get canonicalIdentity;
}

final class CashCheckoutRequest extends CheckoutRequest {
  const CashCheckoutRequest({
    required this.amountTenderedPaise,
    this.customer,
  });

  final int amountTenderedPaise;
  final CustomerInput? customer;

  @override
  Map<String, dynamic> toJson() => {
        'method': 'cash',
        'amount_tendered_paise': amountTenderedPaise,
        if (customer != null) 'customer': customer!.toJson(),
      };

  @override
  String get canonicalIdentity =>
      'cash:$amountTenderedPaise:${customer != null ? customer!.normalizedPhoneNumber : ''}:${customer != null ? customer!.trimmedDisplayName : ''}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CashCheckoutRequest &&
          runtimeType == other.runtimeType &&
          amountTenderedPaise == other.amountTenderedPaise &&
          customer == other.customer;

  @override
  int get hashCode => Object.hash(amountTenderedPaise, customer);
}

final class UpiCheckoutRequest extends CheckoutRequest {
  const UpiCheckoutRequest({
    required this.upiReference,
    this.customer,
  });

  final String upiReference;
  final CustomerInput? customer;

  @override
  Map<String, dynamic> toJson() => {
        'method': 'upi',
        'upi_confirmation': 'manual',
        'upi_reference': upiReference.trim(),
        if (customer != null) 'customer': customer!.toJson(),
      };

  @override
  String get canonicalIdentity =>
      'upi:${upiReference.trim()}:${customer != null ? customer!.normalizedPhoneNumber : ''}:${customer != null ? customer!.trimmedDisplayName : ''}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UpiCheckoutRequest &&
          runtimeType == other.runtimeType &&
          upiReference == other.upiReference &&
          customer == other.customer;

  @override
  int get hashCode => Object.hash(upiReference, customer);
}

final class CreditCheckoutRequest extends CheckoutRequest {
  const CreditCheckoutRequest({
    required this.customer,
    this.creditDueDate,
    this.note,
  });

  final CustomerInput customer;
  final DateTime? creditDueDate;
  final String? note;

  String? get formattedCreditDueDate {
    if (creditDueDate == null) return null;
    final d = creditDueDate!;
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Map<String, dynamic> toJson() => {
        'method': 'credit',
        'customer': customer.toJson(),
        if (formattedCreditDueDate != null)
          'credit_due_date': formattedCreditDueDate,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };

  @override
  String get canonicalIdentity =>
      'credit:${customer.normalizedPhoneNumber}:${customer.trimmedDisplayName}:${formattedCreditDueDate ?? ''}:${note?.trim() ?? ''}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CreditCheckoutRequest &&
          runtimeType == other.runtimeType &&
          customer == other.customer &&
          creditDueDate == other.creditDueDate &&
          note == other.note;

  @override
  int get hashCode => Object.hash(customer, creditDueDate, note);
}
