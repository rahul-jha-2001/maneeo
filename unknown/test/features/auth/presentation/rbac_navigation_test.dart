import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inventory_page.dart';

class _CustomSessionController extends SessionController {
  _CustomSessionController({required this.sessionState});

  final SessionReady sessionState;

  @override
  SessionState build() => sessionState;
}

void main() {
  final testUser = UserProfile(
    id: 'u-1',
    firebaseUid: 'fb-1',
    phoneNumber: '+919977636633',
    displayName: 'Test Staff',
    isActive: true,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  testWidgets(
    'Inventory-only staff launches Inventory from Home and Back returns Home',
    (tester) async {
      final session = SessionReady(
        user: testUser,
        selectedStore: StoreMembershipSummary(
          storeId: 's-1',
          storeName: 'Test Store',
          isOwner: false,
          roles: const {'inventory'},
          permissions: const {'inventory.read', 'catalog.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.now(),
        ),
        allStores: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(
              _EmptyProductRepository(),
            ),
            sessionControllerProvider.overrideWith(
              () => _CustomSessionController(sessionState: session),
            ),
          ],
          child: const UnknownApp(),
        ),
      );

      expect(find.text('Test Store'), findsOneWidget);
      expect(find.text('INVENTORY'), findsOneWidget);
      expect(find.text('Products and stock'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(InventoryPage), findsNothing);
      expect(find.byType(BillingPage), findsNothing);

      await tester.tap(find.text('Inventory'));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryPage), findsOneWidget);

      final workspaceScaffold = find.ancestor(
        of: find.byType(InventoryPage),
        matching: find.byType(Scaffold),
      );
      expect(workspaceScaffold, findsOneWidget);
      expect(
        tester.widget<Scaffold>(workspaceScaffold).backgroundColor,
        AppColors.canvas,
      );
      expect(find.widgetWithText(AppBar, 'Inventory'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Products and stock'), findsOneWidget);
      expect(find.byType(InventoryPage), findsNothing);
    },
  );

  testWidgets(
    'Cashier-only staff launches Billing from Home and Back returns Home',
    (tester) async {
      final session = SessionReady(
        user: testUser,
        selectedStore: StoreMembershipSummary(
          storeId: 's-1',
          storeName: 'Test Store',
          isOwner: false,
          roles: const {'cashier'},
          permissions: const {'billing.read', 'catalog.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.now(),
        ),
        allStores: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(
              _EmptyBillingRepository(),
            ),
            billingScannerBuilderProvider.overrideWithValue(
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
            ),
            sessionControllerProvider.overrideWith(
              () => _CustomSessionController(sessionState: session),
            ),
          ],
          child: const UnknownApp(),
        ),
      );

      expect(find.text('Test Store'), findsOneWidget);
      expect(find.text('CASHIER'), findsOneWidget);
      expect(find.text('Scan items and create a bill'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BillingPage), findsNothing);
      expect(find.byType(InventoryPage), findsNothing);

      await tester.tap(find.text('Billing'));
      await tester.pumpAndSettle();
      expect(find.byType(BillingPage), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(BillingPage),
          matching: find.byType(SafeArea),
        ),
        findsNothing,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Scan items and create a bill'), findsOneWidget);
      expect(find.byType(BillingPage), findsNothing);
    },
  );

  testWidgets(
    'Staff lacking catalog.write and inventory.adjust cannot see mutation controls',
    (tester) async {
      final session = SessionReady(
        user: testUser,
        selectedStore: StoreMembershipSummary(
          storeId: 's-1',
          storeName: 'Test Store',
          isOwner: false,
          roles: const {'inventory'},
          permissions: const {'inventory.read', 'catalog.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.now(),
        ),
        allStores: const [],
      );

      final dummyProduct = Product(
        id: 'p-1',
        name: 'Sugar Packet',
        barcode: null,
        baseUnit: BaseUnit.piece,
        costPricePaise: 1000,
        defaultSellingPricePaise: 1200,
        stockBaseQuantity: 10,
        sellingOptions: const [],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(
              _SingleProductRepository(product: dummyProduct),
            ),
            sessionControllerProvider.overrideWith(
              () => _CustomSessionController(sessionState: session),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: InventoryPage())),
        ),
      );

      await tester.pumpAndSettle();

      // Add product button must NOT be present
      expect(find.byKey(addProductButtonKey), findsNothing);

      // Add stock button must NOT be present
      expect(find.byKey(const ValueKey('add-stock-p-1')), findsNothing);

      // History button IS present (requires only inventory.read)
      expect(find.byKey(const ValueKey('ledger-p-1')), findsOneWidget);
    },
  );

  testWidgets(
    'Staff lacking billing.cancel and billing.complete cannot see complete/cancel buttons',
    (tester) async {
      final session = SessionReady(
        user: testUser,
        selectedStore: StoreMembershipSummary(
          storeId: 's-1',
          storeName: 'Test Store',
          isOwner: false,
          roles: const {'cashier'},
          permissions: const {
            'billing.read',
            'billing.create',
            'billing.update',
          },
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.now(),
        ),
        allStores: const [],
      );

      final dummyBill = Bill(
        id: 'b-1',
        number: 101,
        status: BillStatus.draft,
        lines: const [],
        version: 1,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(
              _SingleBillRepository(bill: dummyBill),
            ),
            billingScannerBuilderProvider.overrideWithValue(
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
            ),
            sessionControllerProvider.overrideWith(
              () => _CustomSessionController(sessionState: session),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );

      await tester.pumpAndSettle();

      // Complete is disabled and Cancel is not present as a direct screen button
      final payButton = tester.widget<FilledButton>(
        find.byKey(completeBillButtonKey),
      );
      expect(payButton.onPressed, isNull);
      expect(find.byKey(cancelBillButtonKey), findsNothing);
    },
  );
}

