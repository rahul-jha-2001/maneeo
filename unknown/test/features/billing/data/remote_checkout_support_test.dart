import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/remote_customer_repository.dart';
import 'package:unknown/features/billing/data/remote_payment_profile_repository.dart';

void main() {
  const config = AppConfig(apiBaseUrl: 'http://test-server:8000');
  final recordedRequests = <http.Request>[];

  group('Customer & Payment Profile remote APIs', () {
    test('CustomerRepository lookup returns customer on 200 and null on customer_not_found 404', () async {
      recordedRequests.clear();
      final mockClient = MockClient((request) async {
        recordedRequests.add(request);
        if (request.url.queryParameters['phone_number'] == '+919876543210') {
          return http.Response(
            jsonEncode({
              'id': 'cust-1',
              'phone_number': '+919876543210',
              'display_name': 'Ramesh',
            }),
            200,
          );
        } else if (request.url.queryParameters['phone_number'] ==
            '+919999999999') {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'customer_not_found',
                'message': 'Customer not found',
              },
            }),
            404,
          );
        } else {
          return http.Response(
            jsonEncode({
              'error': {'code': 'not_found', 'message': 'Resource not found'},
            }),
            404,
          );
        }
      });

      final apiClient = ApiClient(
        config: config,
        httpClient: mockClient,
        tokenProvider: ({forceRefresh = false}) async => 'token',
        storeIdProvider: () => 'store-1',
      );
      final repo = RemoteCustomerRepository(apiClient: apiClient);

      final found = await repo.lookupByPhone('+919876543210');
      expect(found, isNotNull);
      expect(found!.id, 'cust-1');
      expect(found.displayName, 'Ramesh');

      final notFound = await repo.lookupByPhone('+919999999999');
      expect(notFound, isNull);

      expect(
        () => repo.lookupByPhone('+918888888888'),
        throwsA(isA<NotFoundException>()),
      );
    });

    test(
      'PaymentProfile repository gets and updates profile with headers',
      () async {
        recordedRequests.clear();
        final mockClient = MockClient((request) async {
          recordedRequests.add(request);
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({
                'version': 2,
                'upi_vpa': 'store@okaxis',
                'upi_payee_name': 'Kirana Store',
              }),
              200,
            );
          } else if (request.method == 'PUT') {
            return http.Response(
              jsonEncode({
                'version': 3,
                'upi_vpa': 'newstore@okaxis',
                'upi_payee_name': 'Kirana Store Updated',
              }),
              200,
            );
          }
          return http.Response('error', 400);
        });

        final apiClient = ApiClient(
          config: config,
          httpClient: mockClient,
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => 'store-1',
        );
        final repo = RemotePaymentProfileRepository(apiClient: apiClient);

        final profile = await repo.getProfile();
        expect(profile.version, 2);
        expect(profile.upiVpa, 'store@okaxis');
        expect(profile.isConfigured, isTrue);

        final updated = await repo.updateProfile(
          expectedVersion: 2,
          upiVpa: 'newstore@okaxis',
          upiPayeeName: 'Kirana Store Updated',
          idempotencyKey: 'idemp-put-1',
        );

        expect(updated.version, 3);
        expect(updated.upiVpa, 'newstore@okaxis');

        final putReq = recordedRequests.last;
        expect(putReq.method, 'PUT');
        expect(putReq.url.path, '/api/v1/store-payment-profile');
        expect(putReq.headers['If-Match'], '2');
        expect(putReq.headers['Idempotency-Key'], 'idemp-put-1');
      },
    );

    test('maps all specific billing errors from ApiClient', () async {
      final cases = <String, (int, Type)>{
        'empty_bill': (400, EmptyBillException),
        'cash_received_too_low': (400, CashReceivedTooLowException),
        'upi_not_configured': (400, UpiNotConfiguredException),
        'invalid_checkout': (400, InvalidCheckoutException),
        'bill_not_draft': (409, BillNotDraftException),
        'version_conflict': (409, VersionConflictException),
        'customer_phone_conflict': (409, CustomerPhoneConflictException),
        'insufficient_stock': (409, InsufficientStockException),
        'invalid_credit_due_date': (422, InvalidCreditDueDateException),
      };

      for (final entry in cases.entries) {
        final code = entry.key;
        final (status, expectedType) = entry.value;

        final mockClient = MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': {
                'code': code,
                'message': 'Test failure for $code',
                'details': code == 'insufficient_stock'
                    ? {'product_id': 'p-1', 'available': 1, 'required': 2}
                    : {'test': true},
              },
            }),
            status,
          );
        });

        final client = ApiClient(
          config: config,
          httpClient: mockClient,
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => 'store-1',
        );

        try {
          await client.post('/api/v1/test');
          fail('Should have thrown for $code');
        } catch (e) {
          expect(
            e.runtimeType,
            expectedType,
            reason: 'Mismatch for code: $code',
          );
          if (e is AppException) {
            expect(e.code, code);
          }
        }
      }
    });
  });
}
