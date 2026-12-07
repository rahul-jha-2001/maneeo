import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/application/billing_workspace_controller.dart';
import 'package:maneeo/features/billing/application/checkout_controller.dart';
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/billing/presentation/billing_page.dart';
import 'package:maneeo/features/billing/presentation/workspace/draft_sync_status.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/offline/application/connectivity_monitor.dart';
import 'package:maneeo/features/offline/application/draft_sync_controller.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';

Bill _draft({
  String id = 'b-1',
  int? number = 1,
  DraftSyncState syncState = DraftSyncState.synced,
  String? displayName,
  int totalPaise = 2500,
}) {
  return Bill(
    id: id,
    number: number,
    status: BillStatus.draft,
    localOrdinal: 1,
    syncState: syncState,
    displayName: displayName,
    version: 1,
    lines: [
      BillLine(
        id: 'l-$id',
        billId: id,
        productId: 'p-1',
        productName: 'Good Day Biscuit',
        sellingOptionId: 'opt-1',
        sellingOptionLabel: 'piece',
        baseUnitsPerInputUnit: 1,
        baseQuantity: 1,
        unitPricePaise: totalPaise,
        pricedBaseQuantity: 1,
        lineTotalPaise: totalPaise,
        createdAt: DateTime.utc(2026, 10, 1),
        sellingOptionKind: SellingOptionKind.fixed,
        productBaseUnit: BaseUnit.piece,
      ),
    ],
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
  );
}

class _FakeConnectivity implements ConnectivityMonitor {
  _FakeConnectivity({required this.online});

  final bool online;

  @override
  Stream<bool> get onlineHints => Stream<bool>.value(online);

  @override
  Future<bool> get currentHint async => online;
}

class _FakeDraftSyncController extends DraftSyncController {
  _FakeDraftSyncController({this.isSynchronizing = false});

  final bool isSynchronizing;
  int manualRetryRuns = 0;
  final List<DraftSyncReason> reasons = [];

  @override
  DraftSyncStatus build() => DraftSyncStatus(isSynchronizing: isSynchronizing);

  @override
  Future<DraftSyncRunResult> synchronize({
    required DraftSyncReason reason,
    String? billId,
  }) async {
    reasons.add(reason);
    if (reason == DraftSyncReason.manualRetry) manualRetryRuns++;
    return DraftSyncRunResult(reason: reason);
  }
}

