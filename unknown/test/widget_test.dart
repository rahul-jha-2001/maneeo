import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/inventory_page.dart';

class _ReadyStaffSessionController extends SessionController {
  @override
  SessionState build() {
    return SessionReady(
      user: UserProfile(
        id: 'u1',
        firebaseUid: 'fb1',
        phoneNumber: '+919977636633',
        displayName: 'Test Staff',
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 's1',
        storeName: 'Test Store',
        isOwner: false,
        roles: const {'inventory', 'cashier'},
        permissions: const {'inventory.read', 'billing.read'},
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.now(),
      ),
      allStores: [
        StoreMembershipSummary(
          storeId: 's1',
          storeName: 'Test Store',
          isOwner: false,
          roles: const {'inventory', 'cashier'},
          permissions: const {'inventory.read', 'billing.read'},
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.now(),
        ),
      ],
    );
  }
}

class _ReadyOwnerSessionController extends SessionController {
  @override
  SessionState build() {
    return SessionReady(
      user: UserProfile(
        id: 'u1',
        firebaseUid: 'fb1',
        phoneNumber: '+919977636633',
        displayName: 'Test Owner',
        isActive: true,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 's1',
        storeName: 'Test Store',
        isOwner: true,
        roles: const {},
        permissions: const {
          'inventory.read',
          'billing.read',
          'store.users.manage',
        },
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.now(),
      ),
      allStores: [
        StoreMembershipSummary(
          storeId: 's1',
          storeName: 'Test Store',
          isOwner: true,
          roles: const {},
          permissions: const {
            'inventory.read',
            'billing.read',
            'store.users.manage',
          },
          membershipStatus: 'active',
          membershipVersion: 1,
          createdAt: DateTime.now(),
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'home navigation exposes inventory and billing destinations for staff with both roles',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(
              _EmptyProductRepository(),
            ),
            billingRepositoryProvider.overrideWithValue(
              _EmptyBillingRepository(),
            ),
            billingScannerBuilderProvider.overrideWithValue(
              (controller, analysisEnabled, onDetected) =>
                  const SizedBox.shrink(),
            ),
            sessionControllerProvider.overrideWith(
              _ReadyStaffSessionController.new,
            ),
          ],
          child: const UnknownApp(),
        ),
      );

      expect(find.text('Inventory'), findsWidgets);
      expect(find.text('Billing'), findsOneWidget);
      expect(find.byType(NavigationDestination), findsNothing);
      expect(find.text('INVENTORY + CASHIER'), findsOneWidget);
      expect(find.byType(BillingPage), findsNothing);

      await tester.tap(find.text('Billing'));
      await tester.pumpAndSettle();

      expect(find.text('No active bills'), findsOneWidget);
      expect(find.byType(BillingPage), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // The Billing/Bills/Customers cards push Inventory below the 600px
      // test viewport, so scroll it into view before tapping.
      await tester.ensureVisible(find.text('Inventory'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inventory'));
      await tester.pumpAndSettle();

      expect(find.byType(BillingPage), findsNothing);
      expect(find.byType(InventoryPage), findsOneWidget);
    },
  );

  testWidgets('home navigation exposes users tab and OWNER badge for owner', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            _EmptyProductRepository(),
          ),
          billingRepositoryProvider.overrideWithValue(
            _EmptyBillingRepository(),
          ),
          billingScannerBuilderProvider.overrideWithValue(
            (controller, analysisEnabled, onDetected) =>
                const SizedBox.shrink(),
          ),
          sessionControllerProvider.overrideWith(
            _ReadyOwnerSessionController.new,
          ),
        ],
        child: const UnknownApp(),
      ),
    );

    expect(find.text('OWNER'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNothing);
  });
}

final class _EmptyBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      const BillPage(items: []);

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) => throw UnimplementedError('Bill history is not used by this test');

  @override
  Future<Bill?> getById(String billId) async => null;

  @override
  Future<Bill> createDraft({required String idempotencyKey}) =>
      throw UnsupportedError('Not used by this test');

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');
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
  Stream<List<Product>> watchProducts({String query = ''}) {
    return Stream.value(const []);
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');

  @override
  Future<Product> createProduct(ProductDraft draft, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used by this test');

  @override
  Future<Product?> findByBarcode(String barcode) async => null;

  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<List<StockTransaction>> listStockTransactions(String productId) async {
    return const [];
  }

  @override
  Future<Product> updateProduct(Product product, {String? idempotencyKey}) =>
      throw UnsupportedError('Not used by this test');

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async =>
      const UnknownBarcodeResolution();

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used by this test');
}
