import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/inventory/presentation/below_zero_products_page.dart';
import 'package:maneeo/features/inventory/presentation/inventory_page.dart';
import 'package:maneeo/features/inventory/presentation/receive_stock_page.dart';
import 'package:maneeo/features/offline/application/connectivity_monitor.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/l10n/app_localizations_en.dart';

import '../../../support/compact_device.dart';
import 'inventory_page_test.dart' show FakeProductRepository, product;

class _SessionController extends SessionController {
  _SessionController(this._state);
  final SessionState _state;

  @override
  SessionState build() => _state;
}

class _FixedConnectivity implements ConnectivityMonitor {
  _FixedConnectivity({required this.online});
  final bool online;

  @override
  Stream<bool> get onlineHints => Stream<bool>.value(online);

  @override
  Future<bool> get currentHint async => online;
}

class _FailingNegativeListRepository implements ProductRepository {
  _FailingNegativeListRepository(List<Product> products)
    : _inner = FakeProductRepository(products);

  final FakeProductRepository _inner;
  bool shouldFail = true;

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async {
    if (status == ProductListStatus.negative && shouldFail) {
      throw const NetworkUnavailableException();
    }
    return _inner.listProducts(
      query: query,
      limit: limit,
      offset: offset,
      status: status,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SessionState _session({Set<String>? permissions, bool isOwner = true}) =>
    SessionReady(
      user: UserProfile(
        id: 'u-1',
        firebaseUid: 'fb-1',
        phoneNumber: '+919800000000',
        displayName: 'Owner',
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 's-1',
        storeName: 'Store',
        isOwner: isOwner,
        roles: const {},
        permissions:
            permissions ??
            const {
              'store.read',
              'catalog.read',
              'catalog.write',
              'inventory.read',
              'inventory.adjust',
            },
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
      allStores: const [],
    );

Widget _app(
  ProductRepository repository,
  Widget home, {
  SessionState? session,
  bool online = true,
}) {
  return ProviderScope(
    overrides: [
      productRepositoryProvider.overrideWithValue(repository),
      sessionControllerProvider.overrideWith(
        () => _SessionController(session ?? _session()),
      ),
      connectivityMonitorProvider.overrideWithValue(
        _FixedConnectivity(online: online),
      ),
    ],
    child: MaterialApp(home: home),
  );
}

void main() {
  final l10n = AppLocalizationsEn();

  testWidgets(
    'lists below-zero products with Task 5 formatting and error colour',
    (tester) async {
      final rice = product(
        name: 'Basmati Rice',
        baseUnit: BaseUnit.gram,
        stock: -2300,
      );
      final soap = product(
        name: 'Bath Soap',
        baseUnit: BaseUnit.piece,
        stock: -1,
      );
      final ok = product(name: 'Sugar', baseUnit: BaseUnit.gram, stock: 500);
      final repo = FakeProductRepository([rice, soap, ok]);

      await tester.pumpWidget(_app(repo, const BelowZeroProductsPage()));
      await tester.pumpAndSettle();

      expect(find.text('Basmati Rice'), findsOneWidget);
      expect(find.text('Bath Soap'), findsOneWidget);
      expect(find.text('Sugar'), findsNothing);

      final riceStockFinder = find.text('-2.3 kg');
      final soapStockFinder = find.text('-1 item');
      expect(riceStockFinder, findsOneWidget);
      expect(soapStockFinder, findsOneWidget);

      final theme = Theme.of(tester.element(riceStockFinder));
      expect(
        tester.widget<Text>(riceStockFinder).style?.color,
        theme.colorScheme.error,
      );
      expect(
        tester.widget<Text>(soapStockFinder).style?.color,
        theme.colorScheme.error,
      );
    },
  );

  testWidgets('Receive stock action opens ReceiveStockPage for the product', (
    tester,
  ) async {
    final soap = product(
      name: 'Bath Soap',
      baseUnit: BaseUnit.piece,
      stock: -4,
    );
    final repo = FakeProductRepository([soap]);

    await tester.pumpWidget(_app(repo, const BelowZeroProductsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('receive-stock-${soap.id}')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveStockPage), findsOneWidget);
    final receivePage = tester.widget<ReceiveStockPage>(
      find.byType(ReceiveStockPage),
    );
    expect(receivePage.product.id, soap.id);
  });

  testWidgets('shows empty message when no products are below zero', (
    tester,
  ) async {
    final repo = FakeProductRepository([product(name: 'Soap', stock: 3)]);

    await tester.pumpWidget(_app(repo, const BelowZeroProductsPage()));
    await tester.pumpAndSettle();

    expect(find.text(l10n.belowZeroProductsEmpty), findsOneWidget);
  });

  testWidgets('shows load error and retries on Try again', (tester) async {
    final soap = product(
      name: 'Bath Soap',
      baseUnit: BaseUnit.piece,
      stock: -2,
    );
    final repo = _FailingNegativeListRepository([soap]);

    await tester.pumpWidget(_app(repo, const BelowZeroProductsPage()));
    await tester.pumpAndSettle();

    expect(find.text(l10n.belowZeroProductsLoadFailed), findsOneWidget);

    repo.shouldFail = false;
    await tester.tap(find.widgetWithText(OutlinedButton, l10n.tryAgain));
    await tester.pumpAndSettle();

    expect(find.text('Bath Soap'), findsOneWidget);
    expect(find.text('-2 items'), findsOneWidget);
  });

  testWidgets('hides Receive stock without permission or while offline', (
    tester,
  ) async {
    final soap = product(
      name: 'Bath Soap',
      baseUnit: BaseUnit.piece,
      stock: -2,
    );
    final repo = FakeProductRepository([soap]);

    await tester.pumpWidget(
      _app(
        repo,
        const BelowZeroProductsPage(),
        session: _session(
          permissions: const {'store.read', 'catalog.read', 'inventory.read'},
          isOwner: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bath Soap'), findsOneWidget);
    expect(find.byKey(ValueKey('receive-stock-${soap.id}')), findsNothing);

    await tester.pumpWidget(
      _app(repo, const BelowZeroProductsPage(), online: false),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bath Soap'), findsOneWidget);
    expect(find.byKey(ValueKey('receive-stock-${soap.id}')), findsNothing);
  });

  testWidgets('inventory page opens Below zero page next to inactive button', (
    tester,
  ) async {
    final soap = product(
      name: 'Bath Soap',
      baseUnit: BaseUnit.piece,
      stock: -3,
    );
    final repo = FakeProductRepository([soap]);

    await tester.pumpWidget(_app(repo, const Scaffold(body: InventoryPage())));
    await tester.pumpAndSettle();

    final belowZeroBox = tester.getRect(find.byKey(belowZeroProductsButtonKey));
    final inactiveBox = tester.getRect(find.byKey(inactiveProductsButtonKey));
    expect((belowZeroBox.center.dy - inactiveBox.center.dy).abs(), lessThan(4));
    expect(belowZeroBox.right, lessThanOrEqualTo(inactiveBox.left));

    await tester.tap(find.byKey(belowZeroProductsButtonKey));
    await tester.pumpAndSettle();

    expect(find.byType(BelowZeroProductsPage), findsOneWidget);
    expect(find.text('Bath Soap'), findsOneWidget);
    expect(find.text('-3 items'), findsOneWidget);
  });

  testWidgets('reopening the page refetches so a sale below zero appears', (
    tester,
  ) async {
    final sugar = product(name: 'Sugar', baseUnit: BaseUnit.gram, stock: 500);
    final repo = FakeProductRepository([sugar]);

    await tester.pumpWidget(_app(repo, const Scaffold(body: InventoryPage())));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(belowZeroProductsButtonKey));
    await tester.pumpAndSettle();
    expect(find.text(l10n.belowZeroProductsEmpty), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Simulate a checkout sale pushing Sugar below zero.
    repo.products[0] = sugar.copyWith(stockBaseQuantity: -500);

    await tester.tap(find.byKey(belowZeroProductsButtonKey));
    await tester.pumpAndSettle();

    expect(find.text('Sugar'), findsOneWidget);
    expect(find.text('-500 g'), findsOneWidget);
  });

  testWidgets('pull-to-refresh fetches newly below-zero products', (
    tester,
  ) async {
    final rice = product(
      name: 'Basmati Rice',
      baseUnit: BaseUnit.gram,
      stock: -1000,
    );
    final sugar = product(name: 'Sugar', baseUnit: BaseUnit.gram, stock: 500);
    final repo = FakeProductRepository([rice, sugar]);

    await tester.pumpWidget(_app(repo, const BelowZeroProductsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Basmati Rice'), findsOneWidget);
    expect(find.text('Sugar'), findsNothing);

    repo.products[1] = sugar.copyWith(stockBaseQuantity: -250);

    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Sugar'), findsOneWidget);
    expect(find.text('-250 g'), findsOneWidget);
  });

  testWidgets('fits 360 x 640 at 200% text', (tester) async {
    final rice = product(
      name: 'Basmati Rice',
      baseUnit: BaseUnit.gram,
      stock: -2500,
    );
    final repo = FakeProductRepository([rice]);

    await pumpCompactDevice(tester, _app(repo, const BelowZeroProductsPage()));

    expect(tester.takeException(), isNull);
    expect(find.text('Basmati Rice'), findsOneWidget);
    expect(find.text('-2.5 kg'), findsOneWidget);
  });
}
