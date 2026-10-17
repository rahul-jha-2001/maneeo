import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/database/app_database.dart';

/// Opens the single persistent production database.
///
/// Uses `drift_flutter`'s [driftDatabase], which opens the native SQLite file
/// asynchronously off the UI isolate. Production code never uses an in-memory
/// database; tests override [appDatabaseOpenerProvider] with a temporary file.
AppDatabase openProductionDatabase() {
  return AppDatabase(driftDatabase(name: 'retail_cache'));
}

/// Creates the production [AppDatabase].
///
/// Injectable so tests can point the app at a temporary file-backed database.
final appDatabaseOpenerProvider = Provider<AppDatabase Function()>((ref) {
  return openProductionDatabase;
});

/// The one [AppDatabase] owned by the application.
///
/// Lazily constructed on first read and closed when the owning container is
/// disposed, so exactly one database instance is shared across the app.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final open = ref.watch(appDatabaseOpenerProvider);
  final database = open();
  ref.onDispose(database.close);
  return database;
});
