import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';

Map<String, dynamic> _membershipJson({
  Object? stockPolicy,
  bool includePolicy = true,
}) {
  return <String, dynamic>{
    'store_id': 'store-1',
    'store_name': 'Test Store',
    'store_type': 'kirana_grocery',
    'is_owner': true,
    'roles': <String>['owner'],
    'permissions': <String>['store.read'],
    'membership_status': 'active',
    'membership_version': 1,
    'created_at': '2026-10-15T10:00:00.000Z',
    if (includePolicy) 'stock_policy': stockPolicy,
  };
}

class _ReadySessionController extends SessionController {
  _ReadySessionController(this._initialState);
  final SessionState _initialState;

  @override
  SessionState build() => _initialState;
}

void main() {
  group('StoreMembershipSummary stockPolicy parsing', () {
    test('parses present stock_policy values', () {
      expect(
        StoreMembershipSummary.fromJson(_membershipJson(stockPolicy: 'allow'))
            .stockPolicy,
        StockPolicy.allow,
      );
      expect(
        StoreMembershipSummary.fromJson(_membershipJson(stockPolicy: 'warn'))
            .stockPolicy,
        StockPolicy.warn,
      );
      expect(
        StoreMembershipSummary.fromJson(_membershipJson(stockPolicy: 'block'))
            .stockPolicy,
        StockPolicy.block,
      );
    });

    test('defaults to warn when stock_policy is absent', () {
      final membership = StoreMembershipSummary.fromJson(
        _membershipJson(includePolicy: false),
      );
      expect(membership.stockPolicy, StockPolicy.warn);
    });

    test('defaults to warn when stock_policy is unknown', () {
      final membership = StoreMembershipSummary.fromJson(
        _membershipJson(stockPolicy: 'strict_mode'),
      );
      expect(membership.stockPolicy, StockPolicy.warn);
    });

    test('round-trips stockPolicy through toJson and fromJson', () {
      final original = StoreMembershipSummary.fromJson(
        _membershipJson(stockPolicy: 'block'),
      );
      final roundTripped = StoreMembershipSummary.fromJson(original.toJson());
      expect(roundTripped.stockPolicy, StockPolicy.block);
      expect(original.toJson()['stock_policy'], 'block');
    });
  });

  group('currentStockPolicyProvider', () {
    test('defaults to warn when no session is ready', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(currentStockPolicyProvider), StockPolicy.warn);
    });

    test('exposes selectedStore stockPolicy from SessionReady', () {
      final user = UserProfile(
        id: 'u-1',
        firebaseUid: 'fb-1',
        phoneNumber: '+919999999999',
        displayName: 'Owner',
        isActive: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final store = StoreMembershipSummary(
        storeId: 'store-1',
        storeName: 'Test Store',
        isOwner: true,
        roles: const {'owner'},
        permissions: const {},
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026),
        stockPolicy: StockPolicy.block,
      );
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(
            () => _ReadySessionController(
              SessionReady(
                user: user,
                selectedStore: store,
                allStores: [store],
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(currentStockPolicyProvider), StockPolicy.block);
    });
  });
}
