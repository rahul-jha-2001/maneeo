import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/profile/presentation/profile_page.dart';

void main() {
  testWidgets('shows the display name, phone and current shop', (tester) async {
    await pumpPage(tester);

    expect(find.text('Test Owner'), findsOneWidget);
    expect(find.text('+919977636633'), findsOneWidget);
    expect(find.text('Test Store'), findsOneWidget);
    expect(find.text('OWNER'), findsOneWidget);
  });

  testWidgets('falls back to the phone number when the name is blank', (
    tester,
  ) async {
    await pumpPage(tester, user: _user(displayName: '   '));

    expect(find.text('Test Owner'), findsNothing);
    expect(find.text('+919977636633'), findsNWidgets(2));
  });

  testWidgets('offers Switch store only with multiple stores', (tester) async {
    await pumpPage(tester, hasMultipleStores: true);

    expect(find.byKey(profileSwitchStoreKey), findsOneWidget);
    expect(find.text('Switch store'), findsOneWidget);
  });

  testWidgets('hides Switch store with a single store', (tester) async {
    await pumpPage(tester, hasMultipleStores: false);

    expect(find.byKey(profileSwitchStoreKey), findsNothing);
    expect(find.text('Switch store'), findsNothing);
  });

  testWidgets('each account row invokes its own callback', (tester) async {
    var switchStore = 0;
    var privacyPolicy = 0;
    var signOut = 0;
    var deleteAccount = 0;
    await pumpPage(
      tester,
      hasMultipleStores: true,
      onSwitchStore: () => switchStore++,
      onOpenPrivacyPolicy: () => privacyPolicy++,
      onSignOut: () => signOut++,
      onDeleteAccount: () => deleteAccount++,
    );

    await tester.tap(find.byKey(profileSwitchStoreKey));
    await tester.tap(find.byKey(profilePrivacyPolicyKey));
    await tester.tap(find.byKey(profileSignOutKey));
    await tester.tap(find.byKey(profileDeleteAccountKey));
    await tester.pump();

    expect(switchStore, 1);
    expect(privacyPolicy, 1);
    expect(signOut, 1);
    expect(deleteAccount, 1);
  });
}

Future<void> pumpPage(
  WidgetTester tester, {
  UserProfile? user,
  bool hasMultipleStores = false,
  VoidCallback? onSwitchStore,
  VoidCallback? onOpenStoreDetail,
  VoidCallback? onOpenPrivacyPolicy,
  VoidCallback? onSignOut,
  VoidCallback? onDeleteAccount,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: ProfilePage(
          user: user ?? _user(),
          selectedStore: _store(),
          hasMultipleStores: hasMultipleStores,
          onSwitchStore: onSwitchStore ?? () {},
          onOpenStoreDetail: onOpenStoreDetail ?? () {},
          onOpenPrivacyPolicy: onOpenPrivacyPolicy ?? () {},
          onSignOut: onSignOut ?? () {},
          onDeleteAccount: onDeleteAccount ?? () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

UserProfile _user({String displayName = 'Test Owner'}) => UserProfile(
  id: 'u1',
  firebaseUid: 'fb1',
  phoneNumber: '+919977636633',
  displayName: displayName,
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

StoreMembershipSummary _store() => StoreMembershipSummary(
  storeId: 's1',
  storeName: 'Test Store',
  isOwner: true,
  roles: const {'cashier'},
  permissions: const {},
  membershipStatus: 'active',
  membershipVersion: 1,
  createdAt: DateTime(2026, 1, 1),
);
