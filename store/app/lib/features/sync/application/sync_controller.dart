import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:maneeo/features/sync/data/sync_cache.dart';
import 'package:maneeo/features/sync/data/sync_repository.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';

/// Why a manifest-driven refresh was requested.
///
/// The reason is informational (diagnostics) and controls the resume throttle:
/// an [appResume] check inside the stale interval is dropped, while startup,
/// Billing entry, and post-mutation checks always run.
/// Why a manifest check was requested.
///
/// [followUp] is an opportunistic check after a draft sync; like [appResume]
/// it is skipped while the last manifest check is recent.
enum SyncReason { startup, billingEntry, appResume, mutation, followUp }

/// Lifecycle of one dataset's most recent refresh attempt.
enum SyncActivity { idle, running, success, failure }

/// Per-dataset activity, error, and last successful commit timestamp.
@immutable
final class DatasetSyncState {
  const DatasetSyncState({
    this.activity = SyncActivity.idle,
    this.error,
    this.lastSyncedAt,
  });

  final SyncActivity activity;

  /// A safe, non-sensitive message. Never a snapshot body or vector.
  final String? error;

  final DateTime? lastSyncedAt;

  bool get isRunning => activity == SyncActivity.running;

  bool get hasError => activity == SyncActivity.failure;

  bool get isSynced => activity == SyncActivity.success;
}

/// Observable state of the manifest-driven device cache refresh.
///
/// Billing readiness ([isBillingReady]) is derived only from the committed
/// catalogue and stock revisions — the embedding dataset never participates,
/// so a slow or failed embedding download can never block Billing.
@immutable
final class SyncState {
  const SyncState({
    this.catalog = const DatasetSyncState(),
    this.stock = const DatasetSyncState(),
    this.embeddings = const DatasetSyncState(),
    this.staleDatasets = const <SyncDataset>{},
    this.isRefreshing = false,
    this.isBillingReady = false,
    this.isStale = false,
    this.requiresRetry = false,
    this.lastCheckedAt,
    this.lastSuccessfulSyncAt,
    this.lastErrorMessage,
  });

  final DatasetSyncState catalog;
  final DatasetSyncState stock;
  final DatasetSyncState embeddings;

  /// Datasets a confirmed remote mutation may have changed, awaiting a
  /// manifest confirmation. Marking is informational: the valid cached rows
  /// stay in place until a snapshot actually replaces them.
  final Set<SyncDataset> staleDatasets;

  /// True while one coalesced refresh is running.
  final bool isRefreshing;

  /// True once both the initial catalogue and stock snapshots have committed.
  final bool isBillingReady;

  /// Quiet "cache may be out of date" indicator: set when a manifest check
  /// failed but a usable cached catalogue still exists.
  final bool isStale;

  /// First-run indicator: a refresh failed before any catalogue snapshot
  /// committed. Billing must show a retry state rather than an empty store.
  final bool requiresRetry;

  final DateTime? lastCheckedAt;
  final DateTime? lastSuccessfulSyncAt;
  final String? lastErrorMessage;

  bool get hasDatasetError =>
      catalog.hasError || stock.hasError || embeddings.hasError;

  SyncState copyWith({
    DatasetSyncState? catalog,
    DatasetSyncState? stock,
    DatasetSyncState? embeddings,
    Set<SyncDataset>? staleDatasets,
    bool? isRefreshing,
    bool? isBillingReady,
    bool? isStale,
    bool? requiresRetry,
    DateTime? lastCheckedAt,
    DateTime? lastSuccessfulSyncAt,
    String? lastErrorMessage,
    bool clearLastError = false,
  }) {
    return SyncState(
      catalog: catalog ?? this.catalog,
      stock: stock ?? this.stock,
      embeddings: embeddings ?? this.embeddings,
      staleDatasets: staleDatasets ?? this.staleDatasets,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isBillingReady: isBillingReady ?? this.isBillingReady,
      isStale: isStale ?? this.isStale,
      requiresRetry: requiresRetry ?? this.requiresRetry,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      lastSuccessfulSyncAt: lastSuccessfulSyncAt ?? this.lastSuccessfulSyncAt,
      lastErrorMessage: clearLastError
          ? null
          : (lastErrorMessage ?? this.lastErrorMessage),
    );
  }
}

/// Store id plus session epoch captured at one point in time.
typedef _SessionCapture = ({int epoch, String? storeId});

