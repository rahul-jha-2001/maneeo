import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/billing/data/remote_billing_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/inventory/data/remote_product_repository.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

class MockApiClient extends Fake implements ApiClient {
  MockApiClient({
    this.getHandler,
    this.postHandler,
    this.patchHandler,
    this.deleteHandler,
  });

  final Future<dynamic> Function(String path, Map<String, String>? queryParams)?
  getHandler;
  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
  )?
  postHandler;
  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
  )?
  patchHandler;
  final Future<dynamic> Function(
    String path,
    String? idempotencyKey,
    int? ifMatch,
  )?
  deleteHandler;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (getHandler != null) {
      return getHandler!(path, queryParams?.cast<String, String>());
    }
    throw UnimplementedError('GET $path');
  }

  @override
  Future<dynamic> post(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (postHandler != null) {
      return postHandler!(path, body, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('POST $path');
  }

  @override
  Future<dynamic> patch(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (patchHandler != null) {
      return patchHandler!(path, body, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('PATCH $path');
  }

  @override
  Future<dynamic> delete(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (deleteHandler != null) {
      return deleteHandler!(path, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('DELETE $path');
  }
}

void main() {
  group('RemoteProductRepository', () {
    test(
      'listProducts parses products, base unit, options, and version',
      () async {
        final mock = MockApiClient(
          getHandler: (path, params) async {
            expect(path, '/api/v1/products');
            return {
              'items': [
                {
                  'id': 'prod-1',
                  'name': 'Basmati Rice',
                  'barcode': '123456789012',
                  'category': 'Grains',
                  'cost_price_paise': 5000,
                  'default_selling_price_paise': 7000,
                  'base_unit': 'gram',
                  'stock_base_quantity': 5000,
                  'low_stock_threshold': 1000,
                  'version': 2,
                  'created_at': DateTime.now().toIso8601String(),
                  'updated_at': DateTime.now().toIso8601String(),
                  'selling_options': [
                    {
                      'id': 'opt-1',
                      'label': '1 kg',
                      'baseUnitsPerInputUnit': 1000,
                      'base_units_per_input_unit': 1000,
                      'price_paise': 7000,
                      'priced_base_quantity': 1000,
                      'sort_order': 0,
                      'kind': 'measured',
                      'is_active': true,
                      'version': 1,
                    },
                  ],
                },
              ],
              'next_cursor': null,
            };
          },
        );

        final repo = RemoteProductRepository(apiClient: mock);
        final products = await repo.listProducts();

        expect(products.length, 1);
        final p = products.first;
        expect(p.name, 'Basmati Rice');
        expect(p.baseUnit, BaseUnit.gram);
        expect(p.version, 2);
        expect(p.stockBaseQuantity, 5000);
        expect(p.sellingOptions.first.label, '1 kg');
      },
    );

    test('findByBarcode returns null on NotFoundException', () async {
      final mock = MockApiClient(
        getHandler: (path, params) async {
          throw const NotFoundException('Product not found');
        },
      );

      final repo = RemoteProductRepository(apiClient: mock);
      final result = await repo.findByBarcode('000000000000');
      expect(result, isNull);
    });

    test('updateProduct sends If-Match version and idempotency key', () async {
      var ifMatchCaptured = 0;
      var keyCaptured = '';

      final mock = MockApiClient(
        patchHandler: (path, body, key, ifMatch) async {
          expect(path, '/api/v1/products/prod-1');
          ifMatchCaptured = ifMatch ?? 0;
          keyCaptured = key ?? '';
          return {
            'id': 'prod-1',
            'name': 'Updated Rice',
            'barcode': '123',
            'category': null,
            'cost_price_paise': 5000,
            'default_selling_price_paise': 8000,
            'base_unit': 'gram',
            'stock_base_quantity': 5000,
            'low_stock_threshold': null,
            'version': 3,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
            'selling_options': [],
          };
        },
      );

      final repo = RemoteProductRepository(apiClient: mock);
      final product = Product(
        id: 'prod-1',
        name: 'Updated Rice',
        costPricePaise: 5000,
        defaultSellingPricePaise: 8000,
        baseUnit: BaseUnit.gram,
        stockBaseQuantity: 5000,
        sellingOptions: [],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        version: 2,
      );

      final updated = await repo.updateProduct(
        product,
        idempotencyKey: 'idemp-update-1',
      );
      expect(updated.version, 3);
      expect(ifMatchCaptured, 2);
      expect(keyCaptured, 'idemp-update-1');
    });
  });

  group('RemoteBillingRepository', () {
    test('createDraft sends idempotency key and parses draft', () async {
      final mock = MockApiClient(
        postHandler: (path, body, key, ifMatch) async {
          expect(path, '/api/v1/bills');
          return {
            'id': 'bill-1',
            'store_id': 'store-1',
            'number': 101,
            'status': 'draft',
            'total_paise': 0,
            'version': 1,
            'creator_user_id': 'user-1',
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
            'completed_at': null,
            'lines': [],
          };
        },
      );

      final repo = RemoteBillingRepository(apiClient: mock);
      final draft = await repo.createDraft(idempotencyKey: 'draft-key-1');

      expect(draft.id, 'bill-1');
      expect(draft.number, 101);
      expect(draft.status, BillStatus.draft);
      expect(draft.version, 1);
    });

    test('checkout sends If-Match version and idempotency key', () async {
      var ifMatchCaptured = 0;

      final mock = MockApiClient(
        getHandler: (path, params) async {
          return {
            'id': 'bill-1',
            'number': 101,
            'status': 'draft',
            'total_paise': 500,
            'version': 4,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
            'lines': [],
          };
        },
        postHandler: (path, body, key, ifMatch) async {
          expect(path, '/api/v1/bills/bill-1/checkout');
          expect(body?['method'], 'cash');
          expect(body?['amount_tendered_paise'], 500);
          expect(key, 'comp-1');
          ifMatchCaptured = ifMatch ?? 0;
          return {
            'id': 'bill-1',
            'number': 101,
            'status': 'completed',
            'total_paise': 500,
            'version': 5,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
            'completed_at': DateTime.now().toIso8601String(),
            'lines': [],
          };
        },
      );

      final repo = RemoteBillingRepository(apiClient: mock);
      final completed = await repo.checkout(
        billId: 'bill-1',
        billVersion: 4,
        request: const CashCheckoutRequest(amountTenderedPaise: 500),
        idempotencyKey: 'comp-1',
      );

      expect(completed.status, BillStatus.completed);
      expect(completed.version, 5);
      expect(ifMatchCaptured, 4);
    });
  });
}
