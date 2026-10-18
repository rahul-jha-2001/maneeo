import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

abstract interface class CustomerRepository {
  Future<Customer?> lookupByPhone(String e164Phone);

  /// Newest-first, credit-first directory of the active store's customers.
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query);

  /// Credit summary for one customer; throws [NotFoundException] when the
  /// customer is missing or belongs to another store.
  Future<CustomerSummary> getCustomerSummary(String customerId);
}

/// Local Drift fallback used by the offline repositories and tests. Credit
/// aggregates are computed from the local settlement ledger; the atomic
/// directory reads live on the backend.
final class DriftCustomerRepository implements CustomerRepository {
  DriftCustomerRepository(this._database);

  final AppDatabase _database;

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async {
    final row = await (_database.select(
      _database.customers,
    )..where((table) => table.phoneNumber.equals(e164Phone))).getSingleOrNull();
    if (row == null) return null;
    return Customer(
      id: row.id,
      phoneNumber: row.phoneNumber,
      displayName: row.displayName,
    );
  }

  @override
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query) async {
    final rows = await _database.select(_database.customers).get();
    final credit = await _creditByCustomer();

    final term = query.q.trim();
    final lowerTerm = term.toLowerCase();
    final digits = term.replaceAll(RegExp(r'\D'), '');

    var summaries = rows.map((row) => _summaryFrom(row, credit[row.id])).where((
      summary,
    ) {
      if (term.isEmpty) return true;
      if (summary.displayName.toLowerCase().contains(lowerTerm)) return true;
      return digits.isNotEmpty && summary.phoneNumber.contains(digits);
    }).toList();

    summaries = switch (query.creditState) {
      CustomerCreditState.all => summaries,
      CustomerCreditState.hasCredit =>
        summaries.where((summary) => summary.hasCredit).toList(),
      CustomerCreditState.overdue =>
        summaries.where((summary) => summary.hasOverdue).toList(),
    };

    summaries.sort(_comparatorFor(query.sort));

    final offset = int.tryParse(query.cursor ?? '') ?? 0;
    if (offset >= summaries.length) {
      return const CustomerPage(items: []);
    }
    final end = (offset + query.limit).clamp(0, summaries.length);
    final pageItems = summaries.sublist(offset, end);
    final nextCursor = end < summaries.length ? end.toString() : null;
    return CustomerPage(items: pageItems, nextCursor: nextCursor);
  }

  @override
  Future<CustomerSummary> getCustomerSummary(String customerId) async {
    final row = await (_database.select(
      _database.customers,
    )..where((table) => table.id.equals(customerId))).getSingleOrNull();
    if (row == null) {
      throw const NotFoundException('Customer not found');
    }
    final credit = (await _creditByCustomer())[customerId];
    return _summaryFrom(row, credit);
  }

  CustomerSummary _summaryFrom(CustomerRow row, _Credit? credit) {
    return CustomerSummary(
      id: row.id,
      phoneNumber: row.phoneNumber,
      displayName: row.displayName,
      outstandingCreditPaise: credit?.outstandingPaise ?? 0,
      outstandingBillCount: credit?.outstandingCount ?? 0,
      overdueCreditPaise: credit?.overduePaise ?? 0,
      overdueBillCount: credit?.overdueCount ?? 0,
      lastPurchaseAt: credit?.lastPurchaseAt,
    );
  }

  Future<Map<String, _Credit>> _creditByCustomer() async {
    final settlements =
        await (_database.select(_database.billSettlements)..where(
              (table) =>
                  table.method.equals('credit') &
                  table.status.equals('outstanding') &
                  table.customerId.isNotNull(),
            ))
            .get();
    if (settlements.isEmpty) return const {};

    final billRows = await _database.select(_database.bills).get();
    final billCreatedAt = {
      for (final bill in billRows) bill.id: bill.createdAt,
    };

    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final result = <String, _Credit>{};
    for (final settlement in settlements) {
      final customerId = settlement.customerId!;
      final current = result[customerId] ?? const _Credit();
      final dueDate = settlement.creditDueDate?.toUtc();
      final isOverdue = dueDate != null && dueDate.isBefore(todayUtc);
      final purchaseAt = billCreatedAt[settlement.billId]?.toUtc();
      result[customerId] = _Credit(
        outstandingPaise: current.outstandingPaise + settlement.amountDuePaise,
        outstandingCount: current.outstandingCount + 1,
        overduePaise:
            current.overduePaise + (isOverdue ? settlement.amountDuePaise : 0),
        overdueCount: current.overdueCount + (isOverdue ? 1 : 0),
        lastPurchaseAt: _latest(current.lastPurchaseAt, purchaseAt),
      );
    }
    return result;
  }

  DateTime? _latest(DateTime? a, DateTime? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  int Function(CustomerSummary, CustomerSummary) _comparatorFor(
    CustomerSort sort,
  ) {
    return switch (sort) {
      CustomerSort.outstandingDesc => (
        a,
        b,
      ) => b.outstandingCreditPaise.compareTo(a.outstandingCreditPaise),
      CustomerSort.recentPurchaseDesc => (a, b) => _compareNullableDesc(
        a.lastPurchaseAt,
        b.lastPurchaseAt,
      ),
      CustomerSort.createdAtDesc => (a, b) => b.id.compareTo(a.id),
      CustomerSort.nameAsc => (a, b) => a.displayName.toLowerCase().compareTo(
        b.displayName.toLowerCase(),
      ),
    };
  }

  int _compareNullableDesc(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return b.compareTo(a);
  }

  Future<Customer> upsertForCheckout({
    required String id,
    required String phoneNumber,
    required String displayName,
    required DateTime now,
    String storeId = '',
  }) async {
    final trimmedName = displayName.trim();
    final existing =
        await (_database.select(_database.customers)..where(
              (table) =>
                  table.phoneNumber.equals(phoneNumber) &
                  table.storeId.equals(storeId),
            ))
            .getSingleOrNull();
    if (existing == null) {
      await _database
          .into(_database.customers)
          .insert(
            CustomersCompanion.insert(
              id: id,
              storeId: Value(storeId),
              phoneNumber: phoneNumber,
              displayName: trimmedName,
              createdAt: now,
              updatedAt: now,
            ),
          );
      return Customer(
        id: id,
        phoneNumber: phoneNumber,
        displayName: trimmedName,
      );
    } else {
      await (_database.update(
        _database.customers,
      )..where((table) => table.id.equals(existing.id))).write(
        CustomersCompanion(
          displayName: Value(trimmedName),
          updatedAt: Value(now),
        ),
      );
      return Customer(
        id: existing.id,
        phoneNumber: phoneNumber,
        displayName: trimmedName,
      );
    }
  }
}

final class _Credit {
  const _Credit({
    this.outstandingPaise = 0,
    this.outstandingCount = 0,
    this.overduePaise = 0,
    this.overdueCount = 0,
    this.lastPurchaseAt,
  });

  final int outstandingPaise;
  final int outstandingCount;
  final int overduePaise;
  final int overdueCount;
  final DateTime? lastPurchaseAt;
}
