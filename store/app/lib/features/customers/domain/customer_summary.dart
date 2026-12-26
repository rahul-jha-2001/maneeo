/// Credit-first customer read models for the Customers workspace.
///
/// A [CustomerSummary] carries the store-scoped credit aggregates the backend
/// returns for a customer: how much is outstanding, how much of that is
/// overdue, and the most recent purchase. Amounts are integer paise.
library;

/// Which slice of the customer directory to load.
enum CustomerCreditState {
  all('all'),
  hasCredit('has_credit'),
  overdue('overdue');

  const CustomerCreditState(this.wireValue);

  /// Backend `credit_state` value.
  final String wireValue;
}

/// Ordering for the customer directory.
enum CustomerSort {
  outstandingDesc('outstanding_desc'),
  recentPurchaseDesc('recent_purchase_desc'),
  createdAtDesc('created_at_desc'),
  nameAsc('name_asc');

  const CustomerSort(this.wireValue);

  /// Backend `sort` value.
  final String wireValue;
}

final class CustomerSummary {
  const CustomerSummary({
    required this.id,
    required this.phoneNumber,
    required this.displayName,
    required this.outstandingCreditPaise,
    required this.outstandingBillCount,
    required this.overdueCreditPaise,
    required this.overdueBillCount,
    this.lastPurchaseAt,
  });

  final String id;
  final String phoneNumber;
  final String displayName;

  /// Total unpaid credit across this customer's outstanding bills.
  final int outstandingCreditPaise;
  final int outstandingBillCount;

  /// The portion of [outstandingCreditPaise] whose due date has passed.
  final int overdueCreditPaise;
  final int overdueBillCount;

  /// Most recent completed purchase; null when the customer never bought.
  final DateTime? lastPurchaseAt;

  bool get hasCredit => outstandingCreditPaise > 0;
  bool get hasOverdue => overdueCreditPaise > 0;

  /// Outstanding credit that is not yet past its due date.
  int get upcomingCreditPaise {
    final remaining = outstandingCreditPaise - overdueCreditPaise;
    return remaining < 0 ? 0 : remaining;
  }

  int get upcomingBillCount {
    final remaining = outstandingBillCount - overdueBillCount;
    return remaining < 0 ? 0 : remaining;
  }

  factory CustomerSummary.fromJson(Map<String, dynamic> json) {
    final lastPurchase = json['last_purchase_at'];
    return CustomerSummary(
      id: json['id'] as String,
      phoneNumber: json['phone_number'] as String,
      displayName: json['display_name'] as String,
      outstandingCreditPaise: json['outstanding_credit_paise'] as int? ?? 0,
      outstandingBillCount: json['outstanding_bill_count'] as int? ?? 0,
      overdueCreditPaise: json['overdue_credit_paise'] as int? ?? 0,
      overdueBillCount: json['overdue_bill_count'] as int? ?? 0,
      lastPurchaseAt: lastPurchase == null
          ? null
          : DateTime.parse(lastPurchase as String).toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerSummary &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          phoneNumber == other.phoneNumber &&
          displayName == other.displayName &&
          outstandingCreditPaise == other.outstandingCreditPaise &&
          outstandingBillCount == other.outstandingBillCount &&
          overdueCreditPaise == other.overdueCreditPaise &&
          overdueBillCount == other.overdueBillCount &&
          lastPurchaseAt == other.lastPurchaseAt;

  @override
  int get hashCode => Object.hash(
    id,
    phoneNumber,
    displayName,
    outstandingCreditPaise,
    outstandingBillCount,
    overdueCreditPaise,
    overdueBillCount,
    lastPurchaseAt,
  );
}

/// Typed read filters for the customer directory. Only non-empty values are
/// serialized, so an unset filter never becomes a blank query parameter.
final class CustomerDirectoryQuery {
  const CustomerDirectoryQuery({
    this.q = '',
    this.creditState = CustomerCreditState.all,
    this.sort = CustomerSort.outstandingDesc,
    this.limit = 50,
    this.cursor,
  });

  /// Free text matched against display name and phone digits.
  final String q;
  final CustomerCreditState creditState;
  final CustomerSort sort;
  final int limit;
  final String? cursor;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{
      'limit': limit.toString(),
      'sort': sort.wireValue,
    };
    if (creditState != CustomerCreditState.all) {
      params['credit_state'] = creditState.wireValue;
    }
    final term = q.trim();
    if (term.isNotEmpty) {
      params['q'] = term;
    }
    final cursorValue = cursor;
    if (cursorValue != null && cursorValue.isNotEmpty) {
      params['cursor'] = cursorValue;
    }
    return params;
  }
}

/// One page of the customer directory plus the opaque cursor for the next page.
final class CustomerPage {
  const CustomerPage({required this.items, this.nextCursor});

  final List<CustomerSummary> items;
  final String? nextCursor;
}
