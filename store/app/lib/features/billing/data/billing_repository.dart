import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:uuid/uuid.dart';

abstract interface class BillingRepository {
  Future<BillPage> listDrafts({int limit = 50, String? cursor});

  /// Streams the locally persisted draft projections, newest first.
  ///
  /// Implemented by repositories backed by the device working store. The
  /// fallback extension returns an empty stream for remote-only repositories so
  /// callers can always request a watch without a capability check.
  Stream<List<Bill>> watchDrafts();

  /// Streams one locally persisted draft, or `null` once it is gone.
  Stream<Bill?> watchDraft(String billId);

  /// Newest-first bill history, optionally narrowed by [query]. Drafts, completed
  /// and cancelled bills all appear unless [BillHistoryQuery.status] narrows them.
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  });

  Future<Bill?> getById(String billId);

  Future<Bill> createDraft({required String idempotencyKey});

  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  });

  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  });

  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  });

  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  });

  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  });

  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  });
}

/// Optional capability of a remote billing adapter: it can complete a checkout
/// while carrying the draft-sync guard headers (`X-Device-ID`,
/// `X-Draft-Sequence`).
///
/// The local-first repository uses this so the server can refuse a checkout
/// against unsynchronized local work with `409 draft_not_synchronized`.
abstract interface class DraftOwnedCheckoutRepository
    implements BillingRepository {
  Future<Bill> checkoutOwnedDraft({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
    required String? deviceId,
    required int? draftSequence,
  });
}

/// Default draft-watch behaviour for repositories that are not backed by the
/// device working store (remote-only adapters and test fakes).
///
/// The device-backed repositories override these with real Drift streams.
mixin BillingRepositoryDraftWatch {
  Stream<List<Bill>> watchDrafts() => const Stream<List<Bill>>.empty();

  Stream<Bill?> watchDraft(String billId) => Stream<Bill?>.value(null);
}

final class DriftBillingRepository implements BillingRepository {
  DriftBillingRepository(
    this._database, {
    Uuid? uuid,
    DateTime Function()? now,
    this.storeId = '',
    this.stockPolicy = StockPolicy.warn,
  }) : _uuid = uuid ?? const Uuid(),
       _now = now ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _now;

  /// The store every row this repository writes is stamped with. Empty for the
  /// legacy remote-mirror tests that predate store scoping.
  final String storeId;

  /// Store policy applied to local checkout stock checks.
  final StockPolicy stockPolicy;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    final offset = cursor != null ? (int.tryParse(cursor) ?? 0) : 0;
    final statement = _database.select(_database.bills)
      ..where((table) => table.status.equals(BillStatus.draft.name))
      ..orderBy([
        (table) => OrderingTerm.desc(table.updatedAt),
        (table) => OrderingTerm.desc(table.number),
      ])
      ..limit(limit + 1, offset: offset);

    final rows = await statement.get();
    final hasNext = rows.length > limit;
    final pageRows = hasNext ? rows.take(limit).toList() : rows;

    final bills = await Future.wait(pageRows.map(_loadBill));
    final nextCursor = hasNext ? '${offset + limit}' : null;

