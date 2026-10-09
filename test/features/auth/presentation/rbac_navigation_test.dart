import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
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
    'Inventory-only staff sees only Inventory destination and INVENTORY badge',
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

      expect(find.text('INVENTORY'), findsOneWidget);
      // Exactly 1 destination means no NavigationBar (requires >= 2)
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(InventoryPage), findsOneWidget);
      expect(find.byType(BillingPage), findsNothing);
    },
  );

  testWidgets(
    'Cashier-only staff sees only Billing destination and CASHIER badge',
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
              (_) => const SizedBox.shrink(),
            ),
            sessionControllerProvider.overrideWith(
              () => _CustomSessionController(sessionState: session),
            ),
          ],
          child: const UnknownApp(),
        ),
      );

      expect(find.text('CASHIER'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BillingPage), findsOneWidget);
      expect(find.byType(InventoryPage), findsNothing);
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
              (_) => const SizedBox.shrink(),
            ),
            sessionControllerProvider.overrideWith(
              () => _CustomSessionController(sessionState: session),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: BillingPage())),
        ),
      );

      await tester.pumpAndSettle();

      // Complete and Cancel buttons must NOT be present
      expect(find.byKey(completeBillButtonKey), findsNothing);
      expect(find.byKey(cancelBillButtonKey), findsNothing);
    },
  );
}

final class _EmptyProductRepository implements ProductRepository {
  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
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
}

final class _SingleProductRepository implements ProductRepository {
  _SingleProductRepository({required this.product});
  final Product product;

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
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
}

final class _EmptyBillingRepository implements BillingRepository {
  @override
  Stream<List<Bill>> watchDrafts() => Stream.value(const []);

  @override
  Future<List<Bill>> listDrafts() async => const [];

  @override
  Future<Bill?> getById(String id) async => null;

  @override
  Future<Bill> addLine(AddBillLine input, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> cancelDraft(String billId, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> completeBill(String billId, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> createDraft({String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> updateLineQuantity({
    required String lineId,
    required int baseQuantity,
    String? idempotencyKey,
  }) => throw UnsupportedError('Not used');

  @override
  Future<Bill> removeLine(String lineId, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');
}

final class _SingleBillRepository implements BillingRepository {
  _SingleBillRepository({required this.bill});
  final Bill bill;

  @override
  Stream<List<Bill>> watchDrafts() => Stream.value([bill]);

  @override
  Future<List<Bill>> listDrafts() async => [bill];

  @override
  Future<Bill?> getById(String id) async => bill;

  @override
  Future<Bill> addLine(AddBillLine input, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> cancelDraft(String billId, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> completeBill(String billId, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> createDraft({String? idempotencyKey}) =>
      throw UnsupportedError('Not used');

  @override
  Future<Bill> updateLineQuantity({
    required String lineId,
    required int baseQuantity,
    String? idempotencyKey,
  }) => throw UnsupportedError('Not used');

  @override
  Future<Bill> removeLine(String lineId, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used');
}