/// Coordinates manifest-driven device cache refreshes.
///
/// One read of `/sync/manifest` decides which snapshots are stale; only those
/// endpoints are fetched. The catalogue always commits before the dependent
/// stock snapshot, while embeddings refresh independently. Concurrent calls
/// coalesce into a single stored in-flight refresh and the app never polls.
///
/// Every request captures the selected store id and session epoch, and every
/// application re-checks them first: a completion from an old store or session
/// can therefore never write into a newer cache.
class SyncController extends Notifier<SyncState> {
  Future<void>? _inFlight;
  int _refreshSequence = 0;
  DateTime? _lastManifestCompletedAt;

  // Set when a refresh completes while a newer invalidation survived; the
  // follow-up manifest check is scheduled once the in-flight handle clears.
  bool _needsFollowUp = false;

  // Per-dataset generation counters. Every [invalidate] call bumps the counter
  // for the named datasets. A refresh captures the generation at its start and
  // only clears a dataset from [SyncState.staleDatasets] when the generation is
  // unchanged — so an invalidation that lands *during* an active refresh survives
  // the completion instead of being silently dropped.
  final Map<SyncDataset, int> _invalidationGeneration = {
    for (final d in SyncDataset.values) d: 0,
  };

  SyncRepository get _repository => ref.read(syncRepositoryProvider);

  SyncCache get _cache => ref.read(syncCacheProvider);

  DateTime _now() => ref.read(syncNowProvider)();

  @override
  SyncState build() {
    // A store change invalidates any in-flight handle and resets the visible
    // state: the previous store's refresh results are guarded by captures and
    // are dropped rather than written into the new store's cache.
    ref.listen(selectedStoreIdProvider, (previous, next) {
      if (previous == next) return;
      _refreshSequence++;
      _inFlight = null;
      _lastManifestCompletedAt = null;
      state = const SyncState();
    });
    return const SyncState();
  }

  /// Checks the manifest and refreshes only the datasets that changed.
  ///
  /// Repeated concurrent calls share the one stored in-flight refresh. An
  /// [SyncReason.appResume] call inside the stale interval does nothing.
  Future<void> checkAndRefresh({required SyncReason reason}) {
    final skippableWhenFresh =
        reason == SyncReason.appResume || reason == SyncReason.followUp;
    if (skippableWhenFresh && !_isResumeStale()) {
      return Future<void>.value();
    }
    final existing = _inFlight;
    if (existing != null) return existing;

    final sequence = ++_refreshSequence;
    final future = _drive(sequence);
    _inFlight = future;
    return future;
  }

  /// Marks [datasets] stale after a confirmed remote mutation and schedules one
  /// coalesced [SyncReason.mutation] confirmation check (spec §12.4).
  ///
  /// The named datasets keep their valid cached rows — invalidation only records
  /// that a manifest check is due. Concurrent invalidations (and invalidations
  /// raised while a refresh is already running) share that single in-flight
  /// check; there is never more than one confirmation per trigger. With no
  /// selected store there is nothing to confirm yet, so only the stale mark is
  /// recorded.
  Future<void> invalidate(Set<SyncDataset> datasets) {
    if (datasets.isEmpty) return Future<void>.value();

    // Bump the generation for every named dataset so an in-flight refresh can
    // tell a newer invalidation apart from the one it started with.
    for (final dataset in datasets) {
      _invalidationGeneration[dataset] =
          (_invalidationGeneration[dataset] ?? 0) + 1;
    }

    state = state.copyWith(
      staleDatasets: <SyncDataset>{...state.staleDatasets, ...datasets},
    );

    if (ref.read(selectedStoreIdProvider) == null) {
      return Future<void>.value();
    }
    return checkAndRefresh(reason: SyncReason.mutation);
  }

  Future<void> _drive(int sequence) async {
    try {
      await _refresh();
    } catch (_) {
      // `_refresh` contains the documented failure policy; an unexpected error
      // must still release the in-flight handle and leave a safe state.
    } finally {
      if (sequence == _refreshSequence) {
        _inFlight = null;
        if (_needsFollowUp) {
          _needsFollowUp = false;
          // Schedule one coalesced follow-up after the handle is released.
          Future<void>.microtask(() {
            if (ref.read(selectedStoreIdProvider) != null) {
              checkAndRefresh(reason: SyncReason.mutation);
            }
          });
        }
      }
    }
  }