    return BillPage(items: bills, nextCursor: nextCursor);
  }

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async {
    final statement = _database.select(_database.bills)
      ..orderBy([(table) => OrderingTerm.desc(table.number)]);

    final status = query.status?.trim();
    if (status != null && status.isNotEmpty) {
      statement.where((table) => table.status.equals(status));
    }

    final rows = await statement.get();
    final limit = query.limit;
    final cursorNumber = query.cursor != null
        ? int.tryParse(query.cursor!)
        : null;
    final search = query.search?.trim();

    final matches = <Bill>[];
    for (final row in rows) {
      final rowNumber = row.number;
      if (cursorNumber != null &&
          rowNumber != null &&
          rowNumber >= cursorNumber) {
        continue;
      }
      final bill = await _loadBill(row);
      if (!_matchesHistoryQuery(bill, query, search)) {
        continue;
      }
      matches.add(bill);
      if (matches.length > limit) {
        break;
      }
    }

    final hasNext = matches.length > limit;
    final pageItems = hasNext ? matches.sublist(0, limit) : matches;
    final nextCursor = hasNext ? '${pageItems.last.number}' : null;
    return BillPage(items: pageItems, nextCursor: nextCursor);
  }

  bool _matchesHistoryQuery(Bill bill, BillHistoryQuery query, String? search) {
    final settlement = bill.settlement;
    if (query.method != null && settlement?.method != query.method) {
      return false;
    }
    if (query.settlementStatus != null &&
        settlement?.status != query.settlementStatus) {
      return false;
    }

    final customerId = query.customerId?.trim();
    if (customerId != null &&
        customerId.isNotEmpty &&
        settlement?.customerId != customerId) {
      return false;
    }

    if (query.dateFrom != null || query.dateTo != null) {
      final created = bill.createdAt.toUtc();
      if (query.dateFrom != null &&
          created.isBefore(_startOfLocalDay(query.dateFrom!))) {
        return false;
      }
      if (query.dateTo != null &&
          !created.isBefore(
            _startOfLocalDay(query.dateTo!).add(const Duration(days: 1)),
          )) {
        return false;
      }
    }

    if (search != null && search.isNotEmpty) {
      return _matchesSearch(bill, search);
    }
    return true;
  }

  /// Mirrors the backend: a digits-only term matches an exact bill number and/or
  /// a customer phone; any other text matches the customer display name (and a
  /// phone when it also contains digits).
  bool _matchesSearch(Bill bill, String search) {
    final digitsOnly = RegExp(r'^\d+$').hasMatch(search);
    if (digitsOnly) {
      final number = int.tryParse(search);
      if (number != null && bill.number == number) {
        return true;
      }
    }
    final digits = search.replaceAll(RegExp(r'\D'), '');
    final phone = bill.customer?.phoneNumber;
    if (phone != null && digits.isNotEmpty && phone.contains(digits)) {
      return true;
    }
    if (!digitsOnly) {
      final name = bill.customer?.displayName.toLowerCase();
      if (name != null && name.contains(search.toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  DateTime _startOfLocalDay(DateTime date) =>
      DateTime(date.year, date.month, date.day).toUtc();

  @override
  Stream<List<Bill>> watchDrafts() {
    final statement = _database.select(_database.bills)
      ..where((table) => table.status.equals(BillStatus.draft.name))
      ..orderBy([
        (table) => OrderingTerm.desc(table.updatedAt),
        (table) => OrderingTerm.desc(table.number),
      ]);
    return statement.watch().asyncMap(
      (rows) => Future.wait(rows.map(_loadBill)),
    );
  }

  @override
  Stream<Bill?> watchDraft(String billId) {
    final statement = _database.select(_database.bills)
      ..where((table) => table.id.equals(billId));
    return statement.watchSingleOrNull().asyncMap(
      (row) async => row == null ? null : await _loadBill(row),
    );
  }

  @override
  Future<Bill?> getById(String billId) async {
    final row = await (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(billId))).getSingleOrNull();
    return row == null ? null : _loadBill(row);
  }

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    final id = _uuid.v4();
    await _database.transaction(() async {
      final maximum = _database.bills.number.max();
      final maxRow = await (_database.selectOnly(
        _database.bills,
      )..addColumns([maximum])).getSingle();
      final nextNumber = (maxRow.read(maximum) ?? 0) + 1;
      final timestamp = _now();
      await _database
          .into(_database.bills)
          .insert(
            BillsCompanion.insert(
              id: id,
              storeId: Value(storeId),
              number: Value(nextNumber),
              status: BillStatus.draft.name,
              serverVersion: const Value(1),
              projectedServerVersion: const Value(1),
              displayName: const Value(null),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
    });
    return (await getById(id))!;
  }

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) async {
    await _database.transaction(() async {
      final bill = await _requireDraft(billId, expectedVersion: billVersion);
      final trimmed = displayName?.trim();
      final nameToSet = trimmed != null && trimmed.isNotEmpty ? trimmed : null;
      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          displayName: Value(nameToSet),
          serverVersion: Value(bill.serverVersion + 1),
          projectedServerVersion: Value(bill.serverVersion + 1),
          updatedAt: Value(_now()),
        ),
      );
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    if (input.baseQuantity <= 0) {
      throw const ValidationException('Bill quantity must be positive');
    }
    await _database.transaction(() async {
      final bill = await _requireDraft(
        input.billId,
        expectedVersion: billVersion,
      );
      final productRow = await (_database.select(
        _database.products,
      )..where((table) => table.id.equals(input.product.id))).getSingleOrNull();
      if (productRow != null && !productRow.isActive) {
        throw const ProductInactiveException();
      }
      final existingLine =
          await (_database.select(_database.billLines)..where(
                (table) =>
                    table.billId.equals(input.billId) &
                    table.sellingOptionId.equals(input.sellingOption.id),
              ))
              .getSingleOrNull();

      final timestamp = _now();
      if (existingLine == null) {
        final lineTotal =
            (input.baseQuantity * input.sellingOption.pricePaise) ~/
            input.sellingOption.pricedBaseQuantity;
        await _database
            .into(_database.billLines)
            .insert(
              BillLinesCompanion.insert(
                id: _uuid.v4(),
                storeId: Value(storeId),
                billId: input.billId,
                productId: input.product.id,
                productName: input.product.name,
                sellingOptionId: input.sellingOption.id,
                sellingOptionLabel: input.sellingOption.label,
                baseUnitsPerInputUnit:
                    input.sellingOption.baseUnitsPerInputUnit,
                baseQuantity: input.baseQuantity,
                unitPricePaise: input.sellingOption.pricePaise,
                pricedBaseQuantity: input.sellingOption.pricedBaseQuantity,
                lineTotalPaise: lineTotal,
                createdAt: timestamp,
                sellingOptionKind: Value(input.sellingOption.kind.name),
                productBaseUnit: Value(input.product.baseUnit.name),
              ),
            );
      } else {
        final updatedQuantity = existingLine.baseQuantity + input.baseQuantity;
        final updatedTotal =
            (updatedQuantity * existingLine.unitPricePaise) ~/
            existingLine.pricedBaseQuantity;
        await (_database.update(
          _database.billLines,
        )..where((table) => table.id.equals(existingLine.id))).write(
          BillLinesCompanion(
            baseQuantity: Value(updatedQuantity),
            lineTotalPaise: Value(updatedTotal),
          ),
        );
      }

      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(input.billId))).write(
        BillsCompanion(
          serverVersion: Value(bill.serverVersion + 1),
          projectedServerVersion: Value(bill.serverVersion + 1),
          updatedAt: Value(timestamp),
        ),
      );
    });
    return (await getById(input.billId))!;
  }

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async {
    await _database.transaction(() async {
      final bill = await _requireDraft(billId, expectedVersion: billVersion);
      final line =
          await (_database.select(_database.billLines)..where(
                (table) =>
                    table.id.equals(lineId) & table.billId.equals(billId),
              ))
              .getSingleOrNull();
      if (line == null) {
        throw const NotFoundException('Line not found');
      }

      final timestamp = _now();
      if (baseQuantity <= 0) {
        if (sellingOptionId != null) {
          throw const ValidationException(
            'A line cannot be deleted and re-optioned in one update',
            code: 'invalid_bill_line_update',
          );
        }
        await (_database.delete(
          _database.billLines,
        )..where((table) => table.id.equals(lineId))).go();
      } else if (sellingOptionId == null ||
          sellingOptionId == line.sellingOptionId) {
        final updatedTotal =
            (baseQuantity * line.unitPricePaise) ~/ line.pricedBaseQuantity;
        await (_database.update(
          _database.billLines,
        )..where((table) => table.id.equals(lineId))).write(
          BillLinesCompanion(
            baseQuantity: Value(baseQuantity),
            lineTotalPaise: Value(updatedTotal),
          ),
        );
      } else {
        final target =
            await (_database.select(_database.sellingOptions)
                  ..where((table) => table.id.equals(sellingOptionId)))
                .getSingleOrNull();
        if (target == null) {
          throw const NotFoundException('Selling option not found');
        }
        if (target.productId != line.productId) {
          throw const ValidationException(
            'Selling option does not belong to this line\'s product',
            code: 'invalid_selling_option',
          );
        }
        if (!target.isActive) {
          throw const SellingOptionInactiveException();
        }
        final owner = await (_database.select(
          _database.products,
        )..where((table) => table.id.equals(target.productId))).getSingle();
        if (!owner.isActive) {
          throw const ProductInactiveException();
        }
        if (target.kind == SellingOptionKind.fixed.name &&
            baseQuantity % target.baseUnitsPerInputUnit != 0) {
          throw const InvalidFixedQuantityException();
        }

        final mergeInto =
            await (_database.select(_database.billLines)..where(
                  (table) =>
                      table.billId.equals(billId) &
                      table.sellingOptionId.equals(target.id) &
                      table.id.equals(lineId).not(),
                ))
                .getSingleOrNull();
        if (mergeInto != null) {
          final merged = mergeInto.baseQuantity + baseQuantity;
          await (_database.update(
            _database.billLines,
          )..where((table) => table.id.equals(mergeInto.id))).write(
            BillLinesCompanion(
              baseQuantity: Value(merged),
              lineTotalPaise: Value(
                priceForBaseQuantity(
                  baseQuantity: merged,
                  pricePaise: mergeInto.unitPricePaise,
                  pricedBaseQuantity: mergeInto.pricedBaseQuantity,
                ),
              ),
            ),
          );
          await (_database.delete(
            _database.billLines,
          )..where((table) => table.id.equals(lineId))).go();
        } else {
          await (_database.update(
            _database.billLines,
          )..where((table) => table.id.equals(lineId))).write(
            BillLinesCompanion(
              sellingOptionId: Value(target.id),
              sellingOptionLabel: Value(target.label),
              sellingOptionKind: Value(target.kind),
              baseUnitsPerInputUnit: Value(target.baseUnitsPerInputUnit),
              unitPricePaise: Value(target.pricePaise),
              pricedBaseQuantity: Value(target.pricedBaseQuantity),
              baseQuantity: Value(baseQuantity),
              lineTotalPaise: Value(
                priceForBaseQuantity(
                  baseQuantity: baseQuantity,
                  pricePaise: target.pricePaise,
                  pricedBaseQuantity: target.pricedBaseQuantity,
                ),
              ),
            ),
          );
        }
      }

      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          serverVersion: Value(bill.serverVersion + 1),
          projectedServerVersion: Value(bill.serverVersion + 1),
          updatedAt: Value(timestamp),
        ),
      );
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) async {
    await _database.transaction(() async {
      final bill = await _requireDraft(billId, expectedVersion: billVersion);
      final line =
          await (_database.select(_database.billLines)..where(
                (table) =>
                    table.id.equals(lineId) & table.billId.equals(billId),
              ))
              .getSingleOrNull();
      if (line == null) {
        throw const NotFoundException('Line not found');
      }

      await (_database.delete(
        _database.billLines,
      )..where((table) => table.id.equals(lineId))).go();

      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          serverVersion: Value(bill.serverVersion + 1),
          projectedServerVersion: Value(bill.serverVersion + 1),
          updatedAt: Value(_now()),
        ),
      );
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) async {
    await _database.transaction(() async {
      final bill = await _requireDraft(billId, expectedVersion: billVersion);
      final timestamp = _now();
      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          status: Value(BillStatus.cancelled.name),
          serverVersion: Value(bill.serverVersion + 1),
          projectedServerVersion: Value(bill.serverVersion + 1),
          updatedAt: Value(timestamp),
        ),
      );
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    await _database.transaction(() async {
      final bill = await _requireDraft(billId, expectedVersion: billVersion);
      final lines = await (_database.select(
        _database.billLines,
      )..where((table) => table.billId.equals(billId))).get();
      if (lines.isEmpty) {
        throw const EmptyBillException();
      }

      final totalPaise = lines.fold<int>(
        0,
        (sum, line) => sum + line.lineTotalPaise,
      );

      Customer? customer;
      CustomerInput? customerInput;
      final SettlementMethod method;
      final SettlementStatus status;
      final int amountTenderedPaise;
      final int changeDuePaise;
      String? upiConfirmation;
      String? upiReference;
      DateTime? creditDueDate;
      String? note;

      switch (request) {
        case CashCheckoutRequest cash:
          method = SettlementMethod.cash;
          if (cash.amountTenderedPaise < totalPaise) {
            throw const CashReceivedTooLowException();
          }
          amountTenderedPaise = cash.amountTenderedPaise;
          changeDuePaise = cash.amountTenderedPaise - totalPaise;
          status = SettlementStatus.paid;
          customerInput = cash.customer;

        case UpiCheckoutRequest upi:
          method = SettlementMethod.upi;
          final profileRow = await (_database.select(
            _database.storePaymentProfiles,
          )..where((table) => table.storeId.equals(storeId))).getSingleOrNull();

          if (profileRow == null ||
              profileRow.upiVpa == null ||
              profileRow.upiVpa!.trim().isEmpty ||
              profileRow.upiPayeeName == null ||
              profileRow.upiPayeeName!.trim().isEmpty) {
            throw const UpiNotConfiguredException();
          }

          final trimmedRef = upi.upiReference.trim();
          if (trimmedRef.isEmpty) {
            throw const ValidationException('UPI reference cannot be blank');
          }

          upiReference = trimmedRef;
          upiConfirmation = 'manual';
          amountTenderedPaise = totalPaise;
          changeDuePaise = 0;
          status = SettlementStatus.paid;
          customerInput = upi.customer;

        case CreditCheckoutRequest credit:
          method = SettlementMethod.credit;
          customerInput = credit.customer;
          if (credit.creditDueDate != null) {
            final now = _now();
            final today = DateTime.utc(now.year, now.month, now.day);
            final dueDate = DateTime.utc(
              credit.creditDueDate!.year,
              credit.creditDueDate!.month,
              credit.creditDueDate!.day,
            );
            if (dueDate.isBefore(today)) {
              throw const InvalidCreditDueDateException();
            }
            creditDueDate = dueDate;
          }
          note = credit.note?.trim();
          amountTenderedPaise = 0;
          changeDuePaise = 0;
          status = SettlementStatus.outstanding;
      }

      if (customerInput != null) {
        final custRepo = DriftCustomerRepository(_database);
        customer = await custRepo.upsertForCheckout(
          id: _uuid.v4(),
          phoneNumber: customerInput.normalizedPhoneNumber,
          displayName: customerInput.trimmedDisplayName,
          now: _now(),
          storeId: storeId,
        );
      }

      final requiredByProduct = <String, int>{};
      for (final line in lines) {
        requiredByProduct.update(
          line.productId,
          (quantity) => quantity + line.baseQuantity,
          ifAbsent: () => line.baseQuantity,
        );
      }

      final productRows = <String, ProductRow>{};
      for (final entry in requiredByProduct.entries) {
        final product = await (_database.select(
          _database.products,
        )..where((table) => table.id.equals(entry.key))).getSingleOrNull();
        if (product == null) {
          throw const NotFoundException('A billed product no longer exists');
        }
        if (stockPolicy == StockPolicy.block &&
            product.stockBaseQuantity < entry.value) {
          throw InsufficientStockException(
            'Insufficient stock for ${product.name}',
            shortage: StockShortage(
              productId: product.id,
              availableBaseQuantity: product.stockBaseQuantity,
              requiredBaseQuantity: entry.value,
            ),
          );
        }
        productRows[entry.key] = product;
      }

      final timestamp = _now();
      for (final entry in requiredByProduct.entries) {
        final product = productRows[entry.key]!;
        await (_database.update(
          _database.products,
        )..where((table) => table.id.equals(product.id))).write(
          ProductsCompanion(
            stockBaseQuantity: Value(product.stockBaseQuantity - entry.value),
            updatedAt: Value(timestamp),
          ),
        );
        await _database
            .into(_database.stockTransactions)
            .insert(
              StockTransactionsCompanion.insert(
                id: _uuid.v4(),
                productId: product.id,
                deltaBaseQuantity: -entry.value,
                type: StockTransactionType.sale.name,
                reason: Value('Bill #${bill.number}'),
                createdAt: timestamp,
              ),
            );
      }

      await _database
          .into(_database.billSettlements)
          .insert(
            BillSettlementsCompanion.insert(
              id: _uuid.v4(),
              storeId: Value(storeId),
              billId: bill.id,
              method: method.value,
              status: status.value,
              amountDuePaise: totalPaise,
              amountTenderedPaise: amountTenderedPaise,
              changeDuePaise: changeDuePaise,
              recordedByUserId: 'local-user',
              createdAt: timestamp,
              customerId: Value(customer?.id),
              upiConfirmation: Value(upiConfirmation),
              upiReference: Value(upiReference),
              creditDueDate: Value(creditDueDate),
              note: Value(note),
            ),
          );

      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          status: Value(BillStatus.completed.name),
          serverVersion: Value(bill.serverVersion + 1),
          projectedServerVersion: Value(bill.serverVersion + 1),
          updatedAt: Value(timestamp),
          completedAt: Value(timestamp),
        ),
      );
    });

    return (await getById(billId))!;
  }

  Future<BillRow> _requireDraft(String billId, {int? expectedVersion}) async {
    final bill = await (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(billId))).getSingleOrNull();
    if (bill == null) {
      throw const NotFoundException('Bill not found');
    }
    if (bill.status != BillStatus.draft.name) {
      throw const BillNotDraftException();
    }
    if (expectedVersion != null && bill.serverVersion != expectedVersion) {
      throw const VersionConflictException();
    }
    return bill;
  }

  Future<Bill> _loadBill(BillRow row) => loadBillFromDrift(_database, row);
}

