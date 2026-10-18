import 'dart:async';

import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/offline/data/draft_outbox_store.dart';
import 'package:unknown/features/offline/data/offline_session_store.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:uuid/uuid.dart';

const String _draftStatus = 'draft';

/// The Billing workspace's only draft boundary.
///
/// Creates, renames, edits, and cancels drafts in the atomic Drift
/// projection/outbox via [DraftOutboxStore]; reads drafts and their lines from
/// Drift. The remote adapter is used only for online-only work: checkout and
/// bill history. No local command performs an HTTP request.
class LocalFirstBillingRepository implements BillingRepository {
  LocalFirstBillingRepository(
    this._database,
    this._outbox,
    this._sessionStore,
    this._remote, {
    String? Function()? currentStoreId,
    String? Function()? currentFirebaseUid,
    Uuid? uuid,
  }) : _currentStoreId = currentStoreId ?? (() => null),
       _currentFirebaseUid = currentFirebaseUid ?? (() => null),
       _uuid = uuid ?? const Uuid();

  final AppDatabase _database;
  final DraftOutboxStore _outbox;
  final OfflineSessionStore _sessionStore;
  final BillingRepository _remote;
  final String? Function() _currentStoreId;
  final String? Function() _currentFirebaseUid;
  final Uuid _uuid;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    final offset = cursor != null ? (int.tryParse(cursor) ?? 0) : 0;
    final rows =
        await (_database.select(_database.bills)
              ..where((table) => table.status.equals(_draftStatus))
              ..orderBy([
                (table) => OrderingTerm.desc(table.updatedAt),
                (table) => OrderingTerm.desc(table.localOrdinal),
              ])
              ..limit(limit + 1, offset: offset))
            .get();
    final hasNext = rows.length > limit;
    final pageRows = hasNext ? rows.take(limit).toList() : rows;
    final bills = await Future.wait(
      pageRows.map((row) => loadBillFromDrift(_database, row)),
    );
    return BillPage(
      items: bills,
      nextCursor: hasNext ? '${offset + limit}' : null,
    );
  }

  @override
  Stream<List<Bill>> watchDrafts() {
    final statement = _database.select(_database.bills)
      ..where((table) => table.status.equals(_draftStatus))
      ..orderBy([
        (table) => OrderingTerm.desc(table.updatedAt),
        (table) => OrderingTerm.desc(table.localOrdinal),
      ]);
    return statement.watch().asyncMap(
      (rows) =>
          Future.wait(rows.map((row) => loadBillFromDrift(_database, row))),
    );
  }

  @override
  Stream<Bill?> watchDraft(String billId) {
    final statement = _database.select(_database.bills)
      ..where((table) => table.id.equals(billId));
    return statement.watchSingleOrNull().asyncMap(
      (row) async => row == null ? null : loadBillFromDrift(_database, row),
    );
  }

  @override
  Future<Bill?> getById(String billId) async {
    final row = await (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(billId))).getSingleOrNull();
    return row == null ? null : loadBillFromDrift(_database, row);
  }

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) {
    // Completed/cancelled history stays remote until completed-bill
    // synchronization is separately designed.
    return _remote.listBills(query: query);
  }

  @override
  Future<Bill> createDraft({required String idempotencyKey}) {
    final billId = _uuid.v4();
    return _apply(
      CreateDraftCommand(billId: billId, displayName: null),
      billId: billId,
    );
  }

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) {
    return _apply(
      RenameDraftCommand(billId: billId, displayName: displayName),
      billId: billId,
    );
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) {
    return _apply(
      AddLineCommand(
        billId: input.billId,
        lineId: _uuid.v4(),
        productId: input.product.id,
        sellingOptionId: input.sellingOption.id,
        baseQuantity: input.baseQuantity,
      ),
      billId: input.billId,
    );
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
    final line = await _lineRow(billId, lineId);
    if (line != null &&
        sellingOptionId != null &&
        sellingOptionId != line.sellingOptionId) {
      // A pack/option change is expressed as remove-then-add, both of which are
      // supported outbox operations. Each command is atomic on its own.
      await _apply(
        RemoveLineCommand(billId: billId, lineId: lineId),
        billId: billId,
      );
      return _apply(
        AddLineCommand(
          billId: billId,
          lineId: _uuid.v4(),
          productId: line.productId,
          sellingOptionId: sellingOptionId,
          baseQuantity: baseQuantity,
        ),
        billId: billId,
      );
    }
    return _apply(
      ChangeQuantityCommand(
        billId: billId,
        lineId: lineId,
        baseQuantity: baseQuantity,
      ),
      billId: billId,
    );
  }

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) {
    return _apply(
      RemoveLineCommand(billId: billId, lineId: lineId),
      billId: billId,
    );
  }

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) {
    return _apply(CancelDraftCommand(billId: billId), billId: billId);
  }

  /// Delegates checkout to the online adapter.
  ///
  /// The synchronization preflight lives in [CheckoutPreflight] and is invoked
  /// by [checkout]; this method only forwards the completed, synchronized
  /// command. It must never simulate a completed sale offline.
  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) {
    return _remote.checkout(
      billId: billId,
      billVersion: billVersion,
      request: request,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Bill> _apply(DraftCommand command, {required String billId}) async {
    final authorization = await _requireAuthorization();
    await _outbox.apply(command, authorization);
    final bill = await getById(billId);
    if (bill == null) {
      throw StateError('Draft "$billId" was not found after a local mutation.');
    }
    return bill;
  }

  Future<OfflineAuthorization> _requireAuthorization() async {
    final cached = await _sessionStore.read();
    if (cached == null) {
      throw const OfflineOperationException(
        'not_authorized',
        'No cached authorization for the selected store.',
      );
    }
    final storeId = _currentStoreId();
    if (storeId != null && storeId.isNotEmpty && cached.storeId != storeId) {
      throw const OfflineOperationException(
        'store_mismatch',
        'The cached authorization belongs to a different store.',
      );
    }
    final firebaseUid = _currentFirebaseUid();
    if (firebaseUid != null && cached.firebaseUid != firebaseUid) {
      throw const OfflineOperationException(
        'not_authorized',
        'The cached authorization belongs to a different account.',
      );
    }
    return cached;
  }

  Future<BillLineRow?> _lineRow(String billId, String lineId) {
    return (_database.select(_database.billLines)..where(
          (table) => table.id.equals(lineId) & table.billId.equals(billId),
        ))
        .getSingleOrNull();
  }
}