  bool _isResumeStale() {
    final last = _lastManifestCompletedAt;
    if (last == null) return true;
    final interval = ref.read(syncResumeStaleIntervalProvider);
    return _now().difference(last) >= interval;
  }

  Future<void> _refresh() async {
    final storeId = ref.read(selectedStoreIdProvider);
    if (storeId == null || storeId.isEmpty) return;

    final session = _capture();
    if (session.storeId != storeId) return;

    state = state.copyWith(isRefreshing: true, clearLastError: true);

    // Reconcile a mismatched cache stamp (e.g. after a failed sign-out clear)
    // before downloading: clear the stale store's rows so the new store can be
    // populated and the reader stops rejecting everything.
    try {
      final cache = _cache;
      final meta = await cache.metadata();
      if (meta != null && meta.storeId != storeId) {
        await cache.clearForStoreChange(storeId);
      }
    } catch (error) {
      // A mismatched stamp cannot be treated as a usable cache. Stop before the
      // manifest request so equal revision numbers from different stores can
      // never produce a false-success state; an explicit retry re-attempts the
      // transactional clear.
      _updateGuarded(
        session,
        (s) => s.copyWith(
          isRefreshing: false,
          isBillingReady: false,
          isStale: false,
          requiresRetry: true,
          lastCheckedAt: _now(),
          lastErrorMessage: _describe(error),
        ),
      );
      return;
    }

    if (!_sameSession(session, _capture())) return;

    // Capture the invalidation generation for every dataset so we can tell a
    // repeat invalidation that lands during this refresh apart from the one we
    // started with (see [invalidate]). A mark raised *during* the check belongs
    // to a newer mutation and must survive this completion.
    final staleGensAtStart = <SyncDataset, int>{
      for (final dataset in SyncDataset.values)
        dataset: _invalidationGeneration[dataset] ?? 0,
    };

    // Reflect the already-cached readiness immediately so Billing keeps its
    // cached availability while the network refresh is in flight.
    await _refreshReadiness(session);

    final manifestRequest = _capture();
    SyncManifest? manifest;
    String? manifestError;
    try {
      manifest = await _repository.getManifest(expectedStoreId: storeId);
      debugPrint(
        'SYNC MANIFEST RESULT: storeId=${manifest.storeId} catalogRev=${manifest.catalogRevision} stockRev=${manifest.stockRevision} embedRev=${manifest.embeddingRevision} embedModel=${manifest.embeddingModel.id} genAt=${manifest.generatedAt}',
      );
    } catch (error) {
      manifestError = _describe(error);
      debugPrint('SYNC MANIFEST ERROR: $error');
    } finally {
      _lastManifestCompletedAt = _now();
    }

    if (manifest == null) {
      await _recordManifestFailure(session, manifestError);
      return;
    }

    // Before touching the cache, confirm the session that asked is still current.
    if (!_sameSession(session, _capture()) ||
        !_sameSession(manifestRequest, _capture())) {
      return;
    }

    final metadata = await _safeMetadata();
    if (!_sameSession(session, _capture())) return;

    final catalogChanged =
        metadata?.catalogRevision != manifest.catalogRevision;
    final stockChanged = metadata?.stockRevision != manifest.stockRevision;
    final embeddingsChanged =
        metadata?.embeddingRevision != manifest.embeddingRevision ||
        metadata?.embeddingModelId != manifest.embeddingModel.id;

    // Catalogue before stock: stock is only applied when its parent catalogue
    // is present locally. A failed catalogue refresh skips the dependent stock.
    var catalogConfirmed = !catalogChanged;
    debugPrint(
      'SYNC: catalogChanged=$catalogChanged stockChanged=$stockChanged embeddingsChanged=$embeddingsChanged',
    );
    if (catalogChanged) {
      catalogConfirmed = await _refreshCatalog(session);
      debugPrint('SYNC: catalogConfirmed=$catalogConfirmed');
    }

    var stockConfirmed = !stockChanged;
    if (stockChanged && catalogConfirmed) {
      stockConfirmed = await _refreshStock(session);
      debugPrint('SYNC: stockConfirmed=$stockConfirmed');
    }

    // Embeddings are independent of catalogue/stock and of Billing readiness.
    var embeddingsConfirmed = !embeddingsChanged;
    if (embeddingsChanged) {
      embeddingsConfirmed = await _refreshEmbeddings(
        session,
        manifest.embeddingModel.dimension,
      );
    }

    if (!_sameSession(session, _capture())) return;
    await _refreshReadiness(session);
    final now = _now();

    // Required datasets are catalogue + stock. Embeddings are optional and never
    // gate Billing readiness or the success/freshness verdict.
    final requiredFailed = !catalogConfirmed || !stockConfirmed;

    final currentMetadata = await _safeMetadata();
    final sameStore =
        currentMetadata != null && currentMetadata.storeId == session.storeId;
    // Billing needs catalogue and stock: a cache with only the catalogue cannot
    // bill, so it must expose retry rather than a quiet stale state.
    final hasCache = sameStore && SyncCache.isLocallyReady(currentMetadata);

    // A dataset is freshly confirmed when the manifest already matched it or
    // its snapshot committed. Only those whose invalidation generation has not
    // advanced since this refresh started are cleared from the stale set, so a
    // repeat invalidation that lands during the refresh survives the completion.
    final confirmed = <SyncDataset>{
      if (catalogConfirmed) SyncDataset.catalog,
      if (stockConfirmed) SyncDataset.stock,
      if (embeddingsConfirmed) SyncDataset.embeddings,
    };
    // Only an invalidation that arrived during this refresh earns a follow-up.
    // A dataset that simply failed stays stale for the next trigger; following
    // up on it would retry in a loop while the network is down.
    var newerInvalidationSurvived = false;
    _updateGuarded(session, (s) {
      final nextStale = <SyncDataset>{};
      for (final dataset in s.staleDatasets) {
        final generationAdvanced =
            (_invalidationGeneration[dataset] ?? 0) !=
            (staleGensAtStart[dataset] ?? 0);
        if (!confirmed.contains(dataset) || generationAdvanced) {
          nextStale.add(dataset);
        }
        if (generationAdvanced) newerInvalidationSurvived = true;
      }
      return s.copyWith(
        isRefreshing: false,
        isStale: requiredFailed && hasCache,
        requiresRetry: requiredFailed && !hasCache,
        staleDatasets: nextStale,
        lastCheckedAt: now,
        lastSuccessfulSyncAt: requiredFailed ? null : now,
        clearLastError: !requiredFailed,
      );
    });

    // If a newer invalidation survived this completion, schedule one coalesced
    // follow-up manifest check so the mutation is not missed.
    if (newerInvalidationSurvived) {
      _needsFollowUp = true;
    }
  }

