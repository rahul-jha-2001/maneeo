import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';

enum BillStatus { draft, completed, cancelled }

enum SettlementMethod {
  cash,
  upi,
  credit;

  static SettlementMethod fromString(String value) {
    return switch (value) {
      'cash' => SettlementMethod.cash,
      'upi' => SettlementMethod.upi,
      'credit' => SettlementMethod.credit,
      _ => throw FormatException('Invalid settlement method: $value'),
    };
  }

  String get value => name;
}

enum SettlementStatus {
  paid,
  outstanding;

  static SettlementStatus fromString(String value) {
    return switch (value) {
      'paid' => SettlementStatus.paid,
      'outstanding' => SettlementStatus.outstanding,
      _ => throw FormatException('Invalid settlement status: $value'),
    };
  }

  String get value => name;
}

final class Customer {
  const Customer({
    required this.id,
    required this.phoneNumber,
    required this.displayName,
  });

  final String id;
  final String phoneNumber;
  final String displayName;

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'] as String,
      phoneNumber: json['phone_number'] as String,
      displayName: json['display_name'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'phone_number': phoneNumber,
    'display_name': displayName,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Customer &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          phoneNumber == other.phoneNumber &&
          displayName == other.displayName;

  @override
  int get hashCode => Object.hash(id, phoneNumber, displayName);
}

final class BillSettlement {
  const BillSettlement({
    required this.id,
    required this.method,
    required this.status,
    required this.amountDuePaise,
    required this.amountTenderedPaise,
    required this.changeDuePaise,
    required this.recordedByUserId,
    required this.createdAt,
    this.customerId,
    this.upiConfirmation,
    this.upiReference,
    this.creditDueDate,
    this.note,
  });

  final String id;
  final SettlementMethod method;
  final SettlementStatus status;
  final int amountDuePaise;
  final int amountTenderedPaise;
  final int changeDuePaise;
  final String recordedByUserId;
  final DateTime createdAt;
  final String? customerId;
  final String? upiConfirmation;
  final String? upiReference;
  final DateTime? creditDueDate;
  final String? note;

