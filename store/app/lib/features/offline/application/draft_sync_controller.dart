import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/offline/data/draft_sync_repository.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/sync/application/sync_controller.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';

/// The observable state of the draft synchronization coordinator.
@immutable
final class DraftSyncStatus {
  const DraftSyncStatus({
    this.isSynchronizing = false,
    this.lastErrorCode,
    this.lastErrorMessage,
    this.lastSyncedAt,
  });

  /// True while a draft synchronization or checkout drain is queued or
  /// executing in the exclusive lane.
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

/// How one push batch ended, from the coordinator's perspective.
enum _PushBatchOutcome {
  /// The server resolved at least one operation in the batch.
  progress,

  /// Nothing was pending, or the server acknowledged nothing, so the next
  /// iteration could not advance the target.
  noProgress,

  /// A transport failure returned the batch to `pending` for a later retry.
  transportFailure,

  /// An operation was rejected or conflicted and is now blocked.
  blocked,
}

/// The resolved counts and outcome of one pushed batch.
@immutable
final class _PushBatchResult {
  const _PushBatchResult({
    required this.outcome,
    this.pushed = 0,
    this.applied = 0,
    this.duplicate = 0,
    this.rejected = 0,
    this.conflict = 0,
  });

  final _PushBatchOutcome outcome;
  final int pushed;
  final int applied;
  final int duplicate;
  final int rejected;
  final int conflict;
}

/// Validates the session, pushes durable operations, acknowledges them, pulls
/// server drafts, then invokes the existing reference-data sync.
///
/// The coordinator never sends HTTP from the UI thread's read path; Billing
/// reads Drift. Normal triggers coalesce into one in-flight run, while a normal
/// run and a checkout drain share one FIFO exclusive lane so their pushes never
/// interleave. Only a server acknowledgement marks work synchronized.
/// How long the cashier must pause before local changes are pushed.
///
/// A run of scans becomes one push instead of one per scan. Nothing waits on
/// it: checkout drains the bill's outbox itself, and the outbox is durable, so
/// work still waiting when the app closes is pushed on the next start.
final draftSyncQuietPeriodProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 4),
);

class DraftSyncController extends Notifier<DraftSyncStatus> {
  Future<DraftSyncRunResult>? _inFlight;
  Timer? _quietTimer;
  String? _quietBillId;
  bool _followUpRequested = false;
  DraftSyncReason? _followUpReason;
  String? _followUpBillId;

  /// The tail of the FIFO exclusive lane shared by normal runs and checkout.
  Future<void>? _exclusiveTail;

  /// Count of queued or executing exclusive operations, for [isSynchronizing].
  int _exclusiveDepth = 0;

  /// Bounds the server-draft pull so a malformed cursor can never loop forever.
  static const int _maxPullPages = 50;

  /// Bounds a checkout drain so an unproductive server cannot loop forever.
  static const int maxCheckoutBatches = 50;

  @override
  DraftSyncStatus build() {
    ref.onDispose(() => _quietTimer?.cancel());
    return const DraftSyncStatus();
  }

  /// Pushes local changes once the cashier has paused for
  /// [draftSyncQuietPeriodProvider]; every further change restarts the wait.
  void scheduleAfterLocalChange(String billId) {
    _quietTimer?.cancel();
    _quietBillId = billId;
    _quietTimer = Timer(
      ref.read(draftSyncQuietPeriodProvider),
      _sendQuietChanges,
    );
  }

  /// Sends changes still inside their quiet period at once. Called when the
  /// cashier opens checkout, so the push overlaps cash entry instead of
  /// adding to the wait after Pay. Does nothing when no change is waiting.
  void sendWaitingChangesNow() {
    if (_quietTimer == null) return;
    _sendQuietChanges();
  }

