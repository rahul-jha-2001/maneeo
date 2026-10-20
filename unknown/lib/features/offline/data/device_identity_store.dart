import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:uuid/uuid.dart';

/// The constant primary key of the singleton [DeviceIdentities] row.
const int _deviceIdentityId = 1;

/// Owns the installation's persistent UUID and monotonic device sequence.
///
/// The identity coordinates operation ordering and idempotency; it never
/// authorizes draft access. It survives sign-out and store changes; only
/// app-data deletion (or a new database) mints a new one.
class DeviceIdentityStore {
  DeviceIdentityStore(this._database, {Uuid? uuid, DateTime Function()? now})
    : _uuid = uuid ?? const Uuid(),
      _now = now ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _now;

  /// Returns the existing installation identity, creating it once when absent.
  ///
  /// Runs in a transaction so two concurrent opens cannot insert two singleton
  /// rows.
  Future<DeviceIdentity> getOrCreate() {
    return _database.transaction(() async {
      final existing = await _read();
      if (existing != null) return existing;
      final identity = DeviceIdentity(
        deviceId: _uuid.v4(),
        nextSequence: 1,
        createdAt: _now(),
      );
      await _database
          .into(_database.deviceIdentities)
          .insert(
            DeviceIdentitiesCompanion.insert(
              id: const Value(_deviceIdentityId),
              deviceId: identity.deviceId,
              nextSequence: Value(identity.nextSequence),
              createdAt: identity.createdAt,
            ),
          );
      return identity;
    });
  }

  /// Reserves and returns the next positive device sequence.
  ///
  /// Must be called inside a transaction (it joins the caller's when one is
  /// already open) so the returned value is committed atomically with the
  /// operation that uses it.
  Future<int> allocateSequence() {
    return _database.transaction(() async {
      final identity = await _read();
      if (identity == null) {
        throw StateError(
          'Device identity must exist before allocating sequences',
        );
      }
      final sequence = identity.nextSequence;
      await (_database.update(_database.deviceIdentities)
            ..where((table) => table.id.equals(_deviceIdentityId)))
          .write(DeviceIdentitiesCompanion(nextSequence: Value(sequence + 1)));
      return sequence;
    });
  }

  Future<DeviceIdentity?> _read() async {
    final row = await (_database.select(
      _database.deviceIdentities,
    )..where((table) => table.id.equals(_deviceIdentityId))).getSingleOrNull();
    if (row == null) return null;
    return DeviceIdentity(
      deviceId: row.deviceId,
      nextSequence: row.nextSequence,
      createdAt: row.createdAt,
    );
  }
}