  factory BillSettlement.fromJson(Map<String, dynamic> json) {
    return BillSettlement(
      id: json['id'] as String,
      method: SettlementMethod.fromString(json['method'] as String),
      status: SettlementStatus.fromString(json['status'] as String),
      amountDuePaise: json['amount_due_paise'] as int,
      amountTenderedPaise: json['amount_tendered_paise'] as int,
      changeDuePaise: json['change_due_paise'] as int,
      recordedByUserId: json['recorded_by_user_id'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      customerId: json['customer_id'] as String?,
      upiConfirmation: json['upi_confirmation'] as String?,
      upiReference: json['upi_reference'] as String?,
      creditDueDate: json['credit_due_date'] != null
          ? DateTime.parse(json['credit_due_date'] as String)
          : null,
      note: json['note'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'method': method.value,
    'status': status.value,
    'amount_due_paise': amountDuePaise,
    'amount_tendered_paise': amountTenderedPaise,
    'change_due_paise': changeDuePaise,
    'recorded_by_user_id': recordedByUserId,
    'created_at': createdAt.toIso8601String(),
    if (customerId != null) 'customer_id': customerId,
    if (upiConfirmation != null) 'upi_confirmation': upiConfirmation,
    if (upiReference != null) 'upi_reference': upiReference,
    if (creditDueDate != null)
      'credit_due_date':
          '${creditDueDate!.year.toString().padLeft(4, '0')}-${creditDueDate!.month.toString().padLeft(2, '0')}-${creditDueDate!.day.toString().padLeft(2, '0')}',
    if (note != null) 'note': note,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BillSettlement &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          method == other.method &&
          status == other.status &&
          amountDuePaise == other.amountDuePaise &&
          amountTenderedPaise == other.amountTenderedPaise &&
          changeDuePaise == other.changeDuePaise &&
          recordedByUserId == other.recordedByUserId &&
          customerId == other.customerId &&
          upiConfirmation == other.upiConfirmation &&
          upiReference == other.upiReference &&
          creditDueDate == other.creditDueDate &&
          note == other.note;

  @override
  int get hashCode => Object.hash(
    id,
    method,
    status,
    amountDuePaise,
    amountTenderedPaise,
    changeDuePaise,
    recordedByUserId,
    customerId,
    upiConfirmation,
    upiReference,
    creditDueDate,
    note,
  );
}

final class BillPage {
  const BillPage({required this.items, this.nextCursor});
  final List<Bill> items;
  final String? nextCursor;
}

/// Typed read filters for the newest-first Bills workspace and a customer's
/// bill history. Only non-null values are serialized, so an unset filter never
/// becomes an empty query parameter.
final class BillHistoryQuery {
  const BillHistoryQuery({
    this.status,
    this.method,
    this.settlementStatus,
    this.customerId,
    this.search,
    this.dateFrom,
    this.dateTo,
    this.limit = 50,
    this.cursor,
  });

  /// Bill status (`draft`, `completed`, `cancelled`); omitted when null.
  final String? status;
  final SettlementMethod? method;
  final SettlementStatus? settlementStatus;
  final String? customerId;

  /// Exact bill number, customer name or phone digits.
  final String? search;

  /// Inclusive Asia/Kolkata calendar dates.
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final int limit;
  final String? cursor;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{'limit': limit.toString()};
    final statusValue = status?.trim();
    if (statusValue != null && statusValue.isNotEmpty) {
      params['status'] = statusValue;
    }
    if (method != null) {
      params['method'] = method!.value;
    }
    if (settlementStatus != null) {
      params['settlement_status'] = settlementStatus!.value;
    }
    final customer = customerId?.trim();
    if (customer != null && customer.isNotEmpty) {
      params['customer_id'] = customer;
    }
    final searchValue = search?.trim();
    if (searchValue != null && searchValue.isNotEmpty) {
      params['q'] = searchValue;
    }
    if (dateFrom != null) {
      params['date_from'] = _formatIsoDate(dateFrom!);
    }
    if (dateTo != null) {
      params['date_to'] = _formatIsoDate(dateTo!);
    }
    final cursorValue = cursor;
    if (cursorValue != null && cursorValue.isNotEmpty) {
      params['cursor'] = cursorValue;
    }
    return params;
  }
}

String _formatIsoDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

final class Bill {
  const Bill({
    required this.id,
    required this.number,
    required this.status,
    required this.lines,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    int? serverVersion,
    int? projectedServerVersion,
    this.localOrdinal,
    this.creatorUserId,
    this.ownerDeviceId,
    this.lastDeviceSequence,
    this.syncState = DraftSyncState.synced,
    this.syncErrorCode,
    this.displayName,
    this.customer,
    this.settlement,
    // Legacy constructor alias for `serverVersion`. Kept so existing callers
    // and tests that pass `version:` keep compiling while callers migrate.
    int? version,
  }) : serverVersion = serverVersion ?? version ?? 1,
       projectedServerVersion =
           projectedServerVersion ?? serverVersion ?? version ?? 1;

  final String id;

  /// The server-allocated human bill number, or `null` while the create
  /// operation is still unsynchronized. A `null` number is never sent to the
  /// backend; the local [localOrdinal] is only a device label.
  final int? number;

  final BillStatus status;
  final List<BillLine> lines;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;

  /// Device-local label ordinal (`New bill 3`). Never a store human number.
  final int? localOrdinal;

  /// The backend revision carried by the bill, monotonically advanced only by
  /// server acknowledgements.
  final int serverVersion;

  /// The revision expected after replaying every pending local operation.
  final int projectedServerVersion;

  /// The authenticated user who created and may edit this draft.
  final String? creatorUserId;

  /// The latest installation that wrote the draft, used for sync coordination.
  final String? ownerDeviceId;

  /// The latest device sequence the server has accepted for this draft.
  final int? lastDeviceSequence;

  /// The local draft lifecycle state.
  final DraftSyncState syncState;

  /// A stable machine code for a rejected/conflicted draft, when present.
  final String? syncErrorCode;

  final String? displayName;
  final Customer? customer;
  final BillSettlement? settlement;

  /// Compatibility alias: draft commands concurrency base equals the version
  /// expected after replaying their own pending operations.
  int get version => projectedServerVersion;

  /// True once a server number has been allocated for this bill.
  bool get hasServerNumber => number != null;

  /// The centralized user-facing label: display name, then server number, then
  /// device-local ordinal.
  String get numberLabel {
    if (number != null) return 'Bill #$number';
    if (localOrdinal != null) return 'New bill $localOrdinal';
    return 'Draft';
  }

  int get totalPaise =>
      lines.fold(0, (total, line) => total + line.lineTotalPaise);

  Bill copyWith({
    String? id,
    int? number,
    BillStatus? status,
    List<BillLine>? lines,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    int? version,
    int? serverVersion,
    int? projectedServerVersion,
    int? localOrdinal,
    String? Function()? creatorUserId,
    String? Function()? ownerDeviceId,
    int? Function()? lastDeviceSequence,
    DraftSyncState? syncState,
    String? Function()? syncErrorCode,
    String? displayName,
    Customer? customer,
    BillSettlement? settlement,
  }) {
    final resolvedServer = serverVersion ?? version ?? this.serverVersion;
    return Bill(
      id: id ?? this.id,
      number: number ?? this.number,
      status: status ?? this.status,
      lines: lines ?? this.lines,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      serverVersion: resolvedServer,
      projectedServerVersion:
          projectedServerVersion ?? version ?? this.projectedServerVersion,
      localOrdinal: localOrdinal ?? this.localOrdinal,
      creatorUserId: creatorUserId != null
          ? creatorUserId()
          : this.creatorUserId,
      ownerDeviceId: ownerDeviceId != null
          ? ownerDeviceId()
          : this.ownerDeviceId,
      lastDeviceSequence: lastDeviceSequence != null
          ? lastDeviceSequence()
          : this.lastDeviceSequence,
      syncState: syncState ?? this.syncState,
      syncErrorCode: syncErrorCode != null
          ? syncErrorCode()
          : this.syncErrorCode,
      displayName: displayName ?? this.displayName,
      customer: customer ?? this.customer,
      settlement: settlement ?? this.settlement,
    );
  }
}

final class BillLine {
  const BillLine({
    required this.id,
    required this.billId,
    required this.productId,
    required this.productName,
    required this.sellingOptionId,
    required this.sellingOptionLabel,
    required this.baseUnitsPerInputUnit,
    required this.baseQuantity,
    required this.unitPricePaise,
    required this.pricedBaseQuantity,
    required this.lineTotalPaise,
    required this.createdAt,
    required this.sellingOptionKind,
    required this.productBaseUnit,
  });

  final String id;
  final String billId;
  final String productId;
  final String productName;
  final String sellingOptionId;
  final String sellingOptionLabel;
  final int baseUnitsPerInputUnit;
  final int baseQuantity;
  final int unitPricePaise;
  final int pricedBaseQuantity;
  final int lineTotalPaise;
  final DateTime createdAt;
  final SellingOptionKind sellingOptionKind;
  final BaseUnit productBaseUnit;
}

final class AddBillLine {
  const AddBillLine({
    required this.billId,
    required this.product,
    required this.sellingOption,
    required this.baseQuantity,
  });

  final String billId;
  final Product product;
  final SellingOption sellingOption;
  final int baseQuantity;
}
