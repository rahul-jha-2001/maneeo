import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inactive_products_page.dart';
import 'package:unknown/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:unknown/features/inventory/presentation/inventory_page.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/inventory/presentation/receive_stock_page.dart';
import 'package:unknown/features/inventory/presentation/stock_correction_sheet.dart';
import 'package:unknown/features/offline/application/connectivity_monitor.dart';
import 'package:unknown/features/offline/application/offline_providers.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:unknown/features/sync/application/sync_controller.dart';
import 'package:unknown/features/sync/application/sync_providers.dart';

import 'inventory_page_test.dart' show FakeProductRepository, product;

class _FakeConnectivity implements ConnectivityMonitor {
  _FakeConnectivity({required this.online});

  final bool online;

  @override
  Stream<bool> get onlineHints => Stream<bool>.value(online);

  @override
  Future<bool> get currentHint async => online;
}

class _StaticSessionController extends SessionController {
  _StaticSessionController(this._state);

  final SessionState _state;

  @override
  SessionState build() => _state;
}

class _FakeSyncController extends SyncController {
  _FakeSyncController(this._stockSyncedAt);

  final DateTime? _stockSyncedAt;

  @override
  SyncState build() =>
      SyncState(stock: DatasetSyncState(lastSyncedAt: _stockSyncedAt));
}

