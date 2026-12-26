import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/billing/data/local_first_billing_repository.dart';
import 'package:maneeo/features/offline/application/connectivity_monitor.dart';
import 'package:maneeo/features/offline/application/draft_sync_controller.dart';
import 'package:maneeo/features/offline/data/draft_sync_repository.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';

/// The application's connectivity hint source.
///
/// Overridable so tests and alternative platforms can supply a fake. The hint
/// is a scheduling signal only; it never acknowledges outbox operations.
final connectivityMonitorProvider = Provider<ConnectivityMonitor>((ref) {
  return ConnectivityPlusMonitor();
});

/// The latest availability hint, for status surfaces and sync scheduling.
final onlineHintProvider = StreamProvider<bool>((ref) {
  return ref.watch(connectivityMonitorProvider).onlineHints;
});

/// The draft-sync HTTP adapter: batch push, draft pull, and device handoff.
final draftSyncRepositoryProvider = Provider<DraftSyncRepository>((ref) {
  return DraftSyncRepository(
    apiClient: ref.watch(apiClientProvider),
    remoteDrafts: ref.watch(remoteBillingRepositoryProvider),
  );
});

/// Refreshes the cached authorization online before a draft-sync push.
typedef DraftSyncAuthorizationRefresh =
    Future<OfflineAuthorization?> Function();

/// How long a live bootstrap's authorization is reused for draft sync before
/// another bootstrap is required.
const draftSyncAuthorizationReuse = Duration(minutes: 10);

/// Whether [cached] comes from a live bootstrap recent enough to push without
/// another one.
///
/// Every push is still authorized by the server (membership and role are
/// checked per request), and a refusal there triggers a fresh bootstrap, so
/// reuse only skips a redundant round trip. A validation time in the future
/// (device clock behind the server) is never trusted.
bool canReuseDraftSyncAuthorization(
  SessionState session,
  OfflineAuthorization? cached,
  DateTime now,
) {
  if (session is! SessionReady ||
      session.offlineAccess != OfflineAccess.writable ||
      cached == null ||
      cached.firebaseUid != session.user.firebaseUid ||
      cached.storeId != session.selectedStore.storeId ||
      cached.hasFutureValidationAt(now) ||
      cached.isExpiredAt(now)) {
    return false;
  }
  return now.difference(cached.validatedAt) < draftSyncAuthorizationReuse;
}

/// The coordinator's online bootstrap boundary.
///
/// Reuses a recent live bootstrap (see [canReuseDraftSyncAuthorization]);
/// otherwise bootstraps first. A successful live bootstrap always yields a
/// writable authorization; an offline bootstrap falls back to the cached,
/// possibly read-only, window. When the cache cannot be used the push is
/// refused rather than attempted with a stale or missing grant.
final draftSyncAuthorizationProvider = Provider<DraftSyncAuthorizationRefresh>((
  ref,
) {
  return () async {
    final recent = await ref.read(offlineSessionStoreProvider).read();
    if (canReuseDraftSyncAuthorization(
      ref.read(sessionControllerProvider),
      recent,
      DateTime.now().toUtc(),
    )) {
      return recent;
    }
    await ref.read(sessionControllerProvider.notifier).bootstrap();
    final session = ref.read(sessionControllerProvider);
    if (session is! SessionReady ||
        session.offlineAccess != OfflineAccess.writable) {
      return null;
    }
    final cached = await ref.read(offlineSessionStoreProvider).read();
    if (cached == null || cached.firebaseUid != session.user.firebaseUid) {
      return null;
    }
    return cached;
  };
});

/// The single coalescing draft synchronization coordinator.
final draftSyncControllerProvider =
    NotifierProvider<DraftSyncController, DraftSyncStatus>(
      DraftSyncController.new,
    );

/// Runs the checkout preflight draft synchronization for one bill.
///
/// A checkout is only allowed after this reports success on a writable cached
/// authorization with the bill's work acknowledged.
final checkoutSynchronizerProvider = Provider<CheckoutSynchronizer>((ref) {
  return (billId) => ref
      .read(draftSyncControllerProvider.notifier)
      .synchronizeForCheckout(billId);
});