  Future<void> _recordManifestFailure(
    _SessionCapture session,
    String? error,
  ) async {
    if (!_sameSession(session, _capture())) return;
    final metadata = await _safeMetadata();
    if (!_sameSession(session, _capture())) return;

    final sameStore = metadata != null && metadata.storeId == session.storeId;
    final hasCache = sameStore && SyncCache.isLocallyReady(metadata);
    _updateGuarded(
      session,
      (s) => s.copyWith(
        isRefreshing: false,
        isBillingReady: sameStore && SyncCache.isLocallyReady(metadata),
        // Cache exists: stay usable with a quiet stale indicator. No cache:
        // expose a retry state instead of implying the store is empty.
        isStale: hasCache,
        requiresRetry: !hasCache,
        lastCheckedAt: _now(),
        lastErrorMessage: error,
      ),
    );
  }

  Future<bool> _refreshCatalog(_SessionCapture session) async {
    final request = _capture();
    if (!_sameSession(session, request)) return false;

    _updateGuarded(
      request,
      (s) => s.copyWith(
        catalog: const DatasetSyncState(activity: SyncActivity.running),
      ),
    );

    final CatalogSnapshot snapshot;
    try {
      snapshot = await _repository.getCatalog(
        expectedStoreId: request.storeId!,
      );
    } catch (error) {
      debugPrint('SYNC CATALOG ERROR: $error');
      _failDataset(session, _Dataset.catalog, error);
      return false;
    }

    // Capture again immediately before writing; a store/session change during
    // the request abandons the completion instead of leaking the old store.
    if (!_sameSession(request, _capture())) return false;

    try {
      await _cache.applyCatalog(snapshot, request.storeId!);
    } catch (error) {
      debugPrint('SYNC CATALOG APPLY ERROR: $error');
      _failDataset(session, _Dataset.catalog, error);
      return false;
    }

    _succeedDataset(session, _Dataset.catalog, snapshot.revision);
    await _refreshReadiness(session);
    return true;
  }