final class _EmptyProductRepository implements ProductRepository {
  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) => throw UnimplementedError('changeBarcode');

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('deactivateProduct');

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('restoreProduct');

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('permanentlyDeleteUnusedProduct');

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async => const [];

  @override
  Stream<List<Product>> watchProducts({String query = ''}) =>
      Stream.value(const []);

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) => throw UnsupportedError('Not used');

  @override
  Future<Product> createProduct(ProductDraft draft, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Product?> findByBarcode(String barcode) async => null;

  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<List<StockTransaction>> listStockTransactions(
    String productId,
  ) async => const [];

  @override
  Future<Product> updateProduct(Product product, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async =>
      const UnknownBarcodeResolution();

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used');
}

final class _SingleProductRepository implements ProductRepository {
  _SingleProductRepository({required this.product});
  final Product product;

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) => throw UnimplementedError('changeBarcode');

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('deactivateProduct');

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('restoreProduct');

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('permanentlyDeleteUnusedProduct');

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async => [product];

  @override
  Stream<List<Product>> watchProducts({String query = ''}) =>
      Stream.value([product]);

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) => throw UnsupportedError('Not used');

  @override
  Future<Product> createProduct(ProductDraft draft, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Product?> findByBarcode(String barcode) async => null;

  @override
  Future<Product?> getById(String id) async => product;

  @override
  Future<List<StockTransaction>> listStockTransactions(
    String productId,
  ) async => const [];

  @override
  Future<Product> updateProduct(Product product, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async =>
      const UnknownBarcodeResolution();

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used');
}

final class _EmptyBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      const BillPage(items: []);

  @override
  Future<Bill?> getById(String billId) async => null;

  @override
  Future<Bill> createDraft({required String idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _SingleBillRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  _SingleBillRepository({required this.bill});
  final Bill bill;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      BillPage(items: [bill]);

  @override
  Future<Bill?> getById(String billId) async => bill;

  @override
  Future<Bill> createDraft({required String idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
