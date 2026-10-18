import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';

abstract interface class PaymentProfileRepository {
  Future<StorePaymentProfile> getProfile();
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  });
}

final class DriftPaymentProfileRepository implements PaymentProfileRepository {
  DriftPaymentProfileRepository(
    this._database, {
    DateTime Function()? now,
    this.storeId = '',
  }) : _now = now ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final DateTime Function() _now;

  /// The store whose profile this repository reads and writes.
  final String storeId;

  @override
  Future<StorePaymentProfile> getProfile() async {
    final row = await (_database.select(
      _database.storePaymentProfiles,
    )..where((table) => table.storeId.equals(storeId))).getSingleOrNull();
    if (row == null) {
      return const StorePaymentProfile(version: 0);
    }
    return StorePaymentProfile(
      version: row.version,
      upiVpa: row.upiVpa,
      upiPayeeName: row.upiPayeeName,
    );
  }

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async {
    return _database.transaction(() async {
      final existing = await (_database.select(
        _database.storePaymentProfiles,
      )..where((table) => table.storeId.equals(storeId))).getSingleOrNull();
      final currentVersion = existing?.version ?? 0;
      if (currentVersion != expectedVersion) {
        throw const VersionConflictException(
          'Payment profile was modified by another operation',
        );
      }

      final newVersion = currentVersion + 1;
      final now = _now();
      final trimmedVpa = upiVpa?.trim();
      final trimmedName = upiPayeeName?.trim();

      if (existing == null) {
        await _database
            .into(_database.storePaymentProfiles)
            .insert(
              StorePaymentProfilesCompanion.insert(
                storeId: storeId,
                version: Value(newVersion),
                upiVpa: Value(
                  trimmedVpa != null && trimmedVpa.isNotEmpty
                      ? trimmedVpa
                      : null,
                ),
                upiPayeeName: Value(
                  trimmedName != null && trimmedName.isNotEmpty
                      ? trimmedName
                      : null,
                ),
                updatedAt: now,
              ),
            );
      } else {
        await (_database.update(
          _database.storePaymentProfiles,
        )..where((table) => table.storeId.equals(storeId))).write(
          StorePaymentProfilesCompanion(
            version: Value(newVersion),
            upiVpa: Value(
              trimmedVpa != null && trimmedVpa.isNotEmpty ? trimmedVpa : null,
            ),
            upiPayeeName: Value(
              trimmedName != null && trimmedName.isNotEmpty
                  ? trimmedName
                  : null,
            ),
            updatedAt: Value(now),
          ),
        );
      }

      return StorePaymentProfile(
        version: newVersion,
        upiVpa: trimmedVpa != null && trimmedVpa.isNotEmpty ? trimmedVpa : null,
        upiPayeeName: trimmedName != null && trimmedName.isNotEmpty
            ? trimmedName
            : null,
      );
    });
  }
}