class _FakeBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  _FakeBillingRepo(this.drafts);

  List<Bill> drafts;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      BillPage(items: drafts);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCatalogReader implements ProductRepository, BillingCatalogReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerRepo implements CustomerRepository {
  @override
  Future<Customer?> lookupByPhone(String phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileRepo implements PaymentProfileRepository {
  @override
  Future<StorePaymentProfile> getProfile() async =>
      const StorePaymentProfile(version: 1, upiVpa: null, upiPayeeName: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

StoreMembershipSummary _store() => StoreMembershipSummary(
  storeId: 's-1',
  storeName: 'Test Store',
  isOwner: true,
  roles: const {},
  permissions: const {
    'billing.read',
    'billing.create',
    'billing.update',
    'billing.complete',
    'billing.cancel',
  },
  membershipStatus: 'active',
  membershipVersion: 1,
  createdAt: DateTime.utc(2026, 1, 1),
);

SessionReady _session({OfflineAccess offlineAccess = OfflineAccess.writable}) {
  return SessionReady(
    user: UserProfile(
      id: 'u-1',
      firebaseUid: 'uid-1',
      phoneNumber: '+919876543210',
      displayName: 'Test User',
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
    selectedStore: _store(),
    allStores: [_store()],
    offlineAccess: offlineAccess,
  );
}

class _StaticSessionController extends SessionController {
  _StaticSessionController(this._state);

  final SessionState _state;

  @override
  SessionState build() => _state;
}

Widget _wrap({
  required Widget child,
  required bool online,
  required List<Bill> drafts,
  OfflineAccess offlineAccess = OfflineAccess.writable,
  bool isSynchronizing = false,
  _FakeDraftSyncController? syncController,
}) {
  final billingRepo = _FakeBillingRepo(drafts);
  final catalogReader = _FakeCatalogReader();
  return ProviderScope(
    overrides: [
      autoSuggestEnabledProvider.overrideWithValue(false),
      connectivityMonitorProvider.overrideWithValue(
        _FakeConnectivity(online: online),
      ),
      sessionControllerProvider.overrideWith(
        () => _StaticSessionController(_session(offlineAccess: offlineAccess)),
      ),
      draftSyncControllerProvider.overrideWith(
        () =>
            syncController ??
            _FakeDraftSyncController(isSynchronizing: isSynchronizing),
      ),
      billingRepositoryProvider.overrideWithValue(billingRepo),
      billingCatalogReaderProvider.overrideWithValue(catalogReader),
      productRepositoryProvider.overrideWithValue(catalogReader),
      customerRepositoryProvider.overrideWithValue(_FakeCustomerRepo()),
      paymentProfileRepositoryProvider.overrideWithValue(_FakeProfileRepo()),
      checkoutControllerProvider.overrideWith(
        () => CheckoutController(
          billingRepository: billingRepo,
          customerRepository: _FakeCustomerRepo(),
          paymentProfileRepository: _FakeProfileRepo(),
        ),
      ),
      billingWorkspaceControllerProvider.overrideWith(
        () => BillingWorkspaceController(
          billingRepository: billingRepo,
          catalogReader: catalogReader,
        ),
      ),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  group('resolveDraftSyncStatus', () {
    DraftSyncStatusDisplay resolve({
      bool isOffline = false,
      bool isSavingLocally = false,
      bool isSynchronizing = false,
      bool hasPendingLocalWork = false,
      bool needsAttention = false,
      bool authorizationExpired = false,
    }) {
      return resolveDraftSyncStatus(
        isOffline: isOffline,
        isSavingLocally: isSavingLocally,
        isSynchronizing: isSynchronizing,
        hasPendingLocalWork: hasPendingLocalWork,
        needsAttention: needsAttention,
        authorizationExpired: authorizationExpired,
      );
    }

    test('a conflicted draft always wins and offers a retry', () {
      final display = resolve(
        needsAttention: true,
        isOffline: true,
        hasPendingLocalWork: true,
      );
      expect(display.label, 'Needs attention');
      expect(display.tone, DraftSyncTone.attention);
      expect(display.canRetry, isTrue);
    });

    test('an expired authorization asks the cashier to reconnect', () {
      final display = resolve(authorizationExpired: true, isOffline: true);
      expect(display.label, draftSyncReconnectHint);
      expect(display.canRetry, isFalse);
    });

    test('a Drift transaction shows Saving locally', () {
      expect(resolve(isSavingLocally: true).label, 'Saving locally');
    });

    test('offline is shown, and retries by itself on reconnect', () {
      final display = resolve(isOffline: true);
      expect(display.label, 'Offline');
      expect(display.tone, DraftSyncTone.offline);
      expect(display.canRetry, isFalse);
      expect(display.isVisibleToCashier, isTrue);
    });

    test('pending work while online is background work, hidden', () {
      final display = resolve(hasPendingLocalWork: true);
      expect(display.label, 'Waiting to sync');
      expect(display.canRetry, isFalse);
      expect(display.isVisibleToCashier, isFalse);
    });

    test('saving and synced are hidden; refusal and expiry are shown', () {
      expect(resolve(isSavingLocally: true).isVisibleToCashier, isFalse);
      expect(resolve().isVisibleToCashier, isFalse);
      expect(resolve(needsAttention: true).isVisibleToCashier, isTrue);
      expect(resolve(authorizationExpired: true).isVisibleToCashier, isTrue);
    });

    test('clean work while online is Synced with no retry', () {
      final display = resolve();
      expect(display.label, 'Synced');
      expect(display.tone, DraftSyncTone.synced);
      expect(display.canRetry, isFalse);
    });
  });

  group('DraftSyncStatusView', () {
    Future<void> pumpView(
      WidgetTester tester, {
      required DraftSyncStatusDisplay display,
      String? hint,
      VoidCallback? onRetry,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DraftSyncStatusView(
              display: display,
              hint: hint,
              onRetry: onRetry,
            ),
          ),
        ),
      );
    }

    testWidgets('renders the label, checkout hint and retry action', (
      tester,
    ) async {
      var retries = 0;
      await pumpView(
        tester,
        display: const DraftSyncStatusDisplay(
          label: 'Waiting to sync',
          tone: DraftSyncTone.pending,
          canRetry: true,
        ),
        hint: draftSyncCheckoutHint,
        onRetry: () => retries++,
      );

      expect(find.text('Waiting to sync'), findsOneWidget);
      expect(find.text(draftSyncCheckoutHint), findsOneWidget);
      expect(find.byKey(draftSyncRetryKey), findsOneWidget);

      await tester.tap(find.byKey(draftSyncRetryKey));
      expect(retries, 1);
    });

    testWidgets('a synced strip shows no hint and no retry', (tester) async {
      await pumpView(
        tester,
        display: const DraftSyncStatusDisplay(
          label: 'Synced',
          tone: DraftSyncTone.synced,
        ),
      );

      expect(find.text('Synced'), findsOneWidget);
      expect(find.byKey(draftSyncHintKey), findsNothing);
      expect(find.byKey(draftSyncRetryKey), findsNothing);
    });
  });

  group('DraftSyncStatusMarker', () {
    Future<void> pumpMarker(WidgetTester tester, Bill bill) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DraftSyncStatusMarker(bill: bill, showLabel: true),
          ),
        ),
      );
    }

    testWidgets('a pending draft renders no marker', (tester) async {
      await pumpMarker(tester, _draft(syncState: DraftSyncState.pending));
      expect(find.byKey(draftSyncMarkerKey('b-1')), findsNothing);
    });

    testWidgets('a conflicted draft shows Needs attention', (tester) async {
      await pumpMarker(tester, _draft(syncState: DraftSyncState.conflicted));
      expect(find.text('Needs attention'), findsOneWidget);
    });

    testWidgets('a synced draft renders no marker', (tester) async {
      await pumpMarker(tester, _draft());
      expect(find.byKey(draftSyncMarkerKey('b-1')), findsNothing);
    });
  });

  group('BillingPage offline draft workflow', () {
    testWidgets('offline shows Offline plus the checkout reason', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(child: const BillingPage(), online: false, drafts: [_draft()]),
      );
      await tester.pumpAndSettle();

      expect(find.text('Offline'), findsOneWidget);
      expect(find.text(draftSyncCheckoutHint), findsOneWidget);
      expect(find.byKey(draftSyncRetryKey), findsNothing);
    });

    testWidgets('an online pending draft syncs without telling the cashier', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          child: const BillingPage(),
          online: true,
          drafts: [_draft(syncState: DraftSyncState.pending)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(draftSyncStatusKey), findsNothing);
      expect(find.text('Waiting to sync'), findsNothing);
      expect(find.byKey(draftSyncMarkerKey('b-1')), findsNothing);
    });

    testWidgets('a conflicted draft needs attention', (tester) async {
      await tester.pumpWidget(
        _wrap(
          child: const BillingPage(),
          online: true,
          drafts: [_draft(syncState: DraftSyncState.conflicted)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Needs attention'), findsWidgets);
    });

    testWidgets('an expired cached window is read only', (tester) async {
      await tester.pumpWidget(
        _wrap(
          child: const BillingPage(),
          online: false,
          offlineAccess: OfflineAccess.readOnlyExpired,
          drafts: [_draft()],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(draftSyncReconnectHint), findsWidgets);
    });

    testWidgets('clean online work shows no sync strip', (tester) async {
      await tester.pumpWidget(
        _wrap(child: const BillingPage(), online: true, drafts: [_draft()]),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(draftSyncStatusKey), findsNothing);
      expect(find.text('Synced'), findsNothing);
    });

    testWidgets('Retry sync on a refused bill schedules a manual run', (
      tester,
    ) async {
      final syncController = _FakeDraftSyncController();
      await tester.pumpWidget(
        _wrap(
          child: const BillingPage(),
          online: true,
          drafts: [_draft(syncState: DraftSyncState.conflicted)],
          syncController: syncController,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(draftSyncRetryKey));
      await tester.pumpAndSettle();

      expect(syncController.manualRetryRuns, 1);
    });

    testWidgets('an unsynchronized draft has a device-local label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          child: const BillingPage(),
          online: true,
          drafts: [
            _draft(id: 'b-1', number: null, syncState: DraftSyncState.pending),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // No server number yet: the cashier sees the device-local ordinal.
      expect(find.textContaining('New bill 1'), findsWidgets);
      expect(find.textContaining('Bill #'), findsNothing);
    });

    testWidgets('a recovered draft keeps its recovered label', (tester) async {
      await tester.pumpWidget(
        _wrap(
          child: const BillingPage(),
          online: true,
          drafts: [
            _draft(
              id: 'b-2',
              number: null,
              syncState: DraftSyncState.pending,
              displayName: 'Recovered New bill 2',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Recovered New bill 2'), findsWidgets);
    });
  });
}
