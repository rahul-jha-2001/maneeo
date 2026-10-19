import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/offline/application/offline_providers.dart';
import 'package:unknown/features/offline/data/draft_sync_repository.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:unknown/features/sync/application/sync_controller.dart';
import 'package:unknown/features/sync/application/sync_providers.dart';

/// The observable state of the draft synchronization coordinator.
@immutable
final class DraftSyncStatus {
  const DraftSyncStatus({
    this.isSynchronizing = false,
    this.lastErrorCode,
    this.lastErrorMessage,
    this.lastSyncedAt,
  });

  /// True while one coalesced run is in flight.
  final bool isSynchronizing;

  /// A stable code for the most recent draft that needs attention, if any.
  final String? lastErrorCode;

  /// A safe, non-sensitive message for the most recent failure.
  final String? lastErrorMessage;

  final DateTime? lastSyncedAt;

  bool get hasError => lastErrorCode != null;

  DraftSyncStatus copyWith({
    bool? isSynchronizing,
    String? lastErrorCode,
    String? lastErrorMessage,
    DateTime? lastSyncedAt,
    bool clearError = false,
  }) {
    return DraftSyncStatus(
      isSynchronizing: isSynchronizing ?? this.isSynchronizing,
      lastErrorCode: clearError ? null : (lastErrorCode ?? this.lastErrorCode),
      lastErrorMessage: clearError
          ? null
          : (lastErrorMessage ?? this.lastErrorMessage),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

/// The outcome of one draft synchronization run.
@immutable
final class DraftSyncRunResult {
  const DraftSyncRunResult({
    required this.reason,
    this.pushed = 0,
    this.applied = 0,
    this.duplicate = 0,
    this.rejected = 0,
    this.conflict = 0,
    this.pulled = 0,
    this.transportFailed = false,
    this.authorizationUnavailable = false,
    this.coalesced = false,
  });

  final DraftSyncReason reason;

  /// Operations sent in this run.
  final int pushed;
  final int applied;
  final int duplicate;
  final int rejected;
  final int conflict;

  /// Server drafts merged locally.
  final int pulled;

  /// A transport/infrastructure failure left the batch pending for retry.
  final bool transportFailed;

  /// The online bootstrap could not refresh the cached authorization.
  final bool authorizationUnavailable;

  /// The run was folded into an already in-flight run.
  final bool coalesced;

  int get acknowledged => applied + duplicate;

  /// True when the run reached the server and every trigger could complete.
  bool get succeeded => !transportFailed && !authorizationUnavailable;
}

/// Validates the session, pushes durable operations, acknowledges them, pulls
/// server drafts, then invokes the existing reference-data sync.
///
/// The coordinator never sends HTTP from the UI thread's read path; Billing
/// reads Drift. All triggers coalesce into one in-flight run, and only a server
/// acknowledgement marks work synchronized.
class DraftSyncController extends Notifier<DraftSyncStatus> {
  Future<DraftSyncRunResult>? _inFlight;
  bool _followUpRequested = false;
  DraftSyncReason? _followUpReason;
  String? _followUpBillId;

  /// Bounds the server-draft pull so a malformed cursor can never loop forever.
  static const int _maxPullPages = 50;

  @override
  DraftSyncStatus build() => const DraftSyncStatus();

  /// Runs one coalesced draft synchronization.
  ///
  /// Repeated calls while a run is in flight share that run and report
  /// `coalesced`.
  Future<DraftSyncRunResult> synchronize({
    required DraftSyncReason reason,
    String? billId,
  }) {
    final existing = _inFlight;
    if (existing != null) {
      // Only a committed local mutation needs a guaranteed follow-up; other
      // triggers (launch, resume, manual retry, connectivity) are advisory.
      if (reason == DraftSyncReason.localMutation) {
        _followUpRequested = true;
        _followUpReason = reason;
        _followUpBillId = billId;
      }
      return existing.then(
        (result) => DraftSyncRunResult(
          reason: reason,
          pushed: result.pushed,
          applied: result.applied,
          duplicate: result.duplicate,
          rejected: result.rejected,
          conflict: result.conflict,
          pulled: result.pulled,
          transportFailed: result.transportFailed,
          authorizationUnavailable: result.authorizationUnavailable,
          coalesced: true,
        ),
      );
    }

    final run = _run(reason: reason, billId: billId);
    _inFlight = run;
    return run.whenComplete(() {
      if (identical(_inFlight, run)) _inFlight = null;
      if (_followUpRequested) {
        _followUpRequested = false;
        final r = _followUpReason ?? reason;
        final b = _followUpBillId;
        _followUpReason = null;
        _followUpBillId = null;
        // ignore: discarded_futures
        synchronize(reason: r, billId: b);
      }
    });
  }

  Future<DraftSyncRunResult> _run({
    required DraftSyncReason reason,
    String? billId,
  }) async {
    state = state.copyWith(isSynchronizing: true, clearError: true);

    try {
      final storeId = ref.read(selectedStoreIdProvider);
      if (storeId == null || storeId.isEmpty) {
        return DraftSyncRunResult(reason: reason);
      }

      // 1. Require a successful online bootstrap and refresh the cached
      //    authorization before any push.
      final authorization = await ref.read(draftSyncAuthorizationProvider)();
      if (authorization == null || authorization.storeId != storeId) {
        return DraftSyncRunResult(
          reason: reason,
          authorizationUnavailable: true,
        );
      }

      // 2. Return any interrupted in-flight rows to a retryable state.
      await ref.read(draftOutboxStoreProvider).recoverSending();

      // 3. Push the pending batch in ascending device-sequence order.
      final pending = await ref
          .read(draftOutboxStoreProvider)
          .pendingBatch(limit: DraftSyncRepository.maxBatchSize);

      var applied = 0;
      var duplicate = 0;
      var rejected = 0;
      var conflict = 0;
      var transportFailed = false;

      if (pending.isNotEmpty) {
        final operationIds = [for (final row in pending) row.operationId];
        await ref.read(draftOutboxStoreProvider).markSending(operationIds);
        try {
          final response = await ref.read(draftSyncRepositoryProvider).push([
            for (final row in pending) draftOutboxOperationFromRow(row),
          ]);
          final byId = {for (final row in pending) row.operationId: row};
          for (final result in response.results) {
            final row = byId[result.operationId];
            if (row == null) continue;
            if (result.status.isAcknowledged) {
              await ref
                  .read(draftOutboxStoreProvider)
                  .applyAcknowledgement(
                    operation: row,
                    serverVersion:
                        result.serverVersion ??
                        result.bill?.serverVersion ??
                        row.baseVersion ??
                        1,
                    number: result.number,
                    bill: result.bill,
                    now: ref.read(syncNowProvider)(),
                  );
              if (result.status == DraftSyncOperationStatus.duplicate) {
                duplicate++;
              } else {
                applied++;
              }
            } else {
              await ref
                  .read(draftOutboxStoreProvider)
                  .applySyncBlock(
                    operation: row,
                    errorCode: result.errorCode,
                    errorMessage: result.errorMessage,
                  );
              if (result.status == DraftSyncOperationStatus.conflict) {
                conflict++;
              } else {
                rejected++;
              }
            }
          }
        } on DraftSyncTransportException {
          await ref
              .read(draftOutboxStoreProvider)
              .returnToPending(operationIds);
          transportFailed = true;
        }
      }

      // 4. Pull the server drafts and merge only drafts without outstanding
      //    local work, so a pull never overwrites pending edits.
      var pulled = 0;
      if (!transportFailed) {
        pulled = await _pullServerDrafts(storeId: storeId);
      }

      // 5. A committed local mutation refresh draft data only. Reference data
      //    (catalogue, stock, images, embeddings) is refreshed by launch,
      //    resume, connectivity, checkout, and manual-retry triggers.
      final refreshesReferenceData = reason != DraftSyncReason.localMutation;
      if (refreshesReferenceData && !transportFailed && pulled >= 0) {
        await ref
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: _snapshotReason(reason));
      }

      final now = ref.read(syncNowProvider)();
      final needsAttention = conflict > 0 || rejected > 0;
      state = state.copyWith(
        lastSyncedAt: transportFailed ? null : now,
        lastErrorCode: needsAttention ? 'draft_needs_attention' : null,
        lastErrorMessage: needsAttention
            ? 'Some draft work could not be synchronized.'
            : null,
        clearError: !needsAttention,
      );

      return DraftSyncRunResult(
        reason: reason,
        pushed: pending.length,
        applied: applied,
        duplicate: duplicate,
        rejected: rejected,
        conflict: conflict,
        pulled: pulled,
        transportFailed: transportFailed,
      );
    } finally {
      state = state.copyWith(isSynchronizing: false);
    }
  }

  Future<int> _pullServerDrafts({required String storeId}) async {
    var pulled = 0;
    String? cursor;
    for (var page = 0; page < _maxPullPages; page++) {
      final result = await ref
          .read(draftSyncRepositoryProvider)
          .listServerDrafts(cursor: cursor);
      final protected = await ref
          .read(draftOutboxStoreProvider)
          .billIdsWithOutstandingOperations();
      for (final bill in result.items) {
        if (bill.status != BillStatus.draft) continue;
        if (protected.contains(bill.id)) continue;
        await ref
            .read(draftOutboxStoreProvider)
            .mergeServerDraft(bill, storeId: storeId);
        pulled++;
      }
      cursor = result.nextCursor;
      if (cursor == null || cursor.isEmpty) break;
    }
    return pulled;
  }

  SyncReason _snapshotReason(DraftSyncReason reason) => switch (reason) {
    DraftSyncReason.launch => SyncReason.startup,
    DraftSyncReason.resume => SyncReason.appResume,
    DraftSyncReason.billingEntry => SyncReason.billingEntry,
    _ => SyncReason.mutation,
  };
}
