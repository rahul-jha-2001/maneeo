import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/offline/data/device_identity_store.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:uuid/uuid.dart';

const String _draftStatus = 'draft';
const String _cancelledStatus = 'cancelled';
const String _pendingState = 'pending';
const String _sendingState = 'sending';
const String _acknowledgedState = 'acknowledged';
const String _blockedState = 'blocked';
const String _syncedState = 'synced';
const String _conflictedState = 'conflicted';
const String _fixedKind = 'fixed';
const int _maxDisplayNameLength = 80;

/// Encodes [value] to JSON with object keys sorted, so equal payloads always
/// produce identical bytes for hashing and comparison.
String canonicalJsonEncode(Object? value) {
  final buffer = StringBuffer();
  _writeCanonical(value, buffer);
  return buffer.toString();
}

void _writeCanonical(Object? value, StringBuffer out) {
  if (value == null) {
    out.write('null');
  } else if (value is String || value is num || value is bool) {
    out.write(jsonEncode(value));
  } else if (value is List) {
    out.write('[');
    for (var i = 0; i < value.length; i++) {
      if (i > 0) out.write(',');
      _writeCanonical(value[i], out);
    }
    out.write(']');
  } else if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    out.write('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) out.write(',');
      out.write(jsonEncode(keys[i]));
      out.write(':');
      _writeCanonical(value[keys[i]], out);
    }
    out.write('}');
  } else {
    out.write(jsonEncode(value.toString()));
  }
}

