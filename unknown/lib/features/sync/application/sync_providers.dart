import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/sync/application/sync_controller.dart';
import 'package:unknown/features/sync/data/sync_cache.dart';
import 'package:unknown/features/sync/data/sync_repository.dart';

/// The remote snapshot reader, over the app's shared authenticated client.
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return RemoteSyncRepository(ref.watch(apiClientProvider));
});

/// The device cache, over the app's single persistent database.
final syncCacheProvider = Provider<SyncCache>((ref) {
  return SyncCache(ref.watch(appDatabaseProvider));
});

/// UTC clock, injectable so lifecycle staleness is testable.
final syncNowProvider = Provider<DateTime Function()>((ref) {
  return () => DateTime.now().toUtc();
});

/// How long the app must have been in the background before a resume re-checks
/// the manifest. This is an implementation tuning value (spec section 13), not
/// part of the server contract, and the app never polls continuously.
final syncResumeStaleIntervalProvider = Provider<Duration>((ref) {
  return const Duration(minutes: 5);
});

/// The single coordinator that drives manifest checks and snapshot refreshes.
final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);