  void _sendQuietChanges() {
    _quietTimer?.cancel();
    _quietTimer = null;
    final billId = _quietBillId;
    _quietBillId = null;
    // Advisory: the change is already committed locally.
    synchronize(
      reason: DraftSyncReason.localMutation,
      billId: billId,
    ).then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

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

    final run = _runExclusive(() => _run(reason: reason, billId: billId));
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
    state = state.copyWith(clearError: true);

    final storeId = ref.read(selectedStoreIdProvider);
    if (storeId == null || storeId.isEmpty) {
      return DraftSyncRunResult(reason: reason);
    }

    // 1. Require a successful online bootstrap and refresh the cached
    //    authorization before any push.
    final authorization = await ref.read(draftSyncAuthorizationProvider)();
    if (authorization == null || authorization.storeId != storeId) {
      return DraftSyncRunResult(reason: reason, authorizationUnavailable: true);
    }

    // 2. Return any interrupted in-flight rows to a retryable state.
    await ref.read(draftOutboxStoreProvider).recoverSending();

    // 3. Push the next pending batch in ascending device-sequence order.
    final batch = await _pushNextBatch();
    final transportFailed = batch.outcome == _PushBatchOutcome.transportFailure;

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
    final needsAttention = batch.conflict > 0 || batch.rejected > 0;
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
      pushed: batch.pushed,
      applied: batch.applied,
      duplicate: batch.duplicate,
      rejected: batch.rejected,
      conflict: batch.conflict,
      pulled: pulled,
      transportFailed: transportFailed,
    );
  }

  /// Serializes [operation] behind every exclusive operation already queued.
  ///
  /// A normal run and the whole checkout authorization/recover/push/pull
  /// sequence share this FIFO lane, so two pushes can never interleave and
  /// destroy ascending device-sequence order. Work requested during checkout
  /// starts only after checkout settles, and vice versa. [isSynchronizing]
  /// stays true from the moment work is queued until the final operation in
  /// the lane completes.
  Future<T> _runExclusive<T>(Future<T> Function() operation) async {
    final previous = _exclusiveTail ?? Future<void>.value();
    final done = Completer<void>();
    _exclusiveTail = done.future;
    _exclusiveDepth++;
    state = state.copyWith(isSynchronizing: true);

    try {
      await previous;
    } catch (_) {
      // Every exclusive operation records its own outcome; the lane only needs
      // the previous slot to settle before starting the next one.
    }

    try {
      return await operation();
    } finally {
      done.complete();
      if (identical(_exclusiveTail, done.future)) _exclusiveTail = null;
      _exclusiveDepth--;
      if (_exclusiveDepth == 0) {
        state = state.copyWith(isSynchronizing: false);
      }
    }
  }

  /// Drains ordered outbox work until [billId] has no outstanding operation.
  ///
  /// Checkout preflight pushes ascending device-sequence batches, preserving the
  /// global order the backend contract requires, until the target bill's work is
  /// acknowledged. The entire sequence runs in the same exclusive lane as a
  /// normal run, so a background run requested at the same time waits its turn
  /// instead of interleaving batches. It stops after [maxCheckoutBatches]
  /// iterations, and fails when authorization or transport breaks or a batch
  /// makes no progress. The result is true only once [billId] itself has no
  /// outstanding operation.
  Future<bool> synchronizeForCheckout(String billId) {
    return _runExclusive(() => _drainCheckout(billId));
  }

  Future<bool> _drainCheckout(String billId) async {
    state = state.copyWith(clearError: true);

    final storeId = ref.read(selectedStoreIdProvider);
    if (storeId == null || storeId.isEmpty) return false;

    final authorization = await ref.read(draftSyncAuthorizationProvider)();
    if (authorization == null || authorization.storeId != storeId) {
      return false;
    }

    // Return any interrupted in-flight rows to a retryable state so they can
    // be drained in device-sequence order.
    await ref.read(draftOutboxStoreProvider).recoverSending();

    for (var batch = 0; batch < maxCheckoutBatches; batch++) {
      if (!await _billHasOutstanding(billId)) break;
      final result = await _pushNextBatch();
      if (result.outcome != _PushBatchOutcome.progress) break;
    }

    if (await _billHasOutstanding(billId)) return false;

    // The server's acknowledgements already carry the bill's number and
    // version, so a confirmed bill needs no bill-list pull before payment.
    // Only a bill this device never had confirmed (say, one it only knows
    // from an earlier pull that left it unsynced) is refreshed first. No
    // catalogue check either: the server checks stock at checkout, and a
    // completed checkout invalidates stock itself.
    final outbox = ref.read(draftOutboxStoreProvider);
    if (!await outbox.isServerConfirmed(billId)) {
      await _pullServerDrafts(storeId: storeId);
    }
    return true;
  }

  Future<bool> _billHasOutstanding(String billId) async {
    final outstanding = await ref
        .read(draftOutboxStoreProvider)
        .billIdsWithOutstandingOperations();
    return outstanding.contains(billId);
  }

  /// Pushes at most one pending batch in ascending device-sequence order.
  ///
  /// The resolved counts and the [outcome] let a caller decide whether to pull,
  /// continue a checkout drain, or stop.
  Future<_PushBatchResult> _pushNextBatch() async {
    final pending = await ref
        .read(draftOutboxStoreProvider)
        .pendingBatch(limit: DraftSyncRepository.maxBatchSize);
    if (pending.isEmpty) {
      return const _PushBatchResult(outcome: _PushBatchOutcome.noProgress);
    }

    final operationIds = [for (final row in pending) row.operationId];
    await ref.read(draftOutboxStoreProvider).markSending(operationIds);

    var applied = 0;
    var duplicate = 0;
    var rejected = 0;
    var conflict = 0;

    try {
      final response = await ref.read(draftSyncRepositoryProvider).push([
        for (final row in pending) draftOutboxOperationFromRow(row),
      ]);
      final byId = {for (final row in pending) row.operationId: row};
      var resolved = 0;
      for (final result in response.results) {
        final row = byId[result.operationId];
        if (row == null) continue;
        resolved++;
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

      final outcome = (rejected > 0 || conflict > 0)
          ? _PushBatchOutcome.blocked
          : (resolved == 0
                ? _PushBatchOutcome.noProgress
                : _PushBatchOutcome.progress);
      return _PushBatchResult(
        outcome: outcome,
        pushed: pending.length,
        applied: applied,
        duplicate: duplicate,
        rejected: rejected,
        conflict: conflict,
      );
    } on DraftSyncTransportException {
      await ref.read(draftOutboxStoreProvider).returnToPending(operationIds);
      return _PushBatchResult(
        outcome: _PushBatchOutcome.transportFailure,
        pushed: pending.length,
      );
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
    _ => SyncReason.followUp,
  };
}