SessionReady _session({OfflineAccess offlineAccess = OfflineAccess.writable}) {
  final store = StoreMembershipSummary(
    storeId: 's-1',
    storeName: 'Test Store',
    isOwner: true,
    roles: const {},
    permissions: const {
      'catalog.read',
      'catalog.write',
      'inventory.read',
      'inventory.adjust',
    },
    membershipStatus: 'active',
    membershipVersion: 1,
    createdAt: DateTime.utc(2026, 1, 1),
  );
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
    selectedStore: store,
    allStores: [store],
    offlineAccess: offlineAccess,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required Widget child,
  required bool online,
  OfflineAccess offlineAccess = OfflineAccess.writable,
  required FakeProductRepository repository,
  DateTime? stockSyncedAt,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        productRepositoryProvider.overrideWithValue(repository),
        sessionControllerProvider.overrideWith(
          () =>
              _StaticSessionController(_session(offlineAccess: offlineAccess)),
        ),
        connectivityMonitorProvider.overrideWithValue(
          _FakeConnectivity(online: online),
        ),
        syncControllerProvider.overrideWith(
          () => _FakeSyncController(stockSyncedAt),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _continueToSellingOptions(WidgetTester tester) async {
  final button = find.widgetWithText(FilledButton, 'Next: Selling options');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  group('inventory offline guard', () {
    test('blocks offline or expired authorization, allows online writable', () {
      expect(
        inventoryWritesBlocked(
          offline: true,
          offlineAccess: OfflineAccess.writable,
        ),
        isTrue,
      );
      expect(
        inventoryWritesBlocked(
          offline: false,
          offlineAccess: OfflineAccess.readOnlyExpired,
        ),
        isTrue,
      );
      expect(
        inventoryWritesBlocked(
          offline: false,
          offlineAccess: OfflineAccess.writable,
        ),
        isFalse,
      );
      expect(
        inventoryWritesBlocked(offline: false, offlineAccess: null),
        isFalse,
      );
    });

    test('an unsettled hint is never treated as offline', () {
      expect(isOfflineHint(const AsyncLoading()), isFalse);
      expect(
        isOfflineHint(AsyncError(Exception('no plugin'), StackTrace.empty)),
        isFalse,
      );
      expect(isOfflineHint(const AsyncData(false)), isTrue);
      expect(isOfflineHint(const AsyncData(true)), isFalse);
    });

    test('formats the cached stock caption', () {
      expect(
        formatCachedStockLabel(DateTime(2026, 10, 18, 14, 5)),
        'Last checked 14:05',
      );
    });

    test('the cached caption only appears offline with a sync time', () {
      final when = DateTime(2026, 10, 18, 14, 5);
      expect(
        shouldShowCachedStockLabel(writesBlocked: true, syncedAt: when),
        isTrue,
      );
      expect(
        shouldShowCachedStockLabel(writesBlocked: false, syncedAt: when),
        isFalse,
      );
      expect(
        shouldShowCachedStockLabel(writesBlocked: true, syncedAt: null),
        isFalse,
      );
    });
  });

  group('InventoryPage read-only offline', () {
    testWidgets(
      'keeps cached products, stock and price while blocking writes',
      (tester) async {
        final repository = FakeProductRepository([
          product(name: 'Rice', barcode: '111', stock: 10),
        ]);
        await _pump(
          tester,
          child: const InventoryPage(),
          online: false,
          repository: repository,
          stockSyncedAt: DateTime(2026, 10, 18, 14, 5),
        );

        // Cached data stays readable.
        expect(find.text('Rice'), findsOneWidget);
        expect(find.textContaining('10'), findsWidgets);
        expect(find.textContaining('₹10.00'), findsWidgets);
        expect(find.text('Last checked 14:05'), findsOneWidget);

        // The read-only banner and its exact copy.
        expect(find.byKey(inventoryOfflineNoticeKey), findsOneWidget);
        expect(find.text(inventoryOfflineMutationMessage), findsOneWidget);

        // Mutation entry points are gone before any repository call.
        expect(find.byKey(addProductButtonKey), findsNothing);
        expect(find.byKey(const ValueKey('add-stock-rice-id')), findsNothing);
        final scanButton = tester.widget<IconButton>(
          find.byKey(inventoryScanButtonKey),
        );
        expect(scanButton.onPressed, isNull);

        // Read-only history is still reachable.
        expect(find.byKey(const ValueKey('ledger-rice-id')), findsOneWidget);

        // Tapping the tile does not open the editor.
        await tester.tap(find.text('Rice'));
        await tester.pumpAndSettle();
        expect(find.byType(ProductFormPage), findsNothing);
        expect(repository.adjustments, isEmpty);
        expect(repository.updatedProducts, isEmpty);
      },
    );

    testWidgets('an expired cached window blocks writes while online', (
      tester,
    ) async {
      final repository = FakeProductRepository([product(name: 'Rice')]);
      await _pump(
        tester,
        child: const InventoryPage(),
        online: true,
        offlineAccess: OfflineAccess.readOnlyExpired,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsOneWidget);
      expect(find.byKey(addProductButtonKey), findsNothing);
    });

    testWidgets('returning online restores permission-based controls', (
      tester,
    ) async {
      final repository = FakeProductRepository([
        product(name: 'Rice', barcode: '111', stock: 10),
      ]);
      await _pump(
        tester,
        child: const InventoryPage(),
        online: true,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsNothing);
      expect(find.byKey(addProductButtonKey), findsOneWidget);
      expect(find.byKey(const ValueKey('add-stock-rice-id')), findsOneWidget);
      expect(find.byKey(const ValueKey('cached-stock-rice-id')), findsNothing);
      final scanButton = tester.widget<IconButton>(
        find.byKey(inventoryScanButtonKey),
      );
      expect(scanButton.onPressed, isNotNull);

      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductFormPage), findsOneWidget);
    });
  });

  group('ProductFormPage read-only offline', () {
    testWidgets('cannot save or deactivate while offline', (tester) async {
      final existing = product(name: 'Rice', barcode: '111', stock: 10);
      final repository = FakeProductRepository([existing]);
      await _pump(
        tester,
        child: ProductFormPage(product: existing),
        online: false,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsOneWidget);
      final deactivate = tester.widget<IconButton>(
        find.byKey(const ValueKey('deactivate-product-button')),
      );
      expect(deactivate.onPressed, isNull);

      await _continueToSellingOptions(tester);

      final save = tester.widget<FilledButton>(find.byKey(saveProductKey));
      expect(save.onPressed, isNull);
      expect(repository.updatedProducts, isEmpty);
      expect(repository.createdDrafts, isEmpty);
    });

    testWidgets('restores save and deactivate when online', (tester) async {
      final existing = product(name: 'Rice', barcode: '111', stock: 10);
      final repository = FakeProductRepository([existing]);
      await _pump(
        tester,
        child: ProductFormPage(product: existing),
        online: true,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsNothing);
      final deactivate = tester.widget<IconButton>(
        find.byKey(const ValueKey('deactivate-product-button')),
      );
      expect(deactivate.onPressed, isNotNull);

      await _continueToSellingOptions(tester);
      final save = tester.widget<FilledButton>(find.byKey(saveProductKey));
      expect(save.onPressed, isNotNull);
    });
  });

  group('ReceiveStockPage read-only offline', () {
    testWidgets('cannot receive or correct while offline', (tester) async {
      final existing = product(name: 'Rice', barcode: '111', stock: 10);
      final repository = FakeProductRepository([existing]);
      await _pump(
        tester,
        child: ReceiveStockPage(product: existing),
        online: false,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsOneWidget);
      final submit = tester.widget<FilledButton>(
        find.byKey(receiveStockSubmitKey),
      );
      expect(submit.onPressed, isNull);
      final correctInstead = tester.widget<TextButton>(
        find.byKey(receiveStockCorrectInsteadKey),
      );
      expect(correctInstead.onPressed, isNull);
      expect(repository.receivedReceipts, isEmpty);
    });

    testWidgets('restores receive when online', (tester) async {
      final existing = product(name: 'Rice', barcode: '111', stock: 10);
      final repository = FakeProductRepository([existing]);
      await _pump(
        tester,
        child: ReceiveStockPage(product: existing),
        online: true,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsNothing);
      final submit = tester.widget<FilledButton>(
        find.byKey(receiveStockSubmitKey),
      );
      expect(submit.onPressed, isNotNull);
    });
  });

  group('StockCorrectionSheet read-only offline', () {
    testWidgets('cannot submit a correction while offline', (tester) async {
      final existing = product(name: 'Rice', barcode: '111', stock: 10);
      final repository = FakeProductRepository([existing]);
      await _pump(
        tester,
        child: StockCorrectionSheet(product: existing),
        online: false,
        repository: repository,
      );

      expect(find.byKey(inventoryOfflineNoticeKey), findsOneWidget);
      final submit = tester.widget<FilledButton>(
        find.byKey(correctionSubmitKey),
      );
      expect(submit.onPressed, isNull);
      expect(repository.adjustments, isEmpty);
    });

    testWidgets('restores submit when online', (tester) async {
      final existing = product(name: 'Rice', barcode: '111', stock: 10);
      final repository = FakeProductRepository([existing]);
      await _pump(
        tester,
        child: StockCorrectionSheet(product: existing),
        online: true,
        repository: repository,
      );

      final submit = tester.widget<FilledButton>(
        find.byKey(correctionSubmitKey),
      );
      expect(submit.onPressed, isNotNull);
    });
  });

  group('InactiveProductsPage read-only offline', () {
    Product inactive() =>
        product(name: 'Rice').copyWith(isActive: false, deactivatedAt: null);

    testWidgets('cannot restore a product while offline', (tester) async {
      final repository = FakeProductRepository([inactive()]);
      await _pump(
        tester,
        child: const InactiveProductsPage(),
        online: false,
        repository: repository,
      );

      expect(find.text('Rice'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('restore-product-rice-id')),
        findsNothing,
      );
    });

    testWidgets('restores the action when online', (tester) async {
      final repository = FakeProductRepository([inactive()]);
      await _pump(
        tester,
        child: const InactiveProductsPage(),
        online: true,
        repository: repository,
      );

      expect(
        find.byKey(const ValueKey('restore-product-rice-id')),
        findsOneWidget,
      );
    });
  });
}