/// A stable, canonical idempotency hash for one operation.
///
/// This is a local device-side deduplication identity (32-bit FNV-1a over the
/// canonical type, payload, ids, and base version); the backend computes and
/// stores its own authoritative hash.
String canonicalRequestHash({
  required String operationType,
  required String billId,
  required String deviceId,
  required String payloadJson,
  required int? baseVersion,
}) {
  const int offset = 0x811c9dc5;
  const int prime = 0x01000193;
  final canonical =
      '$operationType\n$billId\n$deviceId\n${baseVersion ?? ''}\n$payloadJson';
  var hash = offset;
  for (final byte in utf8.encode(canonical)) {
    hash ^= byte;
    hash = (hash * prime) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Atomically persists local draft projections and their immutable outbox rows.
///
/// Every command runs in one Drift transaction that either commits the
/// projection change, the device-sequence allocation, and the outbox row
/// together, or commits none of them. Callers never construct a second
/// in-memory authoritative draft; the UI observes Drift.
class DraftOutboxStore {
  DraftOutboxStore(
    this._database,
    this._deviceIdentityStore, {
    Uuid? uuid,
    DateTime Function()? now,
    Future<void> Function(String step)? faultInjector,
  }) : _uuid = uuid ?? const Uuid(),
       _now = now ?? (() => DateTime.now().toUtc()),
       // ignore: prefer_initializing_formals
       _faultInjector = faultInjector;

  final AppDatabase _database;
  final DeviceIdentityStore _deviceIdentityStore;
  final Uuid _uuid;
  final DateTime Function() _now;

  /// Test-only hook invoked after each named statement to prove rollback.
  final Future<void> Function(String step)? _faultInjector;

  Future<void> _fail(String step) async {
    final injector = _faultInjector;
    if (injector != null) await injector(step);
  }

  /// Applies [command] to the local projection and appends one outbox operation.
  ///
  /// Throws [OfflineOperationException] (rolls the whole transaction back) when
  /// the store, authorization, permission, ownership, draft status, or quantity
  /// is invalid.
  Future<LocalMutationResult> apply(
    DraftCommand command,
    OfflineAuthorization authorization,
  ) {
    return _database.transaction(() async {
      final now = _now();
      _requireWritable(authorization, command.type, now);
      await _fail('after:authorize');

      final identity = await _deviceIdentityStore.getOrCreate();
      final deviceId = identity.deviceId;

      final billId = command.billId.trim();
      if (billId.isEmpty) {
        throw const OfflineOperationException(
          'invalid_bill_id',
          'A draft command must target a bill id.',
        );
      }

      final int? baseVersion;
      final int projectedVersion;
      if (command is CreateDraftCommand) {
        final existing = await _billRow(billId);
        if (existing != null) {
          throw OfflineOperationException(
            'bill_exists',
            'A bill with id "$billId" already exists.',
          );
        }
        final ordinal = await _nextLocalOrdinal(authorization.storeId);
        await _fail('after:bill');
        await _database
            .into(_database.bills)
            .insert(
              BillsCompanion.insert(
                id: billId,
                storeId: Value(authorization.storeId),
                localOrdinal: Value(ordinal),
                status: _draftStatus,
                displayName: Value(_normalizeName(command.displayName)),
                serverVersion: const Value(0),
                projectedServerVersion: const Value(1),
                creatorUserId: Value(authorization.userId),
                ownerDeviceId: Value(deviceId),
                syncState: const Value(_pendingState),
                lastLocalAt: Value(now),
                createdAt: now,
                updatedAt: now,
              ),
            );
        baseVersion = null;
        projectedVersion = 1;
      } else {
        final bill = await _requireEditableBill(
          billId,
          authorization.storeId,
          authorization.userId,
        );
        baseVersion = bill.projectedServerVersion;
        await _applyMutation(command, bill, now);
        projectedVersion = baseVersion + 1;
      }
      await _fail('after:projection');

      final sequence = await _deviceIdentityStore.allocateSequence();
      await _fail('after:sequence');

      final operationId = _uuid.v4();
      final payloadJson = canonicalJsonEncode(_payloadJson(command));
      final requestHash = canonicalRequestHash(
        operationType: command.type.wireValue,
        billId: billId,
        deviceId: deviceId,
        payloadJson: payloadJson,
        baseVersion: baseVersion,
      );
      await _database
          .into(_database.draftOutboxOperations)
          .insert(
            DraftOutboxOperationsCompanion.insert(
              operationId: operationId,
              storeId: authorization.storeId,
              billId: billId,
              deviceId: deviceId,
              deviceSequence: sequence,
              operationType: command.type.wireValue,
              baseVersion: Value(baseVersion),
              payloadJson: payloadJson,
              requestHash: requestHash,
              retryState: const Value(_pendingState),
              attemptCount: const Value(0),
              occurredAt: now,
            ),
          );
      await _fail('after:outbox');

      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          syncState: const Value(_pendingState),
          lastLocalAt: Value(now),
          lastDeviceSequence: Value(sequence),
          projectedServerVersion: Value(projectedVersion),
          ownerDeviceId: Value(deviceId),
          updatedAt: Value(now),
        ),
      );
      await _fail('after:finalize');

      return LocalMutationResult(
        billId: billId,
        operationId: operationId,
        deviceSequence: sequence,
        baseVersion: baseVersion,
        projectedServerVersion: projectedVersion,
      );
    });
  }

  /// Pending operations in ascending device-sequence order.
  Future<List<DraftOutboxOperationRow>> pendingBatch({int limit = 100}) {
    return (_database.select(_database.draftOutboxOperations)
          ..where((table) => table.retryState.equals(_pendingState))
          ..orderBy([(table) => OrderingTerm.asc(table.deviceSequence)])
          ..limit(limit))
        .get();
  }

  /// Marks operations as in-flight. `sending` rows are recoverable on launch.
  Future<void> markSending(List<String> operationIds) async {
    if (operationIds.isEmpty) return;
    await _database.transaction(() async {
      await (_database.update(
        _database.draftOutboxOperations,
      )..where((table) => table.operationId.isIn(operationIds))).write(
        DraftOutboxOperationsCompanion(
          retryState: const Value('sending'),
          attemptCount: const Value(0),
          lastAttemptAt: Value(_now()),
        ),
      );
      await _database.customUpdate(
        'UPDATE draft_outbox_operations '
        'SET attempt_count = attempt_count + 1 '
        'WHERE operation_id IN (${List.filled(operationIds.length, '?').join(',')})',
        variables: [for (final id in operationIds) Variable<String>(id)],
      );
    });
  }

  /// Marks [operationId] acknowledged after an API acknowledgement.
  Future<void> acknowledge(String operationId) async {
    await (_database.update(
      _database.draftOutboxOperations,
    )..where((table) => table.operationId.equals(operationId))).write(
      const DraftOutboxOperationsCompanion(retryState: Value('acknowledged')),
    );
  }

  /// Marks [operationId] blocked after a rejection or conflict.
  Future<void> block(
    String operationId, {
    String? errorCode,
    String? errorMessage,
  }) async {
    await (_database.update(
      _database.draftOutboxOperations,
    )..where((table) => table.operationId.equals(operationId))).write(
      DraftOutboxOperationsCompanion(
        retryState: const Value('blocked'),
        lastErrorCode: Value(errorCode),
        lastErrorMessage: Value(errorMessage),
      ),
    );
  }

  /// Marks [operationId] superseded once a recovered draft has replaced it.
  Future<void> supersede(String operationId) async {
    await (_database.update(
      _database.draftOutboxOperations,
    )..where((table) => table.operationId.equals(operationId))).write(
      const DraftOutboxOperationsCompanion(retryState: Value('superseded')),
    );
  }

  /// Returns in-flight rows to a retryable state at application start.
  Future<void> recoverSending() async {
    await (_database.update(
      _database.draftOutboxOperations,
    )..where((table) => table.retryState.equals(_sendingState))).write(
      const DraftOutboxOperationsCompanion(retryState: Value(_pendingState)),
    );
  }

  /// Returns exactly [operationIds] to a retryable `pending` state after a
  /// transport failure, keeping their stable ids and sequences for the retry.
  Future<void> returnToPending(List<String> operationIds) async {
    if (operationIds.isEmpty) return;
    await (_database.update(
      _database.draftOutboxOperations,
    )..where((table) => table.operationId.isIn(operationIds))).write(
      const DraftOutboxOperationsCompanion(retryState: Value(_pendingState)),
    );
  }

  /// Whether the server has confirmed [billId]: it has its server number and
  /// its projection is synced. A server acknowledgement sets both.
  Future<bool> isServerConfirmed(String billId) async {
    final row = await _billRow(billId);
    return row != null && row.number != null && row.syncState == _syncedState;
  }

  /// The distinct bills that still hold a pending, sending, or blocked
  /// operation. Their local projection must not be overwritten by a pull.
  Future<Set<String>> billIdsWithOutstandingOperations() async {
    final rows =
        await (_database.selectOnly(
                _database.draftOutboxOperations,
                distinct: true,
              )
              ..addColumns([_database.draftOutboxOperations.billId])
              ..where(
                _database.draftOutboxOperations.retryState.isIn([
                  _pendingState,
                  _sendingState,
                  _blockedState,
                ]),
              ))
            .get();
    return rows
        .map((row) => row.read(_database.draftOutboxOperations.billId)!)
        .toSet();
  }

  /// Acknowledges [operation] and replaces the bill's server fields atomically.
  ///
  /// When the server returned a full [bill] body its line snapshots (authoritative
  /// prices) replace the local projection. The bill is only marked `synced` when
  /// no further pending/sending/blocked operations remain for it.
  Future<void> applyAcknowledgement({
    required DraftOutboxOperationRow operation,
    required int serverVersion,
    int? number,
    Bill? bill,
    required DateTime now,
  }) {
    return _database.transaction(() async {
      await (_database.update(_database.draftOutboxOperations)
            ..where((table) => table.operationId.equals(operation.operationId)))
          .write(
            const DraftOutboxOperationsCompanion(
              retryState: Value(_acknowledgedState),
              lastErrorCode: Value(null),
              lastErrorMessage: Value(null),
            ),
          );

      final billRow = await _billRow(operation.billId);
      if (billRow == null) return;

      // Changes still queued for this bill were projected on top of this one.
      // Rewinding to the server's copy would show them undone and stamp the
      // next change with a stale base version, which the server refuses as a
      // conflict. The projection settles once the last of them is confirmed.
      final outstanding = await _outstandingOperationCount(billRow.id);
      if (bill != null && outstanding == 0) {
        await _replaceLines(billRow.id, bill.lines, storeId: billRow.storeId);
      }
      final resolvedNumber = number ?? bill?.number;
      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billRow.id))).write(
        BillsCompanion(
          number: resolvedNumber != null
              ? Value(resolvedNumber)
              : const Value.absent(),
          serverVersion: Value(serverVersion),
          projectedServerVersion: outstanding == 0
              ? Value(serverVersion)
              : const Value.absent(),
          syncState: Value(outstanding == 0 ? _syncedState : _pendingState),
          syncErrorCode: const Value(null),
          lastDeviceSequence: Value(operation.deviceSequence),
          lastServerAt: Value(now),
        ),
      );
    });
  }

  /// Blocks [operation] after a rejection or conflict and puts the draft into
  /// `conflicted`/Needs attention without deleting the cashier's work.
  Future<void> applySyncBlock({
    required DraftOutboxOperationRow operation,
    String? errorCode,
    String? errorMessage,
  }) {
    return _database.transaction(() async {
      await (_database.update(_database.draftOutboxOperations)
            ..where((table) => table.operationId.equals(operation.operationId)))
          .write(
            DraftOutboxOperationsCompanion(
              retryState: const Value(_blockedState),
              lastErrorCode: Value(errorCode),
              lastErrorMessage: Value(errorMessage),
            ),
          );
      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(operation.billId))).write(
        BillsCompanion(
          syncState: const Value(_conflictedState),
          syncErrorCode: Value(errorCode),
        ),
      );
    });
  }

  /// Merges one clean server draft into the local projection.
  ///
  /// The caller must have confirmed the bill has no pending/blocked operations.
  /// A server draft created on another device is adopted with a fresh local
  /// ordinal; an existing draft keeps its ordinal and gains the server fields.
  Future<void> mergeServerDraft(Bill bill, {required String storeId}) {
    return _database.transaction(() async {
      final now = _now();
      final existing = await _billRow(bill.id);
      if (existing == null) {
        final ordinal = await _nextLocalOrdinal(storeId);
        await _database
            .into(_database.bills)
            .insert(
              BillsCompanion.insert(
                id: bill.id,
                storeId: Value(storeId),
                number: Value(bill.number),
                localOrdinal: Value(ordinal),
                status: bill.status.name,
                displayName: Value(bill.displayName),
                serverVersion: Value(bill.serverVersion),
                projectedServerVersion: Value(bill.serverVersion),
                creatorUserId: Value(bill.creatorUserId),
                ownerDeviceId: Value(bill.ownerDeviceId),
                lastDeviceSequence: Value(bill.lastDeviceSequence),
                syncState: const Value(_syncedState),
                lastServerAt: Value(now),
                createdAt: bill.createdAt,
                updatedAt: bill.updatedAt,
              ),
            );
      } else {
        await (_database.update(
          _database.bills,
        )..where((table) => table.id.equals(bill.id))).write(
          BillsCompanion(
            number: Value(bill.number),
            status: Value(bill.status.name),
            displayName: Value(bill.displayName),
            serverVersion: Value(bill.serverVersion),
            projectedServerVersion: Value(bill.serverVersion),
            creatorUserId: Value(bill.creatorUserId),
            ownerDeviceId: Value(bill.ownerDeviceId),
            lastDeviceSequence: Value(bill.lastDeviceSequence),
            syncState: const Value(_syncedState),
            syncErrorCode: const Value(null),
            lastServerAt: Value(now),
            updatedAt: Value(bill.updatedAt),
          ),
        );
      }
      await _replaceLines(bill.id, bill.lines, storeId: storeId);
    });
  }

  Future<int> _outstandingOperationCount(String billId) async {
    final count = _database.draftOutboxOperations.operationId.count();
    final row =
        await (_database.selectOnly(_database.draftOutboxOperations)
              ..addColumns([count])
              ..where(
                _database.draftOutboxOperations.billId.equals(billId) &
                    _database.draftOutboxOperations.retryState.isIn([
                      _pendingState,
                      _sendingState,
                      _blockedState,
                    ]),
              ))
            .getSingle();
    return row.read(count) ?? 0;
  }

  Future<void> _replaceLines(
    String billId,
    List<BillLine> lines, {
    required String storeId,
  }) async {
    await (_database.delete(
      _database.billLines,
    )..where((table) => table.billId.equals(billId))).go();
    for (final line in lines) {
      await _database
          .into(_database.billLines)
          .insert(
            BillLinesCompanion.insert(
              id: line.id,
              storeId: Value(storeId),
              billId: billId,
              productId: line.productId,
              productName: line.productName,
              sellingOptionId: line.sellingOptionId,
              sellingOptionLabel: line.sellingOptionLabel,
              baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
              baseQuantity: line.baseQuantity,
              unitPricePaise: line.unitPricePaise,
              pricedBaseQuantity: line.pricedBaseQuantity,
              lineTotalPaise: line.lineTotalPaise,
              createdAt: line.createdAt,
              sellingOptionKind: Value(line.sellingOptionKind.name),
              productBaseUnit: Value(line.productBaseUnit.name),
            ),
          );
    }
  }

  /// Removes acknowledged operations older than [maxAge].
  ///
  /// Pending and blocked operations are intentionally never age-deleted.
  Future<void> cleanupAcknowledged({
    Duration maxAge = const Duration(days: 7),
  }) async {
    final cutoff = _now().subtract(maxAge);
    await (_database.delete(_database.draftOutboxOperations)..where(
          (table) =>
              table.retryState.equals('acknowledged') &
              table.occurredAt.isSmallerThanValue(cutoff),
        ))
        .go();
  }

  void _requireWritable(
    OfflineAuthorization authorization,
    DraftOperationType type,
    DateTime now,
  ) {
    if (authorization.storeId.trim().isEmpty) {
      throw const OfflineOperationException(
        'not_authorized',
        'No store is selected for local writes.',
      );
    }
    if (authorization.hasFutureValidationAt(now)) {
      throw const OfflineOperationException(
        'not_authorized',
        'Cached authorization validation time is in the future.',
      );
    }
    if (authorization.isExpiredAt(now)) {
      throw const OfflineOperationException(
        'authorization_expired',
        'Cached authorization has expired; reconnect to continue editing.',
      );
    }
    final permission = switch (type) {
      DraftOperationType.create => 'billing.create',
      DraftOperationType.cancel => 'billing.cancel',
      _ => 'billing.update',
    };
    if (!authorization.can(permission)) {
      throw OfflineOperationException(
        'missing_permission',
        'Missing the "$permission" permission.',
      );
    }
  }

  Future<BillRow> _requireEditableBill(
    String billId,
    String storeId,
    String userId,
  ) async {
    final bill = await _billRow(billId);
    if (bill == null) {
      throw OfflineOperationException(
        'draft_not_found',
        'No draft with id "$billId".',
      );
    }
    if (bill.storeId != storeId) {
      throw const OfflineOperationException(
        'store_mismatch',
        'The bill belongs to a different store.',
      );
    }
    if (bill.status != _draftStatus) {
      throw const OfflineOperationException(
        'not_draft',
        'Only draft bills can be edited locally.',
      );
    }
    if (bill.syncState == _conflictedState) {
      throw const OfflineOperationException(
        'draft_conflicted',
        'A conflicted draft must be recovered before editing.',
      );
    }
    if (bill.creatorUserId != null && bill.creatorUserId != userId) {
      throw const OfflineOperationException(
        'draft_owned_by_another_user',
        'Another user owns this draft.',
      );
    }
    return bill;
  }

  Future<void> _applyMutation(
    DraftCommand command,
    BillRow bill,
    DateTime now,
  ) async {
    switch (command) {
      case CreateDraftCommand():
        // Create is handled by the caller.
        break;
      case RenameDraftCommand():
        await (_database.update(
          _database.bills,
        )..where((table) => table.id.equals(bill.id))).write(
          BillsCompanion(
            displayName: Value(_normalizeName(command.displayName)),
          ),
        );
      case AddLineCommand():
        await _addLine(command, bill, now);
      case ChangeQuantityCommand():
        await _changeQuantity(command, bill);
      case RemoveLineCommand():
        await _removeLine(command, bill);
      case CancelDraftCommand():
        await (_database.update(_database.bills)
              ..where((table) => table.id.equals(bill.id)))
            .write(const BillsCompanion(status: Value(_cancelledStatus)));
    }
  }

  Future<void> _addLine(
    AddLineCommand command,
    BillRow bill,
    DateTime now,
  ) async {
    if (command.lineId.trim().isEmpty) {
      throw const OfflineOperationException(
        'invalid_line_id',
        'An added line needs a client-supplied id.',
      );
    }
    if (command.baseQuantity <= 0) {
      throw const OfflineOperationException(
        'invalid_quantity',
        'Line quantity must be positive.',
      );
    }
    final product = await (_database.select(
      _database.products,
    )..where((table) => table.id.equals(command.productId))).getSingleOrNull();
    if (product == null) {
      throw OfflineOperationException(
        'product_not_found',
        'Product "${command.productId}" is not cached.',
      );
    }
    if (!product.isActive) {
      throw const OfflineOperationException(
        'product_inactive',
        'The product is no longer sellable.',
      );
    }
    final option =
        await (_database.select(_database.sellingOptions)
              ..where((table) => table.id.equals(command.sellingOptionId)))
            .getSingleOrNull();
    if (option == null) {
      throw OfflineOperationException(
        'option_not_found',
        'Selling option "${command.sellingOptionId}" is not cached.',
      );
    }
    if (option.productId != product.id) {
      throw const OfflineOperationException(
        'option_product_mismatch',
        'The selling option does not belong to the product.',
      );
    }
    if (!option.isActive) {
      throw const OfflineOperationException(
        'option_inactive',
        'The selling option is no longer sellable.',
      );
    }
    if (option.kind == _fixedKind &&
        command.baseQuantity % option.baseUnitsPerInputUnit != 0) {
      throw const OfflineOperationException(
        'invalid_fixed_quantity',
        'A fixed package quantity must be a whole multiple of its pack size.',
      );
    }

    final existing = await _lineByOption(bill.id, option.id);
    if (existing == null) {
      final total = priceForBaseQuantity(
        baseQuantity: command.baseQuantity,
        pricePaise: option.pricePaise,
        pricedBaseQuantity: option.pricedBaseQuantity,
      );
      await _database
          .into(_database.billLines)
          .insert(
            BillLinesCompanion.insert(
              id: command.lineId,
              storeId: Value(bill.storeId),
              billId: bill.id,
              productId: product.id,
              productName: product.name,
              sellingOptionId: option.id,
              sellingOptionLabel: option.label,
              baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
              baseQuantity: command.baseQuantity,
              unitPricePaise: option.pricePaise,
              pricedBaseQuantity: option.pricedBaseQuantity,
              lineTotalPaise: total,
              createdAt: now,
              sellingOptionKind: Value(option.kind),
              productBaseUnit: Value(product.baseUnit),
            ),
          );
    } else {
      if (existing.storeId != bill.storeId) {
        throw const OfflineOperationException(
          'store_mismatch',
          'The line belongs to a different store than the bill.',
        );
      }
      final updated = existing.baseQuantity + command.baseQuantity;
      final total = priceForBaseQuantity(
        baseQuantity: updated,
        pricePaise: existing.unitPricePaise,
        pricedBaseQuantity: existing.pricedBaseQuantity,
      );
      await (_database.update(
        _database.billLines,
      )..where((table) => table.id.equals(existing.id))).write(
        BillLinesCompanion(
          baseQuantity: Value(updated),
          lineTotalPaise: Value(total),
        ),
      );
    }
  }

  Future<void> _changeQuantity(
    ChangeQuantityCommand command,
    BillRow bill,
  ) async {
    final line = await _lineById(bill.id, command.lineId);
    if (line == null) {
      throw const OfflineOperationException(
        'line_not_found',
        'The line to change does not exist.',
      );
    }
    if (line.storeId != bill.storeId) {
      throw const OfflineOperationException(
        'store_mismatch',
        'The line belongs to a different store than the bill.',
      );
    }
    if (command.baseQuantity <= 0) {
      throw const OfflineOperationException(
        'invalid_quantity',
        'Line quantity must be positive.',
      );
    }
    if (line.sellingOptionKind == _fixedKind &&
        command.baseQuantity % line.baseUnitsPerInputUnit != 0) {
      throw const OfflineOperationException(
        'invalid_fixed_quantity',
        'A fixed package quantity must be a whole multiple of its pack size.',
      );
    }
    final total = priceForBaseQuantity(
      baseQuantity: command.baseQuantity,
      pricePaise: line.unitPricePaise,
      pricedBaseQuantity: line.pricedBaseQuantity,
    );
    await (_database.update(
      _database.billLines,
    )..where((table) => table.id.equals(line.id))).write(
      BillLinesCompanion(
        baseQuantity: Value(command.baseQuantity),
        lineTotalPaise: Value(total),
      ),
    );
  }

  Future<void> _removeLine(RemoveLineCommand command, BillRow bill) async {
    final line = await _lineById(bill.id, command.lineId);
    if (line == null) {
      throw const OfflineOperationException(
        'line_not_found',
        'The line to remove does not exist.',
      );
    }
    await (_database.delete(
      _database.billLines,
    )..where((table) => table.id.equals(line.id))).go();
  }

  String? _normalizeName(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > _maxDisplayNameLength) {
      throw const OfflineOperationException(
        'display_name_too_long',
        'A draft name may be at most 80 characters.',
      );
    }
    return trimmed;
  }

  /// The wire payload for [command], with display names normalized to match the
  /// locally-projected value so replay never diverges from the cached draft.
  Map<String, dynamic> _payloadJson(DraftCommand command) {
    final payload = command.toPayloadJson();
    if (command is CreateDraftCommand) {
      payload['display_name'] = _normalizeName(command.displayName);
    } else if (command is RenameDraftCommand) {
      payload['display_name'] = _normalizeName(command.displayName);
    }
    return payload;
  }

  Future<BillRow?> _billRow(String billId) {
    return (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(billId))).getSingleOrNull();
  }

  Future<BillLineRow?> _lineById(String billId, String lineId) {
    return (_database.select(_database.billLines)..where(
          (table) => table.id.equals(lineId) & table.billId.equals(billId),
        ))
        .getSingleOrNull();
  }

  Future<BillLineRow?> _lineByOption(String billId, String sellingOptionId) {
    return (_database.select(_database.billLines)..where(
          (table) =>
              table.billId.equals(billId) &
              table.sellingOptionId.equals(sellingOptionId),
        ))
        .getSingleOrNull();
  }

  Future<int> _nextLocalOrdinal(String storeId) async {
    final maximum = _database.bills.localOrdinal.max();
    final row =
        await (_database.selectOnly(_database.bills)
              ..addColumns([maximum])
              ..where(_database.bills.storeId.equals(storeId)))
            .getSingle();
    return (row.read(maximum) ?? 0) + 1;
  }
}
