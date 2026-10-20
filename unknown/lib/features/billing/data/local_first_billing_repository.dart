import 'dart:async';

import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/offline/data/device_identity_store.dart';
import 'package:unknown/features/offline/data/draft_outbox_store.dart';
import 'package:unknown/features/offline/data/offline_session_store.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:uuid/uuid.dart';

const String _draftStatus = 'draft';
const String _syncedSyncState = 'synced';

/// Synchronizes one bill and reports whether it is safe to check out.
typedef CheckoutSynchronizer = Future<bool> Function(String billId);

/// Reports that a local draft mutation committed and its projection is ready.
///
/// The callback is advisory: it must not delay the mutation or change its
/// outcome. Provider wiring schedules non-blocking draft synchronization.
typedef LocalMutationCommitted = void Function(String billId);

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
    this._deviceIdentityStore,
    this._synchronizeForCheckout,
    this._onCheckoutCompleted,
    this._onLocalMutationCommitted,
    DateTime Function()? now,
    Uuid? uuid,
  }) : _currentStoreId = currentStoreId ?? (() => null),
       _currentFirebaseUid = currentFirebaseUid ?? (() => null),
       _now = now ?? (() => DateTime.now().toUtc()),
       _uuid = uuid ?? const Uuid();

  final AppDatabase _database;
  final DraftOutboxStore _outbox;
  final OfflineSessionStore _sessionStore;
  final BillingRepository _remote;
  final String? Function() _currentStoreId;
  final String? Function() _currentFirebaseUid;
  final DeviceIdentityStore? _deviceIdentityStore;

  /// Runs the checkout preflight draft synchronization, when wired.
  final CheckoutSynchronizer? _synchronizeForCheckout;

  /// Called after the server confirms a completed sale so the app can refresh
  /// the datasets a checkout affects (stock).
  final void Function()? _onCheckoutCompleted;

  /// Notifies the application that a local mutation committed locally, without
  /// waiting for any network work.
  final LocalMutationCommitted? _onLocalMutationCommitted;

  final DateTime Function() _now;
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
      // supported outbox operations. Each command is atomic on its own. Only the
      // final add signals a committed mutation so consumers see one replacement
      // rather than a transient empty line.
      await _apply(
        RemoveLineCommand(billId: billId, lineId: lineId),
        billId: billId,
        notify: false,
      );
      try {
        return await _apply(
          AddLineCommand(
            billId: billId,
            lineId: _uuid.v4(),
            productId: line.productId,
            sellingOptionId: sellingOptionId,
            baseQuantity: baseQuantity,
          ),
          billId: billId,
        );
      } catch (_) {
        // The removal committed before the replacement failed, so the committed
        // removal still needs to notify consumers (once). Re-throw the add error.
        _notifyLocalMutation(billId);
        rethrow;
      }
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

  /// Synchronizes the active draft, rechecks that it is safely checkable out,
  /// then delegates to the online adapter.
  ///
  /// The checkout is refused locally (without any HTTP call) while the draft
  /// has pending/blocked work, no server number, another owner, a failed
  /// preflight sync, or a cached authorization that is no longer writable. On
  /// success the authoritative completed bill replaces the local projection and
  /// the caller is notified so stock can be re-confirmed.
  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    final synchronize = _synchronizeForCheckout;
    if (synchronize != null && !await synchronize(billId)) {
      throw const DraftNotSynchronizedException();
    }

    final bill = await _billRow(billId);
    if (bill == null) {
      throw const NotFoundException('Bill not found');
    }
    if (bill.status != _draftStatus) {
      throw const BillNotDraftException();
    }

    if (bill.number == null || bill.syncState != _syncedSyncState) {
      throw const DraftNotSynchronizedException();
    }
    final outstanding = await _outbox.billIdsWithOutstandingOperations();
    if (outstanding.contains(billId)) {
      throw const DraftNotSynchronizedException();
    }

    final access = await _sessionStore.evaluate(
      firebaseUid: _currentFirebaseUid(),
      storeId: _currentStoreId(),
      now: _now(),
    );
    if (access != OfflineAccess.writable) {
      throw const DraftNotSynchronizedException();
    }
    final authorization = await _sessionStore.read();
    if (bill.creatorUserId != null &&
        authorization?.userId != bill.creatorUserId) {
      throw const DraftOwnedByAnotherUserException();
    }
    final identityStore = _deviceIdentityStore;
    final deviceId = identityStore == null
        ? null
        : (await identityStore.getOrCreate()).deviceId;

    final remote = _remote;
    final completed = remote is DraftOwnedCheckoutRepository
        ? await remote.checkoutOwnedDraft(
            billId: billId,
            billVersion: bill.serverVersion,
            request: request,
            idempotencyKey: idempotencyKey,
            deviceId: deviceId,
            draftSequence: bill.lastDeviceSequence,
          )
        : await remote.checkout(
            billId: billId,
            billVersion: bill.serverVersion,
            request: request,
            idempotencyKey: idempotencyKey,
          );

    await _outbox.mergeServerDraft(
      completed,
      storeId: bill.storeId.isEmpty ? (_currentStoreId() ?? '') : bill.storeId,
    );
    _onCheckoutCompleted?.call();
    return completed;
  }

  Future<BillRow?> _billRow(String billId) {
    return (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(billId))).getSingleOrNull();
  }

  Future<Bill> _apply(
    DraftCommand command, {
    required String billId,
    bool notify = true,
  }) async {
    final authorization = await _requireAuthorization();
    await _outbox.apply(command, authorization);
    final bill = await getById(billId);
    if (bill == null) {
      throw StateError('Draft "$billId" was not found after a local mutation.');
    }
    if (notify) _notifyLocalMutation(bill.id);
    return bill;
  }

  /// Signals a committed local mutation without letting a listener failure
  /// affect the already-committed local command.
  void _notifyLocalMutation(String billId) {
    try {
      _onLocalMutationCommitted?.call(billId);
    } catch (_) {
      // Synchronization is advisory; the local projection is already durable.
    }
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
