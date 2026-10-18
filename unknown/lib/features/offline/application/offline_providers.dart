import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/billing/data/local_first_billing_repository.dart';
import 'package:unknown/features/offline/application/connectivity_monitor.dart';
import 'package:unknown/features/offline/application/draft_sync_controller.dart';
import 'package:unknown/features/offline/data/draft_sync_repository.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';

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

/// The draft-sync HTTP adapter: batch push, draft pull, and ownership transfer.
final draftSyncRepositoryProvider = Provider<DraftSyncRepository>((ref) {
  return DraftSyncRepository(
    apiClient: ref.watch(apiClientProvider),
    remoteDrafts: ref.watch(remoteBillingRepositoryProvider),
  );
});

/// Refreshes the cached authorization online before a draft-sync push.
typedef DraftSyncAuthorizationRefresh =
    Future<OfflineAuthorization?> Function();

/// The coordinator's online bootstrap boundary.
///
/// A successful live bootstrap always yields a writable authorization; an
/// offline bootstrap falls back to the cached, possibly read-only, window. When
/// the cache cannot be used the push is refused rather than attempted with a
/// stale or missing grant.
final draftSyncAuthorizationProvider = Provider<DraftSyncAuthorizationRefresh>((
  ref,
) {
  return () async {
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
  return (billId) async {
    final result = await ref
        .read(draftSyncControllerProvider.notifier)
        .synchronize(reason: DraftSyncReason.checkout, billId: billId);
    return result.succeeded;
  };
});
