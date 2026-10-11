import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/data/store_users_repository.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/presentation/users_page.dart';

class _FakeStoreUsersRepository implements StoreUsersRepository {
  _FakeStoreUsersRepository({
    required this.joinCode,
    required this.requests,
    required this.memberships,
  });

  String joinCode;
  List<StoreAccessRequestItem> requests;
  List<StaffMembershipItem> memberships;

  List<String> idempotencyKeys = [];
  Exception? failWith;

  String? approvedRequestId;
  List<String>? approvedRoles;
  String? rejectedRequestId;
  String? updatedMembershipId;
  String? updatedStatus;
  List<String>? updatedRoles;

  @override
  Future<String> getJoinCode() async => joinCode;

  @override
  Future<List<StoreAccessRequestItem>> listAccessRequests({
    String? status,
  }) async => requests;

  @override
  Future<StoreAccessRequestItem> approveAccessRequest(
    String requestId, {
    required List<String> roleCodes,
    required int version,
    required String idempotencyKey,
  }) async {
    idempotencyKeys.add(idempotencyKey);
    if (failWith != null) {
      final err = failWith!;
      failWith = null;
      throw err;
    }
    approvedRequestId = requestId;
    approvedRoles = roleCodes;
    requests.removeWhere((r) => r.id == requestId);
    return StoreAccessRequestItem(
      id: requestId,
      userId: 'u-app',
      displayName: 'Approved User',
      phoneNumber: '+919800000001',
      status: 'approved',
      version: version + 1,
      requestedAt: DateTime.now(),
      decidedAt: DateTime.now(),
    );
  }

  @override
  Future<StoreAccessRequestItem> rejectAccessRequest(
    String requestId, {
    required int version,
    required String idempotencyKey,
  }) async {
    rejectedRequestId = requestId;
    requests.removeWhere((r) => r.id == requestId);
    return StoreAccessRequestItem(
      id: requestId,
      userId: 'u-rej',
      displayName: 'Rejected User',
      phoneNumber: '+919800000002',
      status: 'rejected',
      version: version + 1,
      requestedAt: DateTime.now(),
      decidedAt: DateTime.now(),
    );
  }

  @override
  Future<List<StaffMembershipItem>> listMemberships() async => memberships;

  @override
  Future<StaffMembershipItem> updateMembership(
    String membershipId, {
    List<String>? roleCodes,
    String? status,
    required int version,
    required String idempotencyKey,
  }) async {
    updatedMembershipId = membershipId;
    updatedStatus = status;
    updatedRoles = roleCodes;
    final index = memberships.indexWhere((m) => m.id == membershipId);
    if (index != -1) {
      final old = memberships[index];
      final updated = StaffMembershipItem(
        id: old.id,
        userId: old.userId,
        displayName: old.displayName,
        phoneNumber: old.phoneNumber,
        membershipType: old.membershipType,
        status: status ?? old.status,
        version: version + 1,
        roles: roleCodes != null ? roleCodes.toSet() : old.roles,
        permissions: old.permissions,
        createdAt: old.createdAt,
        updatedAt: DateTime.now(),
      );
      memberships[index] = updated;
      return updated;
    }
    throw UnimplementedError();
  }
}

