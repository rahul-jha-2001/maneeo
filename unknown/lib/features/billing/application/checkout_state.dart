import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';

enum CheckoutStatus {
  closed,
  selectingMethod,
  cashEditing,
  upiWaiting,
  creditEditing,
  submitting,
  paidSuccess,
  creditSuccess,
  recoverableFailure,

  /// Terminal: checkout was refused for lack of stock. The draft is intact.
  stockShortage,
}

class CheckoutState {
  const CheckoutState({
    this.status = CheckoutStatus.closed,
    this.bill,
    this.paymentProfile,
    this.isProfileLoading = false,
    this.errorMessage,
    // Cash
    this.cashTenderedPaise = 0,
    this.cashInput = '',
    // UPI
    this.upiReference = '',
    this.upiPayload = '',
    // Credit
    this.creditPhone = '',
    this.creditName = '',
    this.creditDueDate,
    this.creditNote = '',
    this.isCustomerLookupInProgress = false,
    this.matchedCustomer,
    // Success result
    this.completedBill,
    this.completedMethod,
    // Stock shortage result
    this.stockShortage,
    this.shortageBillId,
  });

  final CheckoutStatus status;
  final Bill? bill;
  final StorePaymentProfile? paymentProfile;
  final bool isProfileLoading;
  final String? errorMessage;

  // Cash state
  final int cashTenderedPaise;
  final String cashInput;

  // UPI state
  final String upiReference;
  final String upiPayload;

  // Credit state
  final String creditPhone;
  final String creditName;
  final DateTime? creditDueDate;
  final String creditNote;
  final bool isCustomerLookupInProgress;
  final Customer? matchedCustomer;

  // Completed result
  final Bill? completedBill;
  final String? completedMethod;

  // Shortage result: which bill was refused and for which product.
  final StockShortage? stockShortage;
  final String? shortageBillId;

  bool get isOpen => status != CheckoutStatus.closed;
  bool get isSubmitting => status == CheckoutStatus.submitting;

  int get changeDuePaise {
    if (bill == null) return 0;
    if (cashTenderedPaise >= bill!.totalPaise) {
      return cashTenderedPaise - bill!.totalPaise;
    }
    return 0;
  }

  bool get isCashValid {
    if (bill == null) return false;
    return cashTenderedPaise >= bill!.totalPaise;
  }

  bool get isCreditValid {
    final cleanPhone = creditPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.length < 10) return false;
    if (creditName.trim().isEmpty) return false;
    if (creditDueDate != null) {
      final now = DateTime.now().toUtc();
      final todayUtc = DateTime.utc(now.year, now.month, now.day);
      final dueUtc = DateTime.utc(
        creditDueDate!.year,
        creditDueDate!.month,
        creditDueDate!.day,
      );
      if (dueUtc.isBefore(todayUtc)) return false;
    }
    return true;
  }

  CheckoutState copyWith({
    CheckoutStatus? status,
    Bill? Function()? bill,
    StorePaymentProfile? Function()? paymentProfile,
    bool? isProfileLoading,
    String? Function()? errorMessage,
    int? cashTenderedPaise,
    String? cashInput,
    String? upiReference,
    String? upiPayload,
    String? creditPhone,
    String? creditName,
    DateTime? Function()? creditDueDate,
    String? creditNote,
    bool? isCustomerLookupInProgress,
    Customer? Function()? matchedCustomer,
    Bill? Function()? completedBill,
    String? Function()? completedMethod,
    StockShortage? Function()? stockShortage,
    String? Function()? shortageBillId,
  }) {
    return CheckoutState(
      status: status ?? this.status,
      bill: bill != null ? bill() : this.bill,
      paymentProfile: paymentProfile != null
          ? paymentProfile()
          : this.paymentProfile,
      isProfileLoading: isProfileLoading ?? this.isProfileLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      cashTenderedPaise: cashTenderedPaise ?? this.cashTenderedPaise,
      cashInput: cashInput ?? this.cashInput,
      upiReference: upiReference ?? this.upiReference,
      upiPayload: upiPayload ?? this.upiPayload,
      creditPhone: creditPhone ?? this.creditPhone,
      creditName: creditName ?? this.creditName,
      creditDueDate: creditDueDate != null
          ? creditDueDate()
          : this.creditDueDate,
      creditNote: creditNote ?? this.creditNote,
      isCustomerLookupInProgress:
          isCustomerLookupInProgress ?? this.isCustomerLookupInProgress,
      matchedCustomer: matchedCustomer != null
          ? matchedCustomer()
          : this.matchedCustomer,
      completedBill: completedBill != null
          ? completedBill()
          : this.completedBill,
      completedMethod: completedMethod != null
          ? completedMethod()
          : this.completedMethod,
      stockShortage: stockShortage != null
          ? stockShortage()
          : this.stockShortage,
      shortageBillId: shortageBillId != null
          ? shortageBillId()
          : this.shortageBillId,
    );
  }
}

/// A checkout shortage bound to the bill it was reported for.
final class BillStockShortage {
  const BillStockShortage({required this.billId, required this.shortage});

  final String billId;
  final StockShortage shortage;
}
