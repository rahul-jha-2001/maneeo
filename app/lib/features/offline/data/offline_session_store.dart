import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/sync/data/sync_cache.dart';

/// The constant primary key of the singleton [OfflineSessions] row.
const int _offlineSessionId = 1;

/// The one selected store's cached bootstrap authorization.
///
/// Owns the local authorization window: the device stores exactly the
/// server-provided `validated_at`/`offline_valid_until` and never extends them.
/// [evaluate] is the single place that decides whether cached writes are
/// permitted, kept read-only, or unavailable.
///
/// Store-owned erasure is delegated to [SyncCache], the one owner of the
/// store-scoped table list, so a store change or sign-out removes the cached
/// session together with the working data in a single transaction while the
/// installation's device identity survives.
class OfflineSessionStore {
  OfflineSessionStore(this._database, this._syncCache);

  final AppDatabase _database;
  final SyncCache _syncCache;

  /// Reads the cached authorization, or `null` when nothing is cached.
  Future<OfflineAuthorization?> read() async {
    final row = await (_database.select(
      _database.offlineSessions,
    )..where((table) => table.id.equals(_offlineSessionId))).getSingleOrNull();
    if (row == null) return null;
    return OfflineAuthorization(
      user: UserProfile.fromJson(
        jsonDecode(row.userJson) as Map<String, dynamic>,
      ),
      membership: StoreMembershipSummary.fromJson(
        jsonDecode(row.membershipJson) as Map<String, dynamic>,
      ),
      validatedAt: row.validatedAt,
      validUntil: row.offlineValidUntil,
    );
  }

  /// Persists the selected store's bootstrap authorization as the singleton row.
  Future<void> cache(OfflineAuthorization authorization) async {
    final permissions = authorization.membership.permissions.toList()..sort();
    await _database
        .into(_database.offlineSessions)
        .insertOnConflictUpdate(
          OfflineSessionsCompanion.insert(
            id: const Value(_offlineSessionId),
            firebaseUid: authorization.firebaseUid,
            userId: authorization.userId,
            storeId: authorization.storeId,
            userJson: jsonEncode(authorization.user.toJson()),
            membershipJson: jsonEncode(authorization.membership.toJson()),
            permissionCodesJson: jsonEncode(permissions),
            validatedAt: authorization.validatedAt,
            offlineValidUntil: authorization.validUntil,
          ),
        );
  }

  /// The cached access decision for [firebaseUid] and [storeId] at [now].
  ///
  /// Writes are permitted only when the signed-in Firebase UID and selected
  /// store match the cache, the membership is still active, the server's
  /// validation timestamp is not in the future, and [now] is strictly before
  /// `offline_valid_until`. At the exact boundary the window has expired.
  Future<OfflineAccess> evaluate({
    required String? firebaseUid,
    required String? storeId,
    required DateTime now,
  }) async {
    if (firebaseUid == null || storeId == null) {
      return OfflineAccess.unavailable;
    }
    final cached = await read();
    if (cached == null) return OfflineAccess.unavailable;
    if (cached.firebaseUid != firebaseUid) return OfflineAccess.unavailable;
    if (cached.storeId != storeId) return OfflineAccess.unavailable;
    if (cached.membership.membershipStatus != 'active') {
      return OfflineAccess.unavailable;
    }
    if (cached.hasFutureValidationAt(now)) return OfflineAccess.unavailable;
    if (cached.isExpiredAt(now)) return OfflineAccess.readOnlyExpired;
    return OfflineAccess.writable;
  }

  /// The store the device's working data belongs to, or `null` when none is
  /// stamped.
  Future<String?> cachedStoreId() async =>
      (await _syncCache.metadata())?.storeId;

  /// Erases the store-owned working data and the cached session, then stamps the
  /// new store, in one transaction. The installation identity is retained.
  Future<void> clearForStoreChange(String nextStoreId) =>
      _syncCache.clearForStoreChange(nextStoreId);

  /// Erases every store-owned table and the cached session in one transaction,
  /// leaving no store stamped. The installation identity is retained.
  Future<void> clearForSignOut() => _syncCache.clearAll();
}
