import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';

void main() {
  group('ApiClient', () {
    const config = AppConfig(apiBaseUrl: 'http://test-server:8000');

    test('attaches Bearer token, X-Store-ID, Idempotency-Key, and If-Match headers', () async {
      late http.Request capturedRequest;

      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      });

      final apiClient = ApiClient(
        config: config,
        httpClient: mockClient,
        tokenProvider: ({forceRefresh = false}) async => 'test-firebase-token',
        storeIdProvider: () => 'store-123',
      );

      final result = await apiClient.post(
        '/api/v1/test',
        body: {'key': 'value'},
        idempotencyKey: 'idemp-uuid-1',
        ifMatch: 3,
      );

      expect(result, {'status': 'ok'});
      expect(
        capturedRequest.headers['Authorization'],
        'Bearer test-firebase-token',
      );
      expect(capturedRequest.headers['X-Store-ID'], 'store-123');
      expect(capturedRequest.headers['Idempotency-Key'], 'idemp-uuid-1');
      expect(capturedRequest.headers['If-Match'], '3');
      expect(capturedRequest.headers['Content-Type'], 'application/json');
      expect(capturedRequest.headers['Accept'], 'application/json');
    });

    test('retries on 401 with force-refreshed token once', () async {
      var callCount = 0;
      var tokenRefreshed = false;

      final mockClient = MockClient((request) async {
        callCount++;
        if (callCount == 1) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'unauthorized', 'message': 'Token expired'},
            }),
            401,
          );
        }
        return http.Response(jsonEncode({'result': 'success'}), 200);
      });

      final apiClient = ApiClient(
        config: config,
        httpClient: mockClient,
        tokenProvider: ({forceRefresh = false}) async {
          if (forceRefresh) tokenRefreshed = true;
          return forceRefresh ? 'fresh-token' : 'stale-token';
        },
        storeIdProvider: () => 'store-123',
      );

      final response = await apiClient.get('/api/v1/resource');
      expect(response, {'result': 'success'});
      expect(callCount, 2);
      expect(tokenRefreshed, isTrue);
    });

    test('throws AuthRequiredException on persistent 401 and calls onSessionExpired', () async {
      var sessionExpiredCalled = false;

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {'code': 'unauthorized', 'message': 'Invalid token'},
          }),
          401,
        );
      });

      final apiClient = ApiClient(
        config: config,
        httpClient: mockClient,
        tokenProvider: ({forceRefresh = false}) async => 'bad-token',
        storeIdProvider: () => 'store-123',
        onSessionExpired: () => sessionExpiredCalled = true,
      );

      expect(
        () => apiClient.get('/api/v1/resource'),
        throwsA(isA<AuthRequiredException>()),
      );
      // Wait for future to complete
      try {
        await apiClient.get('/api/v1/resource');
      } catch (_) {}
      expect(sessionExpiredCalled, isTrue);
    });

    test(
      'maps 422 initial_store_required to InitialStoreRequiredException',
      () async {
        final mockClient = MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'initial_store_required',
                'message': 'store_name is required for initial store creation',
              },
            }),
            422,
          );
        });

        final apiClient = ApiClient(
          config: config,
          httpClient: mockClient,
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => null,
        );

        expect(
          () => apiClient.post('/api/v1/auth/bootstrap'),
          throwsA(isA<InitialStoreRequiredException>()),
        );
      },
    );

    test('maps 409 version_conflict to VersionConflictException', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'version_conflict',
              'message': 'Target resource was modified concurrently',
            },
          }),
          409,
        );
      });

      final apiClient = ApiClient(
        config: config,
        httpClient: mockClient,
        tokenProvider: ({forceRefresh = false}) async => 'token',
        storeIdProvider: () => 'store-1',
      );

      expect(
        () => apiClient.patch('/api/v1/products/p1'),
        throwsA(isA<VersionConflictException>()),
      );
    });

    ApiClient clientReturning(Map<String, dynamic> error) => ApiClient(
      config: config,
      httpClient: MockClient(
        (request) async => http.Response(jsonEncode({'error': error}), 409),
      ),
      tokenProvider: ({forceRefresh = false}) async => 'token',
      storeIdProvider: () => 'store-1',
    );

    test('maps 409 insufficient_stock to a typed product shortage', () async {
      final client = clientReturning({
        'code': 'insufficient_stock',
        'message': 'Insufficient stock for Rice',
        'details': {'product_id': 'p-1', 'available': 25000, 'required': 30000},
      });

      try {
        await client.post('/api/v1/bills/b1/checkout');
        fail('should throw');
      } on InsufficientStockException catch (e) {
        expect(e.code, 'insufficient_stock');
        expect(e.shortage.productId, 'p-1');
        expect(e.shortage.availableBaseQuantity, 25000);
        expect(e.shortage.requiredBaseQuantity, 30000);
      }
    });

    for (final entry in <String, Object?>{
      'missing details': null,
      'missing required': {'product_id': 'p-1', 'available': 1},
      'non-integer available': {
        'product_id': 'p-1',
        'available': '25',
        'required': 3,
      },
      'negative available': {
        'product_id': 'p-1',
        'available': -1,
        'required': 3,
      },
      'empty product': {'product_id': '', 'available': 1, 'required': 3},
    }.entries) {
      test(
        'insufficient_stock with ${entry.key} becomes a generic conflict',
        () async {
          final client = clientReturning({
            'code': 'insufficient_stock',
            'message': 'Insufficient stock',
            'details': ?entry.value,
          });

          await expectLater(
            client.post('/api/v1/bills/b1/checkout'),
            throwsA(
              isA<ConflictException>()
                  .having((e) => e.code, 'code', 'insufficient_stock')
                  .having(
                    (e) => e is InsufficientStockException,
                    'is typed shortage',
                    isFalse,
                  ),
            ),
          );
        },
      );
    }

    test('maps 409 product_inactive to ProductInactiveException', () async {
      final client = clientReturning({
        'code': 'product_inactive',
        'message': 'Product is inactive',
      });

      await expectLater(
        client.post('/api/v1/bills/b1/lines'),
        throwsA(
          isA<ProductInactiveException>().having(
            (e) => e.code,
            'code',
            'product_inactive',
          ),
        ),
      );
    });

    test('maps product_in_use with bill_history and stock_history to ProductInUseException', () async {
      final clientBill = ApiClient(
        config: config,
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'product_in_use',
                'message': 'Cannot delete product with bill history',
                'details': {'reason': 'bill_history'},
              },
            }),
            422,
          ),
        ),
        tokenProvider: ({forceRefresh = false}) async => 'token',
        storeIdProvider: () => 'store-1',
      );

      try {
        await clientBill.delete('/api/v1/products/p1');
        fail('Should throw');
      } on ProductInUseException catch (e) {
        expect(e.reason, ProductHistoryReason.billHistory);
      }

      final clientStock = ApiClient(
        config: config,
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'product_in_use',
                'message': 'Cannot delete product with stock history',
                'details': {'reason': 'stock_history'},
              },
            }),
            422,
          ),
        ),
        tokenProvider: ({forceRefresh = false}) async => 'token',
        storeIdProvider: () => 'store-1',
      );

      try {
        await clientStock.delete('/api/v1/products/p1');
        fail('Should throw');
      } on ProductInUseException catch (e) {
        expect(e.reason, ProductHistoryReason.stockHistory);
      }
    });

    test(
      'throws FormatException on product_in_use with missing or unknown reason',
      () async {
        final clientMissing = ApiClient(
          config: config,
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {
                  'code': 'product_in_use',
                  'message': 'In use without reason',
                },
              }),
              422,
            ),
          ),
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => 'store-1',
        );

        expect(
          () => clientMissing.delete('/api/v1/products/p1'),
          throwsA(isA<FormatException>()),
        );

        final clientUnknown = ApiClient(
          config: config,
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {
                  'code': 'product_in_use',
                  'message': 'In use with unknown reason',
                  'details': {'reason': 'other_reason'},
                },
              }),
              422,
            ),
          ),
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => 'store-1',
        );

        expect(
          () => clientUnknown.delete('/api/v1/products/p1'),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test('maps duplicate_barcode, selling_option_inactive, invalid_fixed_quantity, base_unit_locked, invalid_stock_receipt', () async {
      for (final entry in [
        ('duplicate_barcode', 409, isA<DuplicateBarcodeException>()),
        ('selling_option_inactive', 409, isA<SellingOptionInactiveException>()),
        ('invalid_fixed_quantity', 422, isA<InvalidFixedQuantityException>()),
        ('base_unit_locked', 422, isA<BaseUnitLockedException>()),
        ('invalid_stock_receipt', 422, isA<InvalidStockReceiptException>()),
      ]) {
        final client = ApiClient(
          config: config,
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'error': {'code': entry.$1, 'message': 'Test error'},
              }),
              entry.$2,
            ),
          ),
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => 'store-1',
        );

        expect(() => client.get('/api/v1/test'), throwsA(entry.$3));
      }
    });

    test('maps duplicate_barcode and preserves product_id and selling_option_id in details', () async {
      final client = ApiClient(
        config: config,
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'duplicate_barcode',
                'message': 'Barcode is already in use in this store',
                'details': {
                  'product_id': 'prod-uuid-123',
                  'selling_option_id': 'opt-uuid-456',
                },
              },
            }),
            409,
          ),
        ),
        tokenProvider: ({forceRefresh = false}) async => 'token',
        storeIdProvider: () => 'store-1',
      );

      try {
        await client.post('/api/v1/products', body: {});
        fail('Should throw DuplicateBarcodeException');
      } on DuplicateBarcodeException catch (e) {
        expect(e.code, 'duplicate_barcode');
        expect(e.message, 'Barcode is already in use in this store');
        expect(e.details, {
          'product_id': 'prod-uuid-123',
          'selling_option_id': 'opt-uuid-456',
        });
      }
    });
  });
}