void main() {
  testWidgets(
    'UsersPage renders join code, pending requests, and staff lifecycle',
    (tester) async {
      final fakeRepo = _FakeStoreUsersRepository(
        joinCode: '7K3M9Q',
        requests: [
          StoreAccessRequestItem(
            id: 'req-1',
            userId: 'u-1',
            displayName: 'Ramu Inventory',
            phoneNumber: '+919800000001',
            status: 'pending',
            version: 1,
            requestedAt: DateTime.now(),
          ),
        ],
        memberships: [
          StaffMembershipItem(
            id: 'mem-owner',
            userId: 'u-owner',
            displayName: 'Boss Owner',
            phoneNumber: '+919800000000',
            membershipType: 'owner',
            status: 'active',
            version: 1,
            roles: const {},
            permissions: const {'store.users.manage'},
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          StaffMembershipItem(
            id: 'mem-staff-1',
            userId: 'u-staff-1',
            displayName: 'Gita Cashier',
            phoneNumber: '+919800000002',
            membershipType: 'staff',
            status: 'active',
            version: 1,
            roles: const {'cashier'},
            permissions: const {'billing.read'},
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          StaffMembershipItem(
            id: 'mem-staff-2',
            userId: 'u-staff-2',
            displayName: 'Mohan Suspended',
            phoneNumber: '+919800000003',
            membershipType: 'staff',
            status: 'suspended',
            version: 2,
            roles: const {'inventory'},
            permissions: const {'inventory.read'},
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeUsersRepositoryProvider.overrideWithValue(fakeRepo)],
          child: const MaterialApp(home: Scaffold(body: UsersPage())),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Join Code Card
      expect(find.byKey(joinCodeTextKey), findsOneWidget);
      expect(find.text('7K3M9Q'), findsOneWidget);
      expect(find.byKey(copyJoinCodeButtonKey), findsOneWidget);

      // 2. Pending Request
      expect(find.text('Ramu Inventory'), findsOneWidget);
      expect(find.byKey(approveRequestButtonKey('req-1')), findsOneWidget);
      expect(find.byKey(rejectRequestButtonKey('req-1')), findsOneWidget);

      // 3. Active Staff
      expect(find.text('Gita Cashier'), findsOneWidget);
      expect(find.text('Cashier'), findsOneWidget);
      expect(find.byKey(editRolesButtonKey('mem-staff-1')), findsOneWidget);
      expect(find.byKey(suspendStaffButtonKey('mem-staff-1')), findsOneWidget);

      // 4. Suspended Staff
      expect(find.text('Mohan Suspended'), findsOneWidget);
      expect(
        find.byKey(reactivateStaffButtonKey('mem-staff-2')),
        findsOneWidget,
      );

      // 5. Approve Request flow
      await tester.tap(find.byKey(approveRequestButtonKey('req-1')));
      await tester.pumpAndSettle();

      expect(find.text('Approve Ramu Inventory'), findsOneWidget);
      // Uncheck inventory, check cashier
      await tester.tap(find.byKey(roleCheckboxKey('inventory')));
      await tester.pumpAndSettle();
      // At this point both are unselected -> confirm button disabled
      final approveBtn = tester.widget<FilledButton>(
        find.byKey(confirmApprovalButtonKey),
      );
      expect(approveBtn.onPressed, isNull);

      // Check cashier
      await tester.tap(find.byKey(roleCheckboxKey('cashier')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(confirmApprovalButtonKey));
      await tester.pumpAndSettle();

      expect(fakeRepo.approvedRequestId, 'req-1');
      expect(fakeRepo.approvedRoles, ['cashier']);

      // 6. Suspend staff flow
      await tester.tap(find.byKey(suspendStaffButtonKey('mem-staff-1')));
      await tester.pumpAndSettle();

      expect(find.text('Suspend Staff Member?'), findsOneWidget);
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();

      expect(fakeRepo.updatedMembershipId, 'mem-staff-1');
      expect(fakeRepo.updatedStatus, 'suspended');

      // 7. Reactivate suspended staff flow
      await tester.ensureVisible(
        find.byKey(reactivateStaffButtonKey('mem-staff-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(reactivateStaffButtonKey('mem-staff-2')));
      await tester.pumpAndSettle();

      expect(fakeRepo.updatedMembershipId, 'mem-staff-2');
      expect(fakeRepo.updatedStatus, 'active');
    },
  );

  testWidgets(
    'UsersPage generates fresh idempotency key per attempt and notifies owner to refresh on network error',
    (tester) async {
      final fakeRepo = _FakeStoreUsersRepository(
        joinCode: '7K3M9Q',
        requests: [
          StoreAccessRequestItem(
            id: 'req-net',
            userId: 'u-net',
            displayName: 'Ramu Net',
            phoneNumber: '+919800000001',
            status: 'pending',
            version: 1,
            requestedAt: DateTime.now(),
          ),
        ],
        memberships: [
          StaffMembershipItem(
            id: 'mem-owner',
            userId: 'u-owner',
            displayName: 'Boss Owner',
            phoneNumber: '+919800000000',
            membershipType: 'owner',
            status: 'active',
            version: 1,
            roles: const {},
            permissions: const {'store.users.manage'},
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [storeUsersRepositoryProvider.overrideWithValue(fakeRepo)],
          child: const MaterialApp(home: Scaffold(body: UsersPage())),
        ),
      );
      await tester.pumpAndSettle();

      // First attempt fails due to network error
      fakeRepo.failWith = const NetworkUnavailableException();

      await tester.tap(find.byKey(approveRequestButtonKey('req-net')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(confirmApprovalButtonKey));
      await tester.pumpAndSettle();

      expect(
        find.text('Network error. Please refresh before trying again.'),
        findsOneWidget,
      );
      expect(fakeRepo.idempotencyKeys.length, 1);
      final firstKey = fakeRepo.idempotencyKeys.first;

      ScaffoldMessenger.of(tester.element(find.byType(UsersPage)))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Second explicit attempt succeeds with a NEW idempotency key
      await tester.tap(find.byKey(approveRequestButtonKey('req-net')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(confirmApprovalButtonKey));
      await tester.pumpAndSettle();

      expect(find.text('Approved Ramu Net'), findsOneWidget);
      expect(fakeRepo.idempotencyKeys.length, 2);
      final secondKey = fakeRepo.idempotencyKeys.last;

      expect(firstKey != secondKey, isTrue);
    },
  );
}
