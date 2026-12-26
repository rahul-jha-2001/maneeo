import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';

final DateTime validatedAt = DateTime.utc(2026, 6, 1, 12);

UserProfile user({String firebaseUid = 'fb-1'}) => UserProfile(
  id: 'user-1',
  firebaseUid: firebaseUid,
  phoneNumber: '9999999999',
  displayName: 'Asha',
  isActive: true,
  createdAt: validatedAt,
  updatedAt: validatedAt,
);

StoreMembershipSummary membership({String storeId = 'store-A'}) =>
    StoreMembershipSummary(
      storeId: storeId,
      storeName: 'Shop',
      isOwner: false,
      roles: const {'cashier'},
      permissions: const {'billing.create', 'billing.update'},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: validatedAt,
    );

OfflineAuthorization cached({
  String firebaseUid = 'fb-1',
  String storeId = 'store-A',
  Duration validFor = const Duration(hours: 24),
}) => OfflineAuthorization(
  user: user(firebaseUid: firebaseUid),
  membership: membership(storeId: storeId),
  validatedAt: validatedAt,
  validUntil: validatedAt.add(validFor),
);

SessionReady ready({
  OfflineAccess access = OfflineAccess.writable,
  String storeId = 'store-A',
}) => SessionReady(
  user: user(),
  selectedStore: membership(storeId: storeId),
  allStores: [membership(storeId: storeId)],
  offlineAccess: access,
);

void main() {
  final soon = validatedAt.add(const Duration(minutes: 3));

  test('a recent live bootstrap is reused instead of bootstrapping again', () {
    expect(canReuseDraftSyncAuthorization(ready(), cached(), soon), isTrue);
  });

  test('an authorization past the reuse window needs a new bootstrap', () {
    final later = validatedAt.add(draftSyncAuthorizationReuse);
    expect(canReuseDraftSyncAuthorization(ready(), cached(), later), isFalse);
  });

  test('an expired authorization is never reused', () {
    final expiring = cached(validFor: const Duration(minutes: 1));
    expect(canReuseDraftSyncAuthorization(ready(), expiring, soon), isFalse);
  });

  test('a validation time ahead of the device clock is not trusted', () {
    final behind = validatedAt.subtract(const Duration(minutes: 1));
    expect(canReuseDraftSyncAuthorization(ready(), cached(), behind), isFalse);
  });

  test('another user or another store needs a new bootstrap', () {
    expect(
      canReuseDraftSyncAuthorization(ready(), cached(firebaseUid: 'x'), soon),
      isFalse,
    );
    expect(
      canReuseDraftSyncAuthorization(ready(), cached(storeId: 'B'), soon),
      isFalse,
    );
  });

  test('a read-only or missing session needs a new bootstrap', () {
    final readOnly = ready(access: OfflineAccess.readOnlyExpired);
    expect(canReuseDraftSyncAuthorization(readOnly, cached(), soon), isFalse);
    expect(
      canReuseDraftSyncAuthorization(
        const SessionInitializing(),
        cached(),
        soon,
      ),
      isFalse,
    );
    expect(canReuseDraftSyncAuthorization(ready(), null, soon), isFalse);
  });
}
