import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/app.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/presentation/history/bills_page.dart';
import 'package:maneeo/features/customers/domain/customer_summary.dart';
import 'package:maneeo/features/customers/presentation/customers_page.dart';
import 'package:maneeo/features/home/presentation/home_page.dart';
import 'package:maneeo/features/orders/application/waiting_orders_count.dart';
import 'package:maneeo/features/legal/presentation/account_deletion_page.dart';
import 'package:maneeo/features/legal/presentation/legal_document_page.dart';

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

  testWidgets('announces a card as title then description', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'billing.read', 'inventory.read'})),
    );

    expect(
      tester.getSemantics(find.byKey(homeBillsCardKey)).label,
      startsWith('Bills. Past bills and payments'),
    );
    handle.dispose();
  });

  testWidgets('the Orders card shows new and waiting counts', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      homeApp(
        store: _store(permissions: {'orders.read'}),
        ordersWaiting: const WaitingOrdersCount(
          count: 5,
          newCount: 2,
          more: false,
        ),
      ),
    );

    expect(find.text('2 new'), findsOneWidget);
    expect(find.text('5 waiting'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(homeOrdersCardKey)).label,
      'Orders. Pack and hand over. 2 new. 5 waiting',
    );
    handle.dispose();
  });

  testWidgets('the Orders card says only "new" when every order is new', (
    tester,
  ) async {
    await tester.pumpWidget(
      homeApp(
        store: _store(permissions: {'orders.read'}),
        ordersWaiting: const WaitingOrdersCount(
          count: 3,
          newCount: 3,
          more: false,
        ),
      ),
    );

    expect(find.text('3 new'), findsOneWidget);
    expect(find.text('3 waiting'), findsNothing);
  });

  testWidgets('the Orders card shows no badge when nothing waits', (
    tester,
  ) async {
    await tester.pumpWidget(
      homeApp(
        store: _store(permissions: {'orders.read'}),
        ordersWaiting: const WaitingOrdersCount(
          count: 0,
          newCount: 0,
          more: false,
        ),
      ),
    );

    expect(find.byKey(homeOrdersBadgeKey), findsNothing);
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

  testWidgets('shows the Orders card only with orders.read', (tester) async {
    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'orders.read'})),
    );
    expect(find.byKey(homeOrdersCardKey), findsOneWidget);

    await tester.pumpWidget(
      homeApp(store: _store(permissions: {'inventory.read'})),
    );
    await tester.pump();
    expect(find.byKey(homeOrdersCardKey), findsNothing);
  });

  testWidgets('opens Orders when its card is tapped', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      homeApp(
        store: _store(permissions: {'orders.read'}),
        onOpenOrders: () => opened++,
      ),
    );

    await tester.tap(find.byKey(homeOrdersCardKey));
    await tester.pump();

    expect(opened, 1);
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
      ),
    );

    expect(find.byKey(homeBillingCardKey), findsOneWidget);
    expect(find.byKey(homeBillsCardKey), findsOneWidget);
    expect(find.byKey(homeCustomersCardKey), findsOneWidget);
    expect(find.byKey(homeInventoryCardKey), findsOneWidget);
    expect(find.byKey(homeStaffCardKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not paint a decorative store behind the workspaces', (
    tester,
  ) async {
    await tester.pumpWidget(
      homeApp(
        store: _store(
          isOwner: true,
          permissions: {'billing.read', 'inventory.read', 'store.users.manage'},
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/illustrations/home/home_store_background.png',
      ),
      findsNothing,
    );
  });

  testWidgets('decodes workspace illustrations near their rendered size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      homeApp(
        store: _store(
          isOwner: true,
          permissions: {'billing.read', 'inventory.read', 'store.users.manage'},
        ),
      ),
    );

    final illustrations = tester.widgetList<Image>(find.byType(Image));
    expect(illustrations, hasLength(6));
    for (final illustration in illustrations) {
      expect(illustration.image, isA<ResizeImage>());
      expect((illustration.image as ResizeImage).width, lessThanOrEqualTo(490));
    }
  });

  testWidgets('pairs workspace cards with the illustration color families', (
    tester,
  ) async {
    await tester.pumpWidget(
      homeApp(
        store: _store(
          isOwner: true,
          permissions: {'billing.read', 'inventory.read', 'store.users.manage'},
        ),
      ),
    );

    Color? cardColor(Key key) => tester
        .widget<Material>(
          find
              .descendant(of: find.byKey(key), matching: find.byType(Material))
              .first,
        )
        .color;

    expect(cardColor(homeBillingCardKey), AppColors.actionContainer);
    expect(cardColor(homeOrdersCardKey), AppColors.ordersContainer);
    expect(cardColor(homeBillsCardKey), AppColors.actionContainer);
    expect(cardColor(homeCustomersCardKey), AppColors.copperContainer);
    expect(cardColor(homeInventoryCardKey), AppColors.copperContainer);
    expect(cardColor(homeStaffCardKey), AppColors.actionContainer);
  });

  testWidgets('centers the workspace on a bounded widescreen rail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      homeApp(
        store: _store(
          isOwner: true,
          permissions: {'billing.read', 'inventory.read', 'store.users.manage'},
        ),
      ),
    );

    final billingRect = tester.getRect(find.byKey(homeBillingCardKey));
    final billsRect = tester.getRect(find.byKey(homeBillsCardKey));
    final customersRect = tester.getRect(find.byKey(homeCustomersCardKey));

    expect(billingRect.width, 720);
    expect(billingRect.center.dx, 600);
    expect(billsRect.width, 352);
    expect(customersRect.width, 352);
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
        child: const ManeeoApp(),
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
          child: const ManeeoApp(),
        ),
      );

      await tester.ensureVisible(find.byKey(homeCustomersCardKey));
      await tester.pump();
      await tester.tap(find.byKey(homeCustomersCardKey));
      await tester.pumpAndSettle();

      expect(find.byType(CustomersPage), findsOneWidget);
      expect(find.text('No customers yet'), findsOneWidget);
    },
  );

  testWidgets('the profile page opens the privacy policy in-app', (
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
        child: const ManeeoApp(),
      ),
    );

    await tester.tap(find.byKey(homeProfileButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();

    expect(find.byType(LegalDocumentPage), findsOneWidget);
    // The policy is a lazy list: scroll until the section is built.
    await tester.scrollUntilVisible(find.text('Data we collect'), 200);
    expect(find.text('Data we collect'), findsOneWidget);
  });

  testWidgets('the profile page offers account deletion', (tester) async {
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
        child: const ManeeoApp(),
      ),
    );

    await tester.tap(find.byKey(homeProfileButtonKey));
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
  VoidCallback? onOpenBills,
  VoidCallback? onOpenCustomers,
  VoidCallback? onOpenOrders,
  WaitingOrdersCount? ordersWaiting,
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
        onOpenBilling: () {},
        onOpenOrders: onOpenOrders ?? () {},
        onOpenBills: onOpenBills ?? () {},
        onOpenCustomers: onOpenCustomers ?? () {},
        onOpenInventory: () {},
        onOpenStaff: () {},
        onOpenProfile: () {},
        ordersWaiting: ordersWaiting,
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

class _EmptyBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async => const BillPage(items: []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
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
