import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_theme.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bills_page.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';
import 'package:unknown/features/customers/presentation/customers_page.dart';
import 'package:unknown/features/home/presentation/home_page.dart';
import 'package:unknown/features/legal/presentation/account_deletion_page.dart';
import 'package:unknown/features/legal/presentation/legal_document_page.dart';

import '../../../support/compact_device.dart';

void main() {
  testWidgets('shows the Bills card when billing.read is granted', (
    tester,
  ) async {
    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'billing.read', 'inventory.read'})),
    );

    expect(find.byKey(homeBillsCardKey), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);
    expect(find.text('Past bills and payments'), findsOneWidget);
  });

  testWidgets('hides the Bills card without billing.read', (tester) async {
    await tester.pumpWidget(homeApp(store: _store(permissions: {})));

    expect(find.byKey(homeBillsCardKey), findsNothing);
    expect(find.byKey(homeBillingCardKey), findsNothing);
  });

  testWidgets('opens Bills when its card is tapped', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      homeApp(
        store: _store(permissions: {'billing.read'}),
        onOpenBills: () => opened++,
      ),
    );

    await tester.tap(find.byKey(homeBillsCardKey));
    await tester.pump();

    expect(opened, 1);
  });

  testWidgets('shows the Customers card when billing.read is granted', (
    tester,
  ) async {
    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'billing.read', 'inventory.read'})),
    );

    expect(find.byKey(homeCustomersCardKey), findsOneWidget);
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Credit balances and history'), findsOneWidget);
  });

  testWidgets('hides the Customers card without billing.read', (tester) async {
    await tester.pumpWidget(homeApp(store: _store(permissions: {})));

    expect(find.byKey(homeCustomersCardKey), findsNothing);
  });

  testWidgets('opens Customers when its card is tapped', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      homeApp(
        store: _store(permissions: {'billing.read'}),
        onOpenCustomers: () => opened++,
      ),
    );

    await tester.tap(find.byKey(homeCustomersCardKey));
    await tester.pump();

    expect(opened, 1);
  });

  testWidgets('the Home launcher reads no billing data', (tester) async {
    // Any repository call throws; Home must never trigger one.
    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'billing.read'})),
    );

    expect(find.byKey(homeBillsCardKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Home launcher reads no customer data', (tester) async {
    // The customer repository throws on any call; Home must never trigger one.
    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'billing.read'})),
    );

    expect(find.byKey(homeCustomersCardKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lays out every workspace at 360x640 and 200% text', (
    tester,
  ) async {
    await pumpCompactDevice(
      tester,
      homeApp(
        store: _store(
          isOwner: true,
          permissions: {'billing.read', 'inventory.read', 'store.users.manage'},
        ),
        hasMultipleStores: true,
      ),
    );

    expect(find.byKey(homeBillingCardKey), findsOneWidget);
    expect(find.byKey(homeBillsCardKey), findsOneWidget);
    expect(find.byKey(homeCustomersCardKey), findsOneWidget);
    expect(find.byKey(homeInventoryCardKey), findsOneWidget);
    expect(find.byKey(homeStaffCardKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Home route opens the Bills workspace under billing.read', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(
            _EmptyBillingRepository(),
          ),
          sessionControllerProvider.overrideWith(_ReadySessionController.new),
        ],
        child: const UnknownApp(),
      ),
    );

    await tester.tap(find.byKey(homeBillsCardKey));
    await tester.pumpAndSettle();

    expect(find.byType(BillsPage), findsOneWidget);
    expect(find.text('No bills yet'), findsOneWidget);
  });

  testWidgets(
    'the Home route opens the Customers workspace under billing.read',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(
              _EmptyBillingRepository(),
            ),
            customerRepositoryProvider.overrideWithValue(
              _EmptyCustomerRepository(),
            ),
            sessionControllerProvider.overrideWith(_ReadySessionController.new),
          ],
          child: const UnknownApp(),
        ),
      );

      await tester.tap(find.byKey(homeCustomersCardKey));
      await tester.pumpAndSettle();

      expect(find.byType(CustomersPage), findsOneWidget);
      expect(find.text('No customers yet'), findsOneWidget);
    },
  );

  testWidgets('the account menu opens the privacy policy in-app', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(
            _EmptyBillingRepository(),
          ),
          customerRepositoryProvider.overrideWithValue(
            _EmptyCustomerRepository(),
          ),
          sessionControllerProvider.overrideWith(_ReadySessionController.new),
        ],
        child: const UnknownApp(),
      ),
    );

    await tester.tap(find.byKey(homeProfileMenuKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();

    expect(find.byType(LegalDocumentPage), findsOneWidget);
    expect(find.text('Data we collect'), findsOneWidget);
  });

  testWidgets('the account menu offers account deletion', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(
            _EmptyBillingRepository(),
          ),
          customerRepositoryProvider.overrideWithValue(
            _EmptyCustomerRepository(),
          ),
          sessionControllerProvider.overrideWith(_ReadySessionController.new),
        ],
        child: const UnknownApp(),
      ),
    );

    await tester.tap(find.byKey(homeProfileMenuKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    expect(find.byType(AccountDeletionPage), findsOneWidget);
    expect(find.text('What is deleted'), findsOneWidget);
    expect(find.text('What is kept'), findsOneWidget);
  });
}

Widget homeApp({
  required StoreMembershipSummary store,
  bool hasMultipleStores = false,
  VoidCallback? onOpenBills,
  VoidCallback? onOpenCustomers,
  VoidCallback? onOpenPrivacyPolicy,
  VoidCallback? onDeleteAccount,
}) {
  return ProviderScope(
    overrides: [
      billingRepositoryProvider.overrideWithValue(_ThrowingRepo()),
      customerRepositoryProvider.overrideWithValue(_ThrowingCustomerRepo()),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: HomePage(
        user: _user(),
        selectedStore: store,
        hasMultipleStores: hasMultipleStores,
        onOpenBilling: () {},
        onOpenBills: onOpenBills ?? () {},
        onOpenCustomers: onOpenCustomers ?? () {},
        onOpenInventory: () {},
        onOpenStaff: () {},
        onSwitchStore: () {},
        onSignOut: () {},
        onOpenPrivacyPolicy: onOpenPrivacyPolicy ?? () {},
        onDeleteAccount: onDeleteAccount ?? () {},
      ),
    ),
  );
}

UserProfile _user() => UserProfile(
  id: 'u1',
  firebaseUid: 'fb1',
  phoneNumber: '+919977636633',
  displayName: 'Test Owner',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

StoreMembershipSummary _store({
  bool isOwner = false,
  Set<String> permissions = const {},
}) {
  return StoreMembershipSummary(
    storeId: 's1',
    storeName: 'Test Store',
    isOwner: isOwner,
    roles: const {'cashier'},
    permissions: permissions,
    membershipStatus: 'active',
    membershipVersion: 1,
    createdAt: DateTime(2026, 1, 1),
  );
}

class _ReadySessionController extends SessionController {
  @override
  SessionState build() {
    return SessionReady(
      user: _user(),
      selectedStore: _store(isOwner: true),
      allStores: [_store(isOwner: true)],
    );
  }
}

class _EmptyBillingRepository implements BillingRepository {
  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async => const BillPage(items: []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingRepo implements BillingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Home must not read billing data');
  }
}

class _EmptyCustomerRepository implements CustomerRepository {
  @override
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query) async =>
      const CustomerPage(items: []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingCustomerRepo implements CustomerRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnsupportedError('Home must not read customer data');
  }
}