/// Maps one persisted [BillRow] (and its lines, settlement, and customer) to the
/// domain [Bill], including all local draft synchronization metadata.
///
/// Shared by the Drift mirror repository and the local-first repository so both
/// observe exactly the same aggregate.
Future<Bill> loadBillFromDrift(AppDatabase database, BillRow row) async {
  final lineRows =
      await (database.select(database.billLines)
            ..where((table) => table.billId.equals(row.id))
            ..orderBy([(table) => OrderingTerm.asc(table.createdAt)]))
          .get();

  final settlementRow = await (database.select(
    database.billSettlements,
  )..where((table) => table.billId.equals(row.id))).getSingleOrNull();

  Customer? customer;
  BillSettlement? settlement;

  if (settlementRow != null) {
    if (settlementRow.customerId != null) {
      final custRow =
          await (database.select(database.customers)
                ..where((table) => table.id.equals(settlementRow.customerId!)))
              .getSingleOrNull();
      if (custRow != null) {
        customer = Customer(
          id: custRow.id,
          phoneNumber: custRow.phoneNumber,
          displayName: custRow.displayName,
        );
      }
    }

    settlement = BillSettlement(
      id: settlementRow.id,
      method: SettlementMethod.fromString(settlementRow.method),
      status: SettlementStatus.fromString(settlementRow.status),
      amountDuePaise: settlementRow.amountDuePaise,
      amountTenderedPaise: settlementRow.amountTenderedPaise,
      changeDuePaise: settlementRow.changeDuePaise,
      recordedByUserId: settlementRow.recordedByUserId,
      createdAt: settlementRow.createdAt.toUtc(),
      customerId: settlementRow.customerId,
      upiConfirmation: settlementRow.upiConfirmation,
      upiReference: settlementRow.upiReference,
      creditDueDate: settlementRow.creditDueDate?.toUtc(),
      note: settlementRow.note,
    );
  }

  return Bill(
    id: row.id,
    // Unsynced drafts carry no server number; the local ordinal labels them.
    number: row.number,
    localOrdinal: row.localOrdinal,
    status: BillStatus.values.byName(row.status),
    lines: lineRows.map(billLineFromRow).toList(growable: false),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
    completedAt: row.completedAt?.toUtc(),
    serverVersion: row.serverVersion,
    projectedServerVersion: row.projectedServerVersion,
    creatorUserId: row.creatorUserId,
    ownerDeviceId: row.ownerDeviceId,
    lastDeviceSequence: row.lastDeviceSequence,
    syncState: DraftSyncState.fromWire(row.syncState),
    syncErrorCode: row.syncErrorCode,
    displayName: row.displayName,
    customer: customer,
    settlement: settlement,
  );
}

BillLine billLineFromRow(BillLineRow row) {
  return BillLine(
    id: row.id,
    billId: row.billId,
    productId: row.productId,
    productName: row.productName,
    sellingOptionId: row.sellingOptionId,
    sellingOptionLabel: row.sellingOptionLabel,
    baseUnitsPerInputUnit: row.baseUnitsPerInputUnit,
    baseQuantity: row.baseQuantity,
    unitPricePaise: row.unitPricePaise,
    pricedBaseQuantity: row.pricedBaseQuantity,
    lineTotalPaise: row.lineTotalPaise,
    createdAt: row.createdAt.toUtc(),
    sellingOptionKind: SellingOptionKind.fromWire(row.sellingOptionKind),
    productBaseUnit: BaseUnit.fromWire(row.productBaseUnit),
  );
}