  Future<bool> _refreshStock(_SessionCapture session) async {
    final request = _capture();
    if (!_sameSession(session, request)) return false;

    _updateGuarded(
      request,
      (s) => s.copyWith(
        stock: const DatasetSyncState(activity: SyncActivity.running),
      ),
    );

    final StockSnapshot snapshot;
    try {
      snapshot = await _repository.getStock(expectedStoreId: request.storeId!);
    } catch (error) {
      debugPrint('SYNC STOCK ERROR: $error');
      _failDataset(session, _Dataset.stock, error);
      return false;
    }

    if (!_sameSession(request, _capture())) return false;

    try {
      await _cache.applyStock(snapshot, request.storeId!);
    } catch (error) {
      _failDataset(session, _Dataset.stock, error);
      return false;
    }

    _succeedDataset(session, _Dataset.stock, snapshot.revision);
    await _refreshReadiness(session);
    return true;
  }

  Future<bool> _refreshEmbeddings(
    _SessionCapture session,
    int expectedDimension,
  ) async {
    final request = _capture();
    if (!_sameSession(session, request)) return false;

    _updateGuarded(
      request,
      (s) => s.copyWith(
        embeddings: const DatasetSyncState(activity: SyncActivity.running),
      ),
    );

    final EmbeddingSnapshot snapshot;
    try {
      snapshot = await _repository.getEmbeddings(
        expectedStoreId: request.storeId!,
        expectedDimension: expectedDimension,
      );
    } catch (error) {
      // Embedding failure never blocks Billing readiness or scan/search.
      _failDataset(session, _Dataset.embeddings, error);
      return false;
    }

    if (!_sameSession(request, _capture())) return false;

    try {
      await _cache.applyEmbeddings(snapshot, request.storeId!);
    } catch (error) {
      _failDataset(session, _Dataset.embeddings, error);
      return false;
    }

    _succeedDataset(session, _Dataset.embeddings, snapshot.revision);
    return true;
  }

  Future<void> _refreshReadiness(_SessionCapture session) async {
    final metadata = await _safeMetadata();
    if (!_sameSession(session, _capture())) return;
    final sameStore = metadata != null && metadata.storeId == session.storeId;
    _updateGuarded(
      session,
      (s) => s.copyWith(
        isBillingReady: sameStore && SyncCache.isLocallyReady(metadata),
      ),
    );
  }

  void _failDataset(_SessionCapture session, _Dataset dataset, Object error) {
    final failure = DatasetSyncState(
      activity: SyncActivity.failure,
      error: _describe(error),
    );
    _updateGuarded(session, (s) => _withDataset(s, dataset, failure));
  }

  void _succeedDataset(
    _SessionCapture session,
    _Dataset dataset,
    int revision,
  ) {
    final success = DatasetSyncState(
      activity: SyncActivity.success,
      lastSyncedAt: _now(),
    );
    _updateGuarded(session, (s) => _withDataset(s, dataset, success));
  }

  SyncState _withDataset(
    SyncState state,
    _Dataset dataset,
    DatasetSyncState value,
  ) => switch (dataset) {
    _Dataset.catalog => state.copyWith(catalog: value),
    _Dataset.stock => state.copyWith(stock: value),
    _Dataset.embeddings => state.copyWith(embeddings: value),
  };

  _SessionCapture _capture() => (
    epoch: ref.read(sessionControllerProvider.notifier).sessionEpoch,
    storeId: ref.read(selectedStoreIdProvider),
  );

  bool _sameSession(_SessionCapture a, _SessionCapture b) =>
      a.epoch == b.epoch && a.storeId != null && a.storeId == b.storeId;

  void _updateGuarded(
    _SessionCapture session,
    SyncState Function(SyncState state) update,
  ) {
    if (!_sameSession(session, _capture())) return;
    state = update(state);
  }

  Future<SyncMetadataRow?> _safeMetadata() async {
    try {
      return await _cache.metadata();
    } catch (_) {
      return null;
    }
  }

  String _describe(Object error) {
    if (error is SyncPayloadException) return error.message;
    if (error is AppException) return error.message;
    return 'Sync failed.';
  }
}

enum _Dataset { catalog, stock, embeddings }
